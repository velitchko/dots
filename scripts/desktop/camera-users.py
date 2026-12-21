# SPDX-License-Identifier: GPL-3.0-or-later
# camera-users — report direct V4L2 users and window ancestry for Privacy.qml.
#   python -S camera-users.py [pipewire-pid ...]
import os
import sys


def direct_users():
    if not any(name.startswith('video') for name in os.listdir('/dev')):
        return
    # A single process per scan, not one readlink process per open descriptor.
    # Other users' FDs may be inaccessible; processes and FDs can vanish mid-scan.
    for pid in os.listdir('/proc'):
        if not pid.isdecimal():
            continue
        try:
            with os.scandir(f'/proc/{pid}/fd') as entries:
                for entry in entries:
                    try:
                        target = os.readlink(entry.path)
                    except OSError:
                        continue
                    if target.startswith('/dev/video'):
                        yield pid
                        break
        except OSError:
            continue


def ancestry(pid):
    seen = set()
    while pid.isdecimal() and int(pid) > 1 and pid not in seen:
        seen.add(pid)
        yield pid
        try:
            with open(f'/proc/{pid}/stat', 'rb') as stat:
                # comm can contain spaces and closing parentheses.
                pid = stat.read().rsplit(b')', 1)[1].split()[1].decode('ascii')
        except (OSError, IndexError):
            break


if __name__ == '__main__':
    direct = set(direct_users())
    print('v4l2:yes' if direct else 'v4l2:')
    for pid in sorted(direct.union(sys.argv[1:])):
        chain = list(ancestry(pid))
        if chain:
            print(*chain)
