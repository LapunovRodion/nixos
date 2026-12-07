import os
import pty
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


LAUNCHER = Path(sys.argv.pop(1)).absolute()


class LauncherTest(unittest.TestCase):
    def run_launcher(self, *, status=0, window='1', tty=True, args=()):
        with tempfile.TemporaryDirectory() as workdir:
            splash = Path(workdir) / 'splash'
            splash.write_text(f'#!/bin/sh\necho splash >>trace\nexit {status}\n')
            splash.chmod(0o755)
            fish = Path(workdir) / 'fish'
            fish.write_text('#!/bin/sh\nprintf "fish:%s:%s\\n" "$PWD" "$*" >>trace\n')
            fish.chmod(0o755)
            master, slave = pty.openpty()
            try:
                env = dict(os.environ, KITTY_WINDOW_ID=window, TERM='xterm-kitty')
                subprocess.run(['bash', LAUNCHER, splash, fish, *args], cwd=workdir, env=env,
                               stdin=slave if tty else subprocess.DEVNULL,
                               stdout=slave if tty else subprocess.DEVNULL, check=True, timeout=3)
            finally:
                os.close(master)
                os.close(slave)
            return (Path(workdir) / 'trace').read_text().replace(workdir, 'CWD').splitlines()

    def test_splash_then_fish_in_same_directory(self):
        self.assertEqual(self.run_launcher(), ['splash', 'fish:CWD:'])

    def test_renderer_failure_falls_back_to_fish(self):
        self.assertEqual(self.run_launcher(status=1), ['splash', 'fish:CWD:'])

    def test_other_shell_invocations_skip_splash(self):
        for options, preserved in [({'tty': False}, ''), ({'window': ''}, ''),
                                   ({'window': '2'}, ''), ({'args': ('-c', 'echo hi')}, '-c echo hi')]:
            with self.subTest(options=options):
                self.assertEqual(self.run_launcher(**options), [f'fish:CWD:{preserved}'])


if __name__ == '__main__':
    unittest.main()
