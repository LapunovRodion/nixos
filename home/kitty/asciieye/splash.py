"""Display upstream ASCII Eye frames on the foreground kitty PTY."""

import base64
import os
import re
import secrets
import select
import signal
import struct
import subprocess
import sys
import termios
import time
import tty

ESC = b"\x1b"
APC = ESC + b"_G"
END = ESC + b"\\"
MOUSE_PREFIX = ESC + b"[<"
MOUSE = re.compile(rb"\x1b\[<(\d+);(\d+);(\d+)[Mm]")
BEGIN = b"\x1b[?1049h\x1b[?25l\x1b[>1u\x1b[?1003h\x1b[?1006h"
FINISH = b"\x1b[?1006l\x1b[?1003l\x1b[<1u\x1b[?25h\x1b[?1049l"
FRAME_INTERVAL = 1 / 15


class Dismiss(Exception):
    pass


def dismiss(*_):
    raise Dismiss


def show(renderer, settings):
    if not os.isatty(0) or not os.isatty(1) or not os.environ.get("KITTY_WINDOW_ID"):
        return
    original = termios.tcgetattr(0)
    screen = sys.stdout.buffer
    image_id = secrets.randbelow(2**30) + 1
    pending = b""
    pointer = (0.0, 0.0)
    rows = cols = 1
    child = None
    response_prefix = APC + f"i={image_id};".encode()
    accepted = False

    def read_input():
        nonlocal pending, pointer, accepted
        data = os.read(0, 4096)
        if not data:
            raise Dismiss
        pending += data
        while pending:
            if MOUSE_PREFIX.startswith(pending) or (not accepted and response_prefix.startswith(pending)):
                return
            if not accepted and pending.startswith(response_prefix):
                end = pending.find(END, len(response_prefix))
                if end < 0 and len(pending) < 512:
                    return
                if end < 0 or pending[len(response_prefix):end] != b"OK":
                    raise Dismiss
                accepted = True
                pending = pending[end + len(END):]
                continue
            if not pending.startswith(MOUSE_PREFIX):
                raise Dismiss
            match = MOUSE.match(pending)
            if match is None:
                tail = pending[len(MOUSE_PREFIX):]
                if len(tail) < 32 and all(c in b"0123456789;" for c in tail):
                    return
                raise Dismiss
            _, x, y = map(int, match.groups())
            pointer = (2 * x / cols - 1, 2 * y / rows - 1)
            pending = pending[match.end():]

    def read_frame_part(size, deadline):
        data = bytearray()
        while len(data) < size:
            left = deadline - time.monotonic()
            if left <= 0:
                raise TimeoutError("renderer stalled")
            ready, _, _ = select.select([0, child.stdout], [], [], left)
            if 0 in ready:
                read_input()
            if child.stdout in ready:
                part = os.read(child.stdout.fileno(), min(size - len(data), 65536))
                if not part:
                    raise EOFError("renderer exited")
                data.extend(part)
        return data

    try:
        tty.setraw(0)
        screen.write(BEGIN)
        screen.flush()
        child = subprocess.Popen([renderer, *settings], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                 stderr=subprocess.DEVNULL, bufsize=0)
        last_geometry = None
        while True:
            started = time.monotonic()
            rows, cols = (max(1, n) for n in termios.tcgetwinsize(0))
            if rows < 4 or cols < 8:
                raise Dismiss
            if select.select([0], [], [], 0)[0]:
                read_input()
            # Source image is 576x320; fit it to the pane using ~2:1 text cells.
            width = min(cols - 2, 96, int((rows - 2) * 3.6))
            height = max(1, round(width / 3.6))
            row, col = (rows - height) // 2 + 1, (cols - width) // 2 + 1
            geometry = (rows, cols)
            if geometry != last_geometry:
                screen.write(ESC + b"[2J")
                last_geometry = geometry
            child.stdin.write(f"{pointer[0]:.4f} {pointer[1]:.4f}\n".encode())
            deadline = started + 1
            length, = struct.unpack("!I", read_frame_part(4, deadline))
            if not 0 < length <= 1_000_000:
                raise ValueError("bad frame size")
            frame = base64.b64encode(read_frame_part(length, deadline))
            screen.write(f"\x1b[{row};{col}H".encode())
            quiet = 2 if accepted else 0
            headers = f"a=T,f=100,q={quiet},i={image_id},c={width},r={height},C=1,".encode()
            for i in range(0, len(frame), 4096):
                more = b"1" if i + 4096 < len(frame) else b"0"
                screen.write(APC + (headers if i == 0 else b"") + b"m=" + more + b";" + frame[i:i + 4096] + END)
            screen.flush()
            if not accepted:
                deadline = time.monotonic() + 0.3
                while not accepted:
                    left = deadline - time.monotonic()
                    if left <= 0 or not select.select([0], [], [], left)[0]:
                        raise Dismiss
                    read_input()
            while (left := started + FRAME_INTERVAL - time.monotonic()) > 0:
                if select.select([0], [], [], left)[0]:
                    read_input()
    finally:
        try:
            try:
                # Wait for kitty to process the mode resets before flushing input.
                screen.write(APC + f"a=d,d=I,i={image_id},q=2".encode() + END + FINISH + ESC + b"[5n")
                screen.flush()
                deadline = time.monotonic() + 0.1
                tail = b""
                while (left := deadline - time.monotonic()) > 0 and select.select([0], [], [], left)[0]:
                    data = os.read(0, 4096)
                    if not data or ESC + b"[0n" in tail + data:
                        break
                    tail = data[-3:]
            finally:
                termios.tcsetattr(0, termios.TCSAFLUSH, original)
        finally:
            if child is not None:
                child.kill()
                child.communicate()


if __name__ == "__main__":
    for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, dismiss)
    try:
        show(sys.argv[1], sys.argv[2:])
    except (Dismiss, OSError, EOFError, ValueError, termios.error):
        pass
