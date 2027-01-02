# SPDX-License-Identifier: GPL-3.0-or-later
"""Offline regression tests. No SSH connections, user config or tmux needed."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('session', Path(__file__).with_name('ssh-session.py'))
session = importlib.util.module_from_spec(spec)
spec.loader.exec_module(session)


class SessionTests(unittest.TestCase):
    @patch.object(session.subprocess, 'run')
    def test_only_interactive_logins(self, run):
        for args in ([], ['-V'], ['-N', 'server'], ['-p', '22', 'server', 'uptime'],
                     ['server', 'tmux', 'ls'], ['-T', 'server'], ['-L', '123:host:456', 'server']):
            self.assertFalse(session.interactive_login(args))
        run.assert_not_called()
        args = ['-p', '2222', '-i', 'key with spaces', 'user@server']
        run.return_value.returncode = 0
        run.return_value.stdout = b'requesttty auto\nsessiontype default\n'
        self.assertTrue(session.interactive_login(args))
        self.assertEqual(run.call_args.args[0], ['ssh', '-G', *args])
        run.return_value.stdout += b'remotecommand uptime\n'
        self.assertFalse(session.interactive_login(args))

    def test_session_name(self):
        for name in ('', '-d', 'two words', 'x;id', 'x\ny', "a'b", 'x' * 65):
            with self.assertRaises(SystemExit):
                session.remote_command(name, False)

    @patch.object(session, 'attempt')
    def test_stop_on_logout_detach_or_auth_failure(self, attempt):
        for result in [(0, b''), (255, b'Permission denied. Broken pipe'),
                       (255, b'Host key verification failed.'), (255, b'unknown')]:
            attempt.reset_mock()
            attempt.return_value = result
            self.assertEqual(session.connect(['server'], 'main', True), result[0])
            attempt.assert_called_once()

    @patch.object(session.os, 'execvp', side_effect=SystemExit)
    @patch.object(session, 'attempt', return_value=(79, b''))
    def test_missing_tmux_falls_back_to_unmodified_kitty(self, attempt, execute):
        args = ['-p', '2222', 'user@host']
        with self.assertRaises(SystemExit):
            session.connect(args, 'work', True)
        execute.assert_called_once_with('kitten', ['kitten', 'ssh', *args])

    @patch.object(session.time, 'sleep')
    @patch.object(session, 'attempt')
    def test_reattach_does_not_create_new_session(self, attempt, sleep):
        attempt.side_effect = [(255, b'client_loop: send disconnect: Broken pipe'),
                               (255, b'Network is unreachable'), (0, b'')]
        args = ['-p', '2222', 'user@host']
        self.assertEqual(session.connect(args, 'work', True), 0)
        self.assertEqual(sleep.call_count, 2)
        self.assertIn('new-session -A -s work', attempt.call_args_list[0].args[0][-1])
        for call in attempt.call_args_list[1:]:
            self.assertEqual(call.args[0][-4:-1], args)
            self.assertIn('attach-session -t =work', call.args[0][-1])


if __name__ == '__main__':
    unittest.main()
