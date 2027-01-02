#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# ssh-session.py — interactive Fish ssh / ssht helper, not a replacement for /usr/bin/ssh.
#   ssh-session.py auto -p PORT USER@HOST                 Kitty + remote tmux if available
#   ssh-session.py named --session NAME -p PORT USER@HOST   require remote tmux
import os
import re
import subprocess
import sys
import time


# Be conservative: unrecognised options and everything after a destination
# belong to Kitty. Never replay a remote command, tunnel, subsystem or query.
def interactive_login(args):
    i = 0
    while i < len(args) - 1:
        opt = args[i]
        if opt in ('-4', '-6', '-A', '-a', '-C', '-t', '-X', '-Y'):
            i += 1
        elif opt[:2] in ('-p', '-i', '-l', '-J', '-F'):
            i += 2 if len(opt) == 2 else 1
        else:
            return False
    if i != len(args) - 1 or not args[i] or args[i].startswith('-'):
        return False
    # Honour special-purpose hosts defined in ~/.ssh/config, too. -G never
    # connects. Do not copy config values into another command or into logs.
    cfg = subprocess.run(['ssh', '-G', *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if cfg.returncode:
        return False
    settings = dict(line.split(b' ', 1) for line in cfg.stdout.splitlines() if b' ' in line)
    return (settings.get(b'remotecommand', b'none') == b'none'
            and settings.get(b'sessiontype', b'default') == b'default'
            and settings.get(b'requesttty') != b'false'
            and settings.get(b'stdinnull') != b'yes'
            and settings.get(b'forkafterauthentication') != b'yes')


def remote_command(name, reconnect):
    # The login shell sees one fixed command. Only a strictly validated session
    # identifier crosses this quoting boundary, never hostnames or SSH options.
    if not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_-]{0,63}', name):
        raise SystemExit('Invalid session name. Use letters, digits, _ or - (not a leading -).')
    action = f'attach-session -t ={name}' if reconnect else f'new-session -A -s {name}'
    return f"sh -c 'command -v tmux >/dev/null 2>&1 || exit 79; exec tmux {action}'"


# OpenSSH uses 255 for *both* transport and authentication errors. Start a
# retry cycle only for a dropped connection, not a failed initial login.
DROP = re.compile(rb'broken pipe|timeout, server .* not responding|connection (?:to |reset by ).*'
                  rb'(?:closed by remote host|reset by peer)|shared connection to .* closed\.', re.I)
OFFLINE = re.compile(rb'network is unreachable|no route to host|connection timed out|'
                     rb'temporary failure in name resolution|connection refused', re.I)
STOP = re.compile(rb'permission denied|host key|identification has changed|authentication failed|'
                  rb'too many authentication failures|operation canceled', re.I)


def attempt(cmd):
    # Leave the PTY and its stdout attached to Kitty. Relay diagnostics live;
    # retain only a bounded tail in memory to classify transport failures.
    tail = b''
    with subprocess.Popen(cmd, stderr=subprocess.PIPE) as proc:
        while chunk := proc.stderr.read1(4096):
            sys.stderr.buffer.write(chunk)
            sys.stderr.buffer.flush()
            tail = (tail + chunk)[-4096:]
        return proc.wait(), tail


def connect(args, name, optional):
    reconnect = False
    retries = 0
    while True:
        opts = ['-o', 'ConnectTimeout=10'] if reconnect else []
        cmd = ['kitten', 'ssh', '-t', *opts, *args, remote_command(name, reconnect)]
        started = time.monotonic()
        code, error = attempt(cmd)
        if code == 79:
            if optional and not reconnect:
                print('No remote tmux; using regular Kitty SSH.', file=sys.stderr)
                os.execvp('kitten', ['kitten', 'ssh', *args])
            print('tmux is required on the remote host.', file=sys.stderr)
            return code
        if code != 255 or STOP.search(error):
            return code
        if not DROP.search(error) and not (reconnect and OFFLINE.search(error)):
            return code
        if time.monotonic() - started > 60:
            retries = 0
        if retries >= 10:
            print(f'Retries exhausted. Resume with ssht --session {name} and your SSH arguments.', file=sys.stderr)
            return code
        delay = min(2 << retries, 15)
        retries += 1
        reconnect = True
        print(f'Connection lost. Reattaching {name} in {delay}s ({retries}/10); Ctrl+C cancels.', file=sys.stderr)
        time.sleep(delay)


def main(mode, args):
    optional = mode == 'auto'
    if optional:
        # Two Kitty windows should not silently type into each other's shell.
        name = f"kessel-{os.environ.get('KITTY_PID', os.getppid())}-{os.environ.get('KITTY_WINDOW_ID', '0')}"
    else:
        name = 'main'
        if args[:1] == ['--session'] and len(args) > 1:
            name, args = args[1], args[2:]
    if not (sys.stdin.isatty() and sys.stdout.isatty() and interactive_login(args)):
        if optional:
            os.execvp('kitten', ['kitten', 'ssh', *args])
        raise SystemExit('Usage: ssht [--session NAME] [-p PORT] [-i KEY] USER@HOST')
    return connect(args, name, optional)


if __name__ == '__main__':
    if sys.argv[1:2] not in (['auto'], ['named']):
        raise SystemExit('Use ssh or ssht from an interactive Kitty shell.')
    try:
        sys.exit(main(sys.argv[1], sys.argv[2:]))
    except KeyboardInterrupt:
        sys.exit(130)
