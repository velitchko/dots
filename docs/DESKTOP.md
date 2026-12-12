# Desktop details

The parts of the setup that don't fit in the README.

## Lock screen & login screen

- **Lock (`SUPER+L`)**: `kessel-lock`, a separate Quickshell config that runs only while locked. The screen "frosts over": `lock.sh` takes a screenshot of each display just before locking (raw, in your private runtime dir, deleted a few seconds later), the lock starts on it sharp and eases the blur and dark overlay in, then the blurred wallpaper (a small cached copy made by `theme.sh`) crossfades in. It has a frosted card (time, date, avatar, `$ whoami`, user), a "Locked" pill, and a bottom toolbar (keyboard layout · password · battery / sleep / shut down / restart; shut down and restart need the password). `CTRL+Enter` unlocks and keeps the session awake. Passwords are checked by PAM (`/etc/pam.d/hyprlock`); a fingerprint can unlock too (below). The avatar is `~/.face` (the SDDM copy is only a fallback). `lock.sh` falls back to **hyprlock** if the Quickshell lock can't confirm a secure lock within 3 s.
- **If a locker ever dies** (Hyprland shows "the lockscreen app died"), recover from SSH or another TTY: `hyprctl --instance 0 eval 'hl.clear_crashed_lockscreen()'`, or start hyprlock (`allow_session_lock_restore` is on). Tested.
- **Login (SDDM)**: `sddm-theme/kessel` is the same design for the Qt6 greeter, with a session picker and user switching. `~/Scripts/sddm-theme.sh test` previews it in a window; `install` / `uninstall` (sudo) copy the theme, current wallpaper and `~/.face`, and select it via `/etc/sddm.conf.d/10-kessel.conf`. After that the wallpaper and colours follow the desktop on their own: `install` creates `/var/lib/kessel-sddm/` (owned by you) and links the theme's `theme.conf.user` there, and every `theme.sh` change runs `sddm-theme.sh sync` (no sudo) to write the colours and a pre-rendered background into it (blurred, darkened and dithered by ImageMagick at 16 bits; the greeter's own blur under the dark overlay showed hard contour bands). Re-run `install` only after changing `~/.face`. The login UI shows on one display (theme.conf `screen=`, set by `install` to the largest monitor's `WxH`, override with `SDDM_SCREEN=2560x1440`); the others show just the blurred wallpaper, and a `screen=` that matches no connected display falls back to SDDM's primary. `install` always pins the greeter's scale explicitly — `GreeterEnvironment=QT_SCALE_FACTOR=…` (laptop panel's Hyprland scale first) plus `[X11]`/`[Wayland] EnableHiDPI=false` — because the greeter runs its own X11 (or Wayland) session, started before Hyprland and with no idea what `monitors.lua` picked. Left alone, SDDM/Qt's own HiDPI auto-detection reads the panel's raw physical DPI and can land on a fractional scale (e.g. 168 DPI → ~1.75x), which renders visibly soft — the same class of issue `monitors.lua` documents and avoids for Hyprland's own compositing, just previously unaddressed for the separate greeter session. `SDDM_SCALE=1.5 ~/Scripts/sddm-theme.sh install` overrides the detected value.

## Fingerprint

Uses `fprintd` (in `pkglist-laptop.txt`; D-Bus activated). `~/Scripts/fingerprint.sh enroll` registers a finger, `status` shows the state.

**Lock screen.** `LockContext.qml` runs two PAM conversations side by side: the password (service `hyprlock`) and a fingerprint-only stack shipped in the repo, `.config/quickshell/kessel-lock/pam/fingerprint`:

```
auth     sufficient  pam_fprintd.so max-tries=3 timeout=30
auth     required    pam_deny.so
```

Quickshell loads it through `PamContext.configDirectory`, so no system PAM file is involved. It's only started when `fprintd-list` shows an enrolled finger, and restarted after each timeout or failed match while the lock is up. Whichever succeeds first unlocks; the reader's messages ("Failed to match…") appear in the password field.

**Login screen (SDDM), opt-in.** `~/Scripts/fingerprint.sh sddm-on` inserts, before `auth include system-login` in `/etc/pam.d/sddm` (the Arch wiki setup):

```
# kessel: fingerprint login (scripts/fingerprint.sh sddm-off removes this)
auth  [success=1 new_authtok_reqd=1 default=ignore]  pam_unix.so try_first_pass likeauth nullok
auth  sufficient  pam_fprintd.so
```

A typed password passes `pam_unix` and skips the reader; an empty one falls through to `pam_fprintd`. The script shows the diff and asks, refuses a file that doesn't have the expected line, backs it up to `/etc/pam.d/sddm.kessel-bak-<ts>`, and sets `fingerprint=true` in the installed theme (which then accepts Enter on an empty field and says *Touch the fingerprint sensor…*). `sddm-off` removes exactly those lines. Recovery over SSH: `sudo cp /etc/pam.d/sddm.kessel-bak-<ts> /etc/pam.d/sddm`.

A fingerprint login can't unlock GNOME Keyring or KWallet: they're encrypted with your password.
- **Cursor**: Bibata-Modern-Classic, as in end-4 (AUR `bibata-cursor-theme-bin`, installed with `--with-aur`).
- **Theme reach**: matugen colors flow into the island, Hyprland borders, kitty (16 colors), fish, Starship, fuzzel, Qt (qt6ct, Dolphin), KDE color scheme, GTK 3/4 + libadwaita (`gtk.css`, e.g. OmniGlyph), btop, yazi, the lock screen, and SDDM (on install).

## Root prompt

**Why root looked bare.** `sudo -i` starts root's login shell (bash) and `sudo -s` starts your shell (fish) as root. Both run with `HOME=/root`, and sudo clears `STARSHIP_CONFIG`, so neither reads your `~/.config/fish` or the themed Starship config: root got bash's `[root@host ~]#`.

**`~/Scripts/root-prompt.sh install`** (sudo) sets up root like this:

| File | What |
| --- | --- |
| `/root/.config/starship.toml` | a **copy** of your themed config (`~/.local/state/kessel/theme/starship.toml`, or the repo's `starship.toml`), with a marker line on top. The username segment uses `style_root`, so root shows as a red `root` pill |
| `/root/.bashrc` | `eval "$(starship init bash)"` for interactive shells (not on the TTY console), between `# >>> kessel prompt` / `# <<< kessel prompt` markers. The rest of the file is kept |
| `/root/.bash_profile` | created only if missing: sources `.bashrc`, because `sudo -i` is a login shell |
| `/root/.config/fish/conf.d/kessel-prompt.fish` | `starship init fish` for `sudo -s` (fish as root) |

Running `install` again replaces its own block instead of adding a second one. **`remove`** deletes the snippet file, the marked blocks (and `.bash_profile` if that was all it held), and `starship.toml` only if it still carries the marker.

**Why a copy, not a link.** Starship configs can run commands (`[custom]` modules). If root's prompt read a file your user can edit, anything running as your user could get code run as root the next time you open a root shell. The copy is owned by root, so changing it needs sudo, like everything else root runs.

**After a theme change** (wallpaper or light/dark) root keeps the old colours until you run `install` again; theme.sh can't update root's files without sudo.

## ~/Scripts

Every script lives in one place, `~/Scripts` (a symlink to this repo's `scripts/`):

- **`~/Scripts/`**: tools you run yourself (below). Every one that changes something supports `--dry-run` (`tool-paths.sh` only reads).
- **`~/Scripts/desktop/`**: what keybinds and the island run (`theme.sh`, `lock.sh`, `island.sh`, `translate.sh`, `bt-pair.sh`, screenshots…). You can run them too. The old path `~/.config/hypr/scripts/` still works: it's a symlink to this folder.

**`SUPER + /` → Scripts tab** lists all of them with their location, purpose and usage, read straight from each script's header comment (`scripts/desktop/scripts-index.sh`), so it never goes stale. Within each group they're ordered by importance (a `PRIORITY` list in that script), not alphabetically; an unranked script falls back to the end, alphabetical among the others there. Click one to copy its path. A new script shows up there automatically; give it a header like:

```sh
# myscript.sh — what it's for, in one line.
#
#   myscript.sh run        what this does
#   myscript.sh --dry-run  what that does
```

| Script | What it does |
| --- | --- |
| `~/Scripts/install.sh` | Fresh install / re-apply (packages + config links). Passes any `install.sh` flag through |
| `~/Scripts/update.sh` | Pull (if a remote exists) → re-apply config → regenerate shortcuts → reload Hyprland, restart island, re-apply theme. `--system` adds `pacman -Syu`, `--aur` adds `yay -Sua` |
| `~/Scripts/backup.sh` | `~/Backups/kessel/kessel-<ts>.tar.zst`: repo as a git bundle, package lists, theme/install state, notes, `~/.face`, wallpapers. Keeps 10 (`--keep N`). No secrets |
| `~/Scripts/uninstall.sh` | Undo every deployment newest-first, restoring the original files. Asks first; `--purge` also removes generated state. Never removes packages |
| `~/Scripts/sddm-theme.sh` | Login screen: `test` (window preview), `install` / `uninstall` (sudo) |
| `~/Scripts/fingerprint.sh` | `status`, `enroll [finger]`, `sddm-on` / `sddm-off` (sudo; fingerprint login at SDDM) |
| `~/Scripts/intelligence.sh` | Local models (Ollama) for the AI chat and pi: `status`, `setup [model]` (sudo: installs Ollama + `ollama-cuda` on NVIDIA, a 32K-context systemd drop-in, enables the service, pulls a model), `pull <model>` (switches the chat's model), `complete [model]` (Neovim code completion: picks a FIM model by GPU/RAM, registers it as `kessel-complete`) |
| `~/Scripts/desktop/calendar-events.sh` | Events from Thunderbird's offline calendar cache (read-only copy): a readable list in a terminal (`--days`, `--from`, `--calendars "[VF],proton"`), `--json` for the island's calendar. Only calendars with *Offline support* ticked in Thunderbird (calendar → Properties) are in that cache |
| `~/Scripts/photogimp-setup.sh` | Apply PhotoGIMP (Photoshop-style keymap, tool options, theme, splash for GIMP 3.x) from `photogimp/`: backs up GIMP's config first, then copies the preset in (a one-time seed, not a link: GIMP rewrites its config as you work). `status` shows whether it's applied. Start and close GIMP once before; GIMP must not be running |
| `~/Scripts/root-prompt.sh` | `install` / `remove` (sudo): the themed Starship prompt in root shells (`sudo -i`, `sudo -s`), root shown as a red pill. Copies the config (root must not read a file your user can edit); re-run after a theme change |
| `~/Scripts/ddc-brightness.sh` | `test` (list DDC-capable displays), `install` / `uninstall` (sudo): udev rule so the brightness slider can also reach external monitors |
| `~/Scripts/gen-shortcuts.sh` | Rebuild `docs/SHORTCUTS.md` from `keybinds.lua` |
| `~/Scripts/tool-paths.sh` | Where node, npm, nvm, python, pip, uv, pi, gh, docker… (and claude/codex if installed) resolve in a fresh fish, with versions; names the folder of a tool that's installed but not on PATH. `tool-paths.sh <tool>…` checks only those. PATH itself comes from `.config/fish/conf.d/paths.fish` |

## How config deployment works

Each entry in `profiles/minimal.links` becomes a **symlink** from `~` into this repo. Editing through `~/.config/...` therefore edits the repository, and `git status` shows the change.

- If something already exists at a link target, it is **moved** (never deleted) to `~/.local/state/dot-files/backups/<timestamp>/`, with a diff preview printed first.
- Every run that changes something writes `backups/<timestamp>/MANIFEST`, which is what `--rollback` replays.
- gsettings font and color values are recorded too, so rollback restores the previous values.

## Performance note (no GPU)

On a VM or other system without a GPU render node, `general.lua` disables blur and shadows automatically. The island also stays small when idle. This keeps software rendering sane; on the development VM it reduced Hyprland CPU use from roughly 110% to 9%. Systems with a usable GPU keep the effects.
