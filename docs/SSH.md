<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Kitty SSH and tmux

In a new Kitty tab running the dots' Fish configuration, keep typing:

```fish
ssh -p 2222 user@machine
```

Kitty still handles the connection and remote terminfo. The helper starts or
attaches a **remote** tmux session named `kessel-<kitty-pid>-<window-id>`.
Repeat the same command in the same window to resume after detaching. Different
Kitty windows get separate sessions. Inside tmux the remote shell runs under
tmux's terminal type; Kitty-specific shell integration may differ.

For a name that's easy to remember across windows or laptop restarts, use:

```fish
ssht --session work -p 2222 user@machine
```

Repeat that command to get back into `work` from any Kitty window. Omit
`--session work` for `main`. Two clients attached to the same name share the
same terminal, including what they type. `ssh -p 2222 user@machine tmux ls`
lists sessions on the **remote** machine; `tmux ls` locally does not.

## First practice run, no server needed

Run `./install.sh --apply-config` from the dots checkout to install tmux on
Arch, link `~/.config/tmux/tmux.conf` and generate the Kessel palette. This
doesn't start tmux automatically. Open a new Kitty window and try:

1. `tmux new -As practice` — create or attach to a local session.
2. Run `top`. Press **Ctrl+B**, release both keys, then press **D** (lowercase).
   This **detaches** the display; `top` keeps running.
3. Run `tmux ls`, then `tmux attach -t practice`. You're back at `top`.
4. Press `q` to quit `top`, then type `exit` to end the shell. Closing the last
   pane ends the session. Disconnecting or detaching does not.

The same keys work remotely. After Ctrl+B: `c` creates a window, `n`/`p`
switch windows, `%` splits left/right, `"` splits top/bottom, arrows change
panes, `[` enters scrollback (`q` leaves it), and `?` shows help.

## Kessel inside tmux

The bottom row shows the session, windows and clock. The clock changes to
`Ctrl+B` while a prefix is pending and `COPY` in copy mode. The primary,
directory and Git colors come from the same palette as Starship. New panes
start Fish where available, without another Fastfetch banner. Mouse tracking
is off so Kitty keeps native selection; use Ctrl+B then `[` for tmux history.
If you already had a local tmux server, run `tmux source-file ~/.config/tmux/tmux.conf`
once. Existing panes keep their running shells.

**Remote sessions use the remote host's tmux configuration.** Kitty supplies
the font, but the SSH helper never overwrites a server's tmux or shell files.
On another machine with the dots, run its normal install there. For a standalone
setup on a recent tmux, the repo's `.config/tmux/tmux.conf` also works by itself
with fallback colors. To match a particular wallpaper without running the theme
pipeline remotely, load a copy of the generated `~/.local/state/kessel/theme/tmux.conf`
**after** the base config. That copy is a snapshot, not a live sync.

## What gets wrapped

- **Remote prerequisite:** install `tmux` on each server you control (e.g.
  `sudo apt install tmux` on Debian/Ubuntu, `sudo pacman -S --needed tmux` on
  Arch). Local tmux is **not** required for remote recovery. The installer
  never installs anything on a server. If remote tmux isn't on PATH, `ssh`
  starts a regular Kitty login instead, which may prompt again. `ssht` reports
  the missing prerequisite rather than silently giving you a temporary shell.
- Simple interactive logins support `-p`, `-i`, `-l`, `-J`, `-F` and common
  terminal flags. Use letters, numbers, underscores or hyphens for session names
  (1–64 characters, no leading hyphen). Remote commands, redirected input/output,
  unrecognized switches, forwarding-only invocations and configured remote
  commands bypass the `ssh` session wrapper. `ssht` rejects non-login commands.
  `scp`, `sftp` and noninteractive scripts are unchanged.
- **Bypass once:** `kitten ssh -p 2222 user@machine` uses Kitty without tmux;
  `command ssh -p 2222 user@machine` runs OpenSSH directly. `ssh` outside Kitty
  is unchanged.
- **Exclude hosts** in Fish: `set -U KESSEL_SSH_PLAIN router.example bastion`
  (use the exact host or alias typed, without `user@`). To disable automatic
  wrapping everywhere: `set -U KESSEL_NO_SSH_RESUME 1`. Undo with
  `set -eU KESSEL_SSH_PLAIN` or `set -eU KESSEL_NO_SSH_RESUME`. Explicit
  `ssht` is still available in Kitty.

## Recovery limits

A brief Wi-Fi interruption can leave TCP alive. In that case the existing SSH
session just continues. For a dead connection, Kitty/OpenSSH must detect the
loss first; this can take minutes. The helper does not change keepalives,
server configuration, host-key checks or global timeouts.

After exit 255 with a recognized disconnect diagnostic, the helper waits
2–15 seconds between attempts and tries **attaching only** to the original
session. Reconnection attempts use `ConnectTimeout=10`. Ctrl+C during the wait
cancels. A login may still require a password, key passphrase or MFA. Normal
logout, detach, authentication failures, host-key errors and unknown failures
are not retried. Some SSH versions, localized messages or shared connections
may not report a recognizable drop. If retries stop, reconnect manually.

Remote reboot, session termination or policies that kill user processes on
logout can end tmux. A newly created session after that is not recovery.

**Validation:** a local PTY test with real tmux and a simulated Kitty transport
failure detached and automatically reattached to the same shell PID while a
running loop continued printing. This does not establish real network roaming.
To check a particular host, watch `tmux list-panes -F '#{pane_pid}'` and a
running counter before and after a short and a longer outage. A retry message
plus the same PID and continuing counter distinguishes reattachment from a
surviving TCP connection. Manual reattachment is a separate fallback.
