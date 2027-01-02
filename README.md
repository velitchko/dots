# dots

![Arch Linux](https://img.shields.io/badge/Arch_Linux-1793D1?logo=archlinux&logoColor=white)
![Hyprland](https://img.shields.io/badge/Hyprland-0.57_(Lua)-58E1FF?logo=hyprland&logoColor=white)
![Quickshell](https://img.shields.io/badge/Quickshell-0.3-8A63D2)
![Shell](https://img.shields.io/badge/shell-fish-4AAE47?logo=fishshell&logoColor=white)
![License](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)

My Arch Linux desktop: **Hyprland** (Lua config), **Quickshell**, and a dynamic island instead of a bar. Accents come from the wallpaper; the base is pitch black (dark) or eggshell (light).

> **Personal dotfiles, use at your own risk.** Tuned to my hardware and habits, no support. Read the scripts, start with `--dry-run`, keep a backup.

![The island: resting view with countdown pill, gear and bell, then the Time, Music, Metrics and Minimal perspectives](docs/screenshots/island.png)

| Quick settings | Light mode |
| --- | --- |
| ![Quick settings](docs/screenshots/quick-settings.png) | ![Quick settings in light mode](docs/screenshots/quick-settings-light.png) |
| **Launcher** (apps, calculator, URLs, translation) | **Notifications** (calendar, weather) |
| ![Launcher](docs/screenshots/launcher.png) | ![Notifications](docs/screenshots/notifications.png) |
| **Wallpaper & theme** | **Timer** |
| ![Wallpaper picker](docs/screenshots/wallpaper.png) | ![Timer](docs/screenshots/timer.png) |
| **Shortcuts** (`SUPER+/`) | **Shortcuts** in light mode |
| ![Shortcuts](docs/screenshots/shortcuts.png) | ![Shortcuts in light mode](docs/screenshots/shortcuts-light.png) |
| **Scripts** (`SUPER+/`, Tab) | **AI chat** (`SUPER+I`) |
| ![Scripts tab](docs/screenshots/scripts.png) | ![AI chat](docs/screenshots/ai-chat.png) |

<sub>Screenshots are the real island components rendered offscreen on a VM (no Wi-Fi or audio hardware there; the battery is simulated).</sub>

## What's in it

- **Island** (Quickshell): workspaces, time, weather, media, system stats, battery. Scroll over it to switch view (Overview · Time · Music · Metrics · Minimal). It morphs into panels: quick settings, notifications, launcher, clipboard, workspace overview, notes, media, mixer, timer, wallpaper, shortcuts, calendar. A calendar bubble right of the bell shows today's date and opens the calendar: month with event dots, upcoming events, week number, world clocks. Events come from Thunderbird (its offline cache, calendars picked in `Config.qml`); a chip beside the island counts down to the next one and a notification comes 10 minutes before. Small pills beside it show a running countdown, mic/camera/screen use (click to mute the mic) and pending updates.
- **AI chat** (`SUPER+I`): a floating, resizable window — Ollama (local), Anthropic, OpenAI, or any self-hosted OpenAI-compatible server. Real markdown + syntax highlighting + LaTeX math, named/switchable sessions, a per-reply system prompt for steering a small local model. API keys only (no subscription login), stored in the system keyring.
- **Terminal:** kitty + fish + Starship. **Editor:** Neovim (LazyVim).
- **Launchers:** island launcher (`SUPER+R` or tap `SUPER`) and fuzzel (`SUPER+SHIFT+Space`) as fallback.
- **Theme:** one script recolors everything from the wallpaper (island, Hyprland, kitty, fish, GTK, Qt/KDE, Neovim, lock, login).
- **Lock + login:** Quickshell lock screen and a matching SDDM theme.
- **Safe:** configs are symlinks into this repo, every deployment can be rolled back, and the desktop still works if Quickshell is down.

## Install

Fresh Arch with Hyprland and SDDM. The first command is a dry run.

```sh
sudo pacman -S --needed git
git clone https://github.com/velitchko/dots ~/dot-files && cd ~/dot-files

./install.sh --dry-run --with-aur --apply-config   # 1. preview (changes nothing)
./install.sh --with-aur --apply-config             # 2. packages + config links + theme
./install.sh --set-shell                           # 3. optional: fish as login shell
~/Scripts/sddm-theme.sh install                    # 4. optional: login screen (sudo)
~/Scripts/root-prompt.sh install                   #    optional: themed prompt for root shells too (sudo)
./install.sh --check                               # 5. verify
```

Log out and back in once. Then see **Laptop** and **Translation** below if you want them.

| Flag | What it does |
| --- | --- |
| `--apply-config` | Link configs into `~` (anything replaced is backed up) and generate the theme |
| `--with-aur` | AUR extras via yay (installs yay if needed): OmniGlyph emoji picker, Bibata cursor, hyprmoncfg display manager |
| `--with-desktop` | OpenRGB for theme lighting at login (skipped on base and laptop installs) |
| `--with-laptop` | Bluetooth, power profiles, laptop audio firmware (see **Laptop**) |
| `--with-translate` | Offline translation (see **Translation**) |
| `--with-tex` | Full TeX Live for LaTeX in Neovim (~2.8 GB) |
| `--with-dev` | Developer toolchain: Docker, nvm (+ fish wrapper), pnpm, tsc, pip, yq, httpie, gh, PostgreSQL, adb; netlify CLI (npm, into `~/.local`); Supabase CLI with `--with-aur` too. Services stay off: see the header of `pkglist-dev.txt` |
| `--with-pi` | The [pi](https://pi.dev) coding agent set up close to Claude Code / Codex (see [`docs/PI.md`](docs/PI.md)) |
| `--with-dictation` | [Local dictation](docs/DICTATION.md): Voxtype (AUR via yay), multilingual Whisper base (~142 MiB), wtype and a bottom-center mic pill. `Alt+Space` toggles; `Alt+Esc` cancels. |
| `--set-shell` | Make fish the login shell |
| `--skip-packages` | Only config / extras, no package install |
| `--rollback [ts]` | Undo a config deployment |
| `--dry-run` | Show what would happen |

The installer never enables services, never touches SSH, network or firewall, and never handles secrets.

## Laptop

```sh
./install.sh --with-laptop                            # bluez, power-profiles-daemon, fprintd, sof-firmware, alsa-ucm-conf
sudo systemctl enable --now bluetooth                 # the installer never enables services
sudo systemctl enable --now power-profiles-daemon     # Saver / Balanced / Performance in quick settings
systemctl --user restart wireplumber                  # once, so Bluetooth audio devices show up
```

- **Quick settings** (`SUPER+A`) then shows Wi-Fi, Bluetooth, battery and power modes. Each row says what's missing (e.g. "Service off: …") instead of disappearing.
- **VPN shield:** left-click when off to pick a Tailscale exit before authorization. Left-click when on to disable exit routing without disconnecting the mesh; right-click to switch directly. Browse country → city → server, or search by location, hostname or IP. **Use any** pins one online server in that location; **Automatic** lets Tailscale choose and switch globally (`auto:any`). Star servers for later. Favorites and the last eight successful server selections are stored locally per device. Esc backs out without applying a choice. Amber means changing, pending or offline. Hover for the exit address and public IP/location (ipinfo.io); status refreshes on hover and every five seconds. WireGuard and OpenConnect are indicators only.
- **Wi-Fi:** click the row to see networks. Open networks connect directly, others ask for a password. Hover a saved network to forget it. "Hidden network, VPN, more…" opens NetworkManager's editor.
- **Bluetooth:** "Nearby" devices pair with one click, then connect. Pairing runs through `~/.config/hypr/scripts/bt-pair.sh` (BlueZ needs a pairing agent). Devices that need a typed PIN (some keyboards) still need `bluetoothctl`.
- **Audio:** expand the output / microphone row to switch devices (Bluetooth headsets appear here once connected).
- **Fingerprint reader:** see below.
- **No sound devices at all?** Most laptops since ~2018 need `sof-firmware` (included in `--with-laptop`). Reboot after installing.
- **Beeping in terminals / TTYs?** That's the PC speaker. Turn it off with:
  ```sh
  printf 'blacklist pcspkr\nblacklist snd_pcsp\n' | sudo tee /etc/modprobe.d/nobeep.conf
  ```
- **Displays:** `monitors.lua` arranges them automatically and re-applies on hot-plug: one external display goes to the **left** of the laptop; with three, the main one sits in the middle (set `MAIN_MONITOR`). Workspaces 1-10 are bound to specific monitors by that same left-to-right position, re-applied on hot-plug too: 1-10 on a single monitor, 1-5 / 6-10 with two, 1-3 (middle) / 4-6 (left) / 7-9 (right) with three.
- **External monitor brightness:** the brightness slider (`SUPER+A`) also reaches external monitors over DDC/CI, at the same percentage as the laptop panel — one slider, every screen together, not independent per-monitor control. Needs `ddcutil` (installed with the base profile) and a one-time udev rule, since `/dev/i2c-*` is root-only by default:
  ```sh
  ~/Scripts/ddc-brightness.sh test       # list what ddcutil can already see (no root)
  ~/Scripts/ddc-brightness.sh install    # udev rule + i2c group membership (sudo)
  ```
  Without that rule, external monitors are just skipped — the laptop panel keeps working as before. A monitor that doesn't support DDC/CI brightness control is skipped too, silently.
- **Display manager (optional):** [hyprmoncfg](https://github.com/crmne/hyprmoncfg) (`hyprmoncfg-git`, installed with `--with-aur`) lets you drag displays into place and save profiles. Once you apply a layout it takes over from `monitors.lua`, including the workspace plan if the profile has one. Delete `~/.config/hypr/hyprmoncfg-monitors.lua` to go back to the automatic layout.
  - **Profiles live in the repo**, one per machine, named after its hostname: `.config/hyprmoncfg/profiles/` (linked to `~/.config/hyprmoncfg/profiles`). `deathstar` is the desktop: left Dell · Razer (main) · right Dell (portrait), workspaces 1–3 left, 4–6 center, 7–9 right.
  - **New machine (e.g. the laptop):** arrange the screens in `hyprmoncfg`, then `hyprmoncfg save "$(hostnamectl hostname)"` and commit the new files. Profiles match by each screen's make/model/serial, so every machine only ever picks its own.
  - **Loading:** `systemctl --user enable --now hyprmoncfgd` (once per machine; the installer never enables services). It applies the matching profile at login and on plug/unplug and lid close.

### Fingerprint

`fprintd` comes with `--with-laptop` (it starts on demand, no service to enable).

```sh
~/Scripts/fingerprint.sh enroll        # touch the sensor until it says done (default: right index finger)
~/Scripts/fingerprint.sh status        # reader, enrolled fingers, login-screen state
```

- **Lock screen:** works right after enrolling. The field says *Password or fingerprint*; touch the sensor or type, whichever comes first. Nothing in `/etc` changes (the lock brings its own fingerprint PAM stack).
- **Login screen (optional):** `~/Scripts/fingerprint.sh sddm-on`, then `~/Scripts/sddm-theme.sh install`. At login, press **Enter on an empty password**, then touch the sensor; a typed password still works. It edits `/etc/pam.d/sddm` (shows the diff, asks, keeps a backup); `sddm-off` undoes it.
- A fingerprint login can't unlock a keyring (GNOME Keyring / KWallet need the password).

Details: [`docs/DESKTOP.md`](docs/DESKTOP.md#fingerprint).

## Root shells

By default a root shell (`sudo -i`, `sudo -s`) shows the plain bash prompt: root doesn't read your config. To give it the same themed Starship prompt, with `root` in a red pill so you always notice:

```sh
~/Scripts/root-prompt.sh install     # sudo; re-run after changing wallpaper or light/dark
~/Scripts/root-prompt.sh remove      # undo
```

What it changes and why it copies instead of linking: [`docs/DESKTOP.md`](docs/DESKTOP.md#root-prompt).

## Translation (offline)

Runs fully on your machine (Bergamot, the engine behind Firefox's translation). Needs a CPU with **AVX2** (any recent laptop; on a VM set the CPU type to `host`).

```sh
./install.sh --skip-packages --with-translate          # runtime + EN↔DE, EN↔BG (~150 MB)
~/.config/hypr/scripts/translate.sh status             # should print: ready
~/.config/hypr/scripts/translate.sh installed          # en-de, de-en, en-bg, bg-en
```

In the launcher (`SUPER+R`):

| Type | Translates |
| --- | --- |
| `>de good morning` | English → German |
| `>bg good morning` | English → Bulgarian |
| `>en Guten Morgen` | German → English (Latin text is assumed German) |
| `>en Добро утро` | Bulgarian → English (Cyrillic is detected) |
| `>de-bg Hallo` | any pair (goes through English) |

Enter copies the result. More languages: `translate.sh available`, then e.g. `translate.sh add en-fr`. If translating errors out, run `translate.sh repair` (fixes half-installed models) or `translate.sh add de-en` for a missing direction.

## Calendar pill (Thunderbird)

The pill reads Thunderbird's offline cache, not your calendar accounts directly. The names shipped in `Config.qml` are personal to this setup. Replace them with yours to choose which events appear in the calendar, next-event chip and reminders.

1. In Thunderbird's **Calendar** tab, right-click each network calendar you want, open **Properties**, enable **Offline support** and let it sync. Local-only calendars use a separate database that the pill doesn't read.
2. Edit `~/.config/quickshell/kessel/Config.qml`. Replace the existing `calendarNames` line with the display names from Thunderbird's calendar sidebar, for example:

   ```qml
   readonly property list<string> calendarNames: ["Work", "Personal"]
   ```

3. Save the file. If the island doesn't reload automatically, press `CTRL+SUPER+R`.

To check the next seven days from a terminal, use the same names separated by commas (requires `python-dateutil`):

```sh
~/.config/hypr/scripts/calendar-events.sh --calendars "Work,Personal"
```

If you see **Not in Thunderbird's offline cache**, check the names first. Renaming or removing a calendar in Thunderbird doesn't update `calendarNames`. The same warning appears if offline support is off or the cache has no event records for that calendar.

## Daily use

| Keys | Action |
| --- | --- |
| `SUPER + Return` · `SUPER + ALT + Return` | Terminal (kitty) · terminal below the current window |
| `SUPER + ALT + J` | Flip a split (side by side ↔ stacked) |
| tap `SUPER` · `SUPER + R` | Launcher |
| `SUPER + A` / `SUPER + ALT + N` | Quick settings / notifications |
| `SUPER + Tab` | Workspace overview (click to focus, drag to move) |
| `SUPER + V` · `SUPER + .` | Clipboard history · emoji picker |
| `SUPER + G` / `SUPER + SHIFT + G` | Notes (`~/Notes`) / kanban board |
| `SUPER + I` | AI chat (floating window) |
| `SUPER + M` / `SUPER + SHIFT + V` | Media player / volume mixer |
| `SUPER + ALT + T` | Timer + stopwatch (a pill shows the countdown beside the island) |
| `CTRL + SUPER + T` / `CTRL + SUPER + SHIFT + D` | Wallpaper picker / toggle light-dark |
| `SUPER + SHIFT + S` · `Print` | Frozen picker (arrows + Enter or click a window, drag a region, Esc to cancel) · full screen (→ `~/Pictures/Screenshots` + clipboard) |
| `SUPER + SHIFT + R` · `CTRL + ALT + R` | Record region · screen; same keys stop (→ `~/Videos/Recordings`) |
| `SUPER + SHIFT + C` | Color picker |
| `SUPER + E` · `SUPER + C` · `SUPER + W` · `SUPER + O` | Files · Neovim · browser · Obsidian |
| `SUPER + Q` · `SUPER + F` · `SUPER + D` | Close · fullscreen · float/tile window |
| `SUPER + 1…0` / `SUPER + ALT + 1…0` | Go to / send window to workspace |
| `SUPER + S` | Scratchpad |
| `SUPER + Space` | Focus mode (hide the island) — the launcher (`SUPER+R`) still opens on its own while hidden, instead of un-hiding everything |
| `SUPER + L` / `SUPER + SHIFT + L` | Lock / suspend |
| `CTRL + ALT + Delete` | Session menu |
| `CTRL + SUPER + R` | Reload Hyprland + restart the island |
| `SUPER + /` | All shortcuts (searchable panel; fuzzel if the island is down). **Tab** switches to every script: location, purpose, usage |

### Pills beside the island

| Pill | Shows | Click |
| --- | --- | --- |
| Countdown (left of ⚙) | time left of a running countdown; a pause icon while paused | opens the timer |
| Keyboard layout (left of ⚙ / the countdown) | `US` · `BG` (phonetic) · `DE`, only with more than one layout | next layout (also `ALT+SHIFT`, `SUPER+ALT+K`) |
| Privacy (red, right of 🔔) | mic (including dictation), camera, screen sharing or recording; successful screenshots pulse for 2 seconds after capture | **mic:** mute / unmute (grey crossed-out mic while muted; a red halo pulses while you talk). **camera:** jumps to the app using it (a webcam can't be muted, turn it off there) |
| Updates | number of pending package updates | runs the update in a terminal |

Full list: [`docs/SHORTCUTS.md`](docs/SHORTCUTS.md) (generated from `.config/hypr/keybinds.lua`, the single source of truth).

**Wallpapers:** drop images into `~/Pictures/Wallpapers`, pick one from quick settings or `CTRL+SUPER+T`. Accents follow the wallpaper; details in [`docs/THEME.md`](docs/THEME.md).

**Profile picture:** `~/.face` (shown round in the island, lock and login screen).

### AI chat

`SUPER + I` opens a floating window (drag/resize like any other window) with real markdown rendering — syntax-highlighted code, tables, and LaTeX math — not just plain text. It's off by default: no network traffic unless you configure a provider.

- **Providers:** Ollama (local, no key needed), Anthropic, OpenAI, or any self-hosted OpenAI-compatible server (llama.cpp, LM Studio, vLLM, …). Pick one per message from the gear icon; each remembers its own model name.
- **Local models:** `~/Scripts/intelligence.sh setup` installs Ollama (plus `ollama-cuda` on NVIDIA), enables its service, pulls `qwen2.5:3b` and selects it in the chat. Once per machine, sudo; `status` shows the state, `pull <model>` switches models. `complete` sets up local code completion for Neovim (ghost text) with a model sized for the machine's GPU/RAM (see [docs/NEOVIM.md](docs/NEOVIM.md)).
- **API keys** go straight into the system keyring (`secret-tool`) via stdin, never typed into a file or logged — no subscription login, Anthropic's and OpenAI's own terms don't allow a third-party app to route through a Claude.ai/ChatGPT plan.
- **System prompt:** one global prompt sent with every request, editable in Settings. The default steers a small local model toward terse, correct Arch/bash/fish answers — most useful there, since a small model needs more steering than a frontier one to stay on-topic. `qwen2.5-coder:3b` (`ollama pull qwen2.5-coder:3b`) is a reasonable default for this on a laptop without a GPU; the smaller `qwen2.5-coder:1.5b` is faster but noticeably more likely to hallucinate flags — treat anything it gives you as a draft, not gospel, especially destructive commands.
- **Sessions:** named, creatable, deletable, switchable from the Sessions view — a session auto-titles itself from its first message until you rename it.
- Copy or quote any message (the reply icon prefixes it with `>` and drops it into the input box). History lives in `~/.local/state/kessel/ai/`.

![AI chat settings: provider cards, system prompt](docs/screenshots/ai-chat-settings.png)

### GIMP (Photoshop-style)

`~/Scripts/photogimp-setup.sh` applies the vendored [PhotoGIMP](https://github.com/Diolinux/PhotoGIMP) preset (GPL-3.0) to GIMP 3: Photoshop shortcuts, tool options, theme and splash. It backs up your GIMP config first; `status` shows whether it's applied. Open and close GIMP once before running it, and keep GIMP closed while it runs.

### Interactive Fish

In a new Kitty shell, use **Ctrl+R** for history, **Ctrl+T** to insert file or
directory paths (Tab for multiple, `bat` previews 200 lines, `eza` lists folders),
and **Alt+C** to change directories. Both pickers include hidden paths but skip
`.git`, `.gitignore` and ignored entries, even outside repos (`rg` + `fd`).
Esc cancels. These replace Fish's
preset history search, transpose and capitalize actions, not custom bindings.
The Linux console keeps Fish defaults. Set `set -U KESSEL_NO_FZF 1` to opt out.
Existing `FZF_CTRL_T_*` or `FZF_ALT_C_*` command/options take precedence.

`z` jumps to frequently visited directories and `zi` picks interactively;
`cd` and the `eza` listings stay unchanged. Disable with `set -U KESSEL_NO_ZOXIDE 1`.
The optional `--with-dev` toolchain includes Lazydocker. If installed, `lzd`
is available automatically (`set -U KESSEL_NO_LZD 1` disables it); Docker access
is a separate prerequisite. Undo any flag with `set -eU NAME` and start a new shell.
For existing linked setups, `./install.sh` installs missing base tools; open a
new terminal afterwards. No manual Fish configuration is required.

**Super+Shift+B** opens btop. Other tools use native commands only: `vd`
(tables), `lnav` (logs), `doggo` (DNS), `dust` (disk use), `watchexec` (watch files).

### SSH and tmux

`tmux new -As work` opens a local Fish session with Starship and a matching
one-line Kessel bar. Ctrl+B then `d` detaches; repeat the command to return.
The local theme follows wallpaper and mode changes. Remote tmux uses its own
host's configuration.

In Kitty, `ssh -p 2222 user@machine` uses remote tmux when available and tries
reattachment after recognized network drops. `ssht --session work -p 2222 user@machine`
uses a name you can reopen from another window. `kitten ssh` skips tmux;
`command ssh` runs plain OpenSSH. See [SSH recovery and tmux basics](docs/SSH.md)
for prerequisites, opt-outs, limitations and the keys for detaching.

## Update

```sh
~/Scripts/update.sh            # pull, re-apply config, reload Hyprland, restart the island
~/Scripts/update.sh --system   # …and pacman -Syu  (--aur also updates AUR packages)
```

After pulling changes that add files to the island: `~/.config/hypr/scripts/island.sh restart`.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| Island broken or missing | Everything falls back (fuzzel, cliphist, dunst). `CTRL+SUPER+R` restarts it; `qs log -c kessel` shows errors |
| Hyprland config error | A banner names the file; rescue binds (`SUPER+Return`, `SUPER+R`) keep working. Check with `KESSEL_STRICT=1 Hyprland --verify-config -c ~/.config/hypr/hyprland.lua` |
| Wallpaper doesn't change | `theme.sh` starts `awww-daemon` if needed; check `pgrep -a awww-daemon` |
| A terminal keeps old colors | `~/.local/state/kessel/theme/kitty.log` shows what happened per kitty window |
| Bluetooth headset not in audio outputs | `systemctl --user restart wireplumber`, reconnect |
| Recording does nothing | A notification now says why; full-screen recording uses the focused display |
| Translation error | `translate.sh repair`, or `translate.sh add <pair>` |
| Fish broken | `SUPER+SHIFT+Return` opens plain bash; `chsh -s /usr/bin/bash` to switch back |
| `pi` / an npm CLI is "unknown command" | `~/Scripts/tool-paths.sh` shows where each tool resolves and where a missing one is; open a new terminal after `--apply-config` (PATH: `.config/fish/conf.d/paths.fish`) |
| Fingerprint isn't offered on the lock | `~/Scripts/fingerprint.sh status` (needs fprintd + an enrolled finger); then lock again |
| External monitor brightness doesn't change | `~/Scripts/ddc-brightness.sh test` (needs `ddcutil` installed and the udev rule set up first); if it finds nothing, the monitor likely doesn't support DDC/CI |
| Mic halo doesn't pulse | It needs `cava` and runs only while an app uses the mic and it isn't muted |
| Lock screen died | From SSH/TTY: `hyprctl --instance 0 eval 'hl.clear_crashed_lockscreen()'` |

## Rollback

Every `--apply-config` that changes something backs up replaced files to `~/.local/state/dot-files/backups/<timestamp>/`.

```sh
./install.sh --rollback --dry-run   # preview
./install.sh --rollback             # undo the latest deployment
~/Scripts/uninstall.sh              # undo all of them (never removes packages)
```

## More

- [`docs/SHORTCUTS.md`](docs/SHORTCUTS.md): every keybind
- [`docs/THEME.md`](docs/THEME.md): how colors flow from the wallpaper
- [`docs/DESKTOP.md`](docs/DESKTOP.md): lock and login screen, `~/Scripts`, how config deployment works, VMs without a GPU
- [`docs/NEOVIM.md`](docs/NEOVIM.md): the editor setup and its keys
- [`docs/DESIGN.md`](docs/DESIGN.md): decisions and why
- [`AGENTS.md`](AGENTS.md): repo map, rules and known pitfalls (read before changing things)
- [`CONTRIBUTING.md`](CONTRIBUTING.md) · [`INSPIRATIONS.md`](INSPIRATIONS.md)

GPL-3.0-or-later.
