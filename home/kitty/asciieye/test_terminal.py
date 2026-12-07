import errno
import os
import pty
import re
import select
import subprocess
import sys
import termios
import time
import unittest
from pathlib import Path


FRONTEND = Path(sys.argv.pop(1)).absolute()


class SplashTest(unittest.TestCase):
    def test_first_key_cleans_up(self):
        master, slave = pty.openpty()
        original = termios.tcgetattr(slave)
        termios.tcsetwinsize(slave, (32, 90))
        env = dict(os.environ, KITTY_WINDOW_ID='1', TERM='xterm-kitty')
        app = subprocess.Popen([FRONTEND], stdin=slave, stdout=slave, stderr=slave, env=env)
        try:
            output = bytearray()

            def wait_for(needle):
                deadline = time.monotonic() + 5
                while needle not in output and time.monotonic() < deadline:
                    if select.select([master], [], [], 0.1)[0]:
                        try:
                            output.extend(os.read(master, 8192))
                        except OSError as err:
                            if err.errno != errno.EIO:
                                raise
                            break
                self.assertIn(needle, output)

            wait_for(b'\x1b[?1049h')
            wait_for(b'\x1b_Ga=T,')
            image_id = re.search(rb',i=(\d+),', output)[1]
            os.write(master, b'\x1b_Gi=' + image_id + b';OK\x1b\\')
            os.write(master, b'\x1b[<35;')
            time.sleep(0.13)
            os.write(master, b'30;12M')
            time.sleep(0.15)
            self.assertIsNone(app.poll())
            os.write(master, b'x')
            wait_for(b'\x1b[5n')
            # Simulate one motion report queued before kitty disabled tracking.
            os.write(master, b'\x1b[<35;30;12M\x1b[0n')
            self.assertEqual(app.wait(timeout=3), 0)
            self.assertIn(b'\x1b[?1049l', output)
            self.assertIn(b'\x1b_Ga=d,', output)
            self.assertIn(b'\x1b[?1003l', output)
            self.assertNotIn(b'\r\nx', output)
            self.assertEqual(termios.tcgetattr(slave), original)
            self.assertFalse(select.select([slave], [], [], 0)[0])
        finally:
            if app.poll() is None:
                app.kill()
                app.wait()
            os.close(slave)
            os.close(master)

    def test_non_tty_returns(self):
        app = subprocess.run([FRONTEND], input=b'', capture_output=True, timeout=1)
        self.assertEqual(app.returncode, 0)
        self.assertEqual(app.stdout, b'')


if __name__ == '__main__':
    unittest.main()
