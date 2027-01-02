<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Local dictation (optional)

From the dots checkout on an already linked desktop:

```sh
./install.sh --with-dictation
```

On a new machine add `--apply-config`. Review the AUR build when prompted.
This flag explicitly opts into `voxtype-bin` via yay (bootstrapped if missing),
Arch's `wtype` and a one-time download of multilingual Whisper `base` (~142 MiB).
`--with-aur` alone does not install dictation. The normal base packages are
checked as usual. **Log in again or press Ctrl+Super+R** to reload Hyprland and
restart the island. Finish any recording before restarting.

## Use

- **Alt+Space** starts recording. Speak after the mic pill appears. Press
  **Alt+Space** again to stop; release Alt and keep the destination focused
  until transcription finishes. `wtype` types into the focused input, not
  necessarily the window where recording started. No automatic Enter or
  clipboard fallback. In Neovim enter insert mode first.
- **Alt+Esc** cancels a recording or pending transcription. Plain Esc and
  AltGr remain available to apps. Cancellation cannot retract delivered text.
- The bottom-center indicator follows the active monitor, including in focus
  mode. It is click-through. The bars show recent microphone levels using the
  same renderer as the music spectrum, not playback audio. The Voxtype audio
  bridge is preferred, then the existing CAVA mic meter, then just the timer.
  The pill disappears after delivery or cancellation. The default limit is 60 s.

Quickshell runs `voxtype daemon` and watches `voxtype status --follow --format json`.
No systemd unit, input group membership, raw input hotkey, or separate OSD is
needed. Do not start a second daemon. The model stays loaded while Kessel runs.

## Personal settings

The installer seeds `~/.config/voxtype/config.toml` once (mode 0600), **not**
a symlink. Existing unmanaged configs are rejected: back up your Voxtype
configuration outside the repo and move it aside before setup, then merge only
wanted settings. Keep the local engine, default mic and `state_file = "auto"`.
The starter disables history, failed recording retention and undelivered text
storage. Voxtype can keep the last transcript in its per-user runtime directory
for learning. Do not commit that data, recordings or your personal configuration.

Edit the existing sections in the private file, then restart the island:

```toml
[vocabulary]
terms = ["Voxtype", "Quickshell", "Hyprland"]

[text]
spoken_punctuation = true
smart_auto_submit = false

[text.replacements]
"vox type" = "Voxtype"
"quick shell" = "Quickshell"
```

Vocabulary guides recognition; spoken punctuation converts phrases such as
“comma”; replacements run afterwards and match case-insensitively. To teach a
correction, edit and select the corrected transcript, then run `voxtype learn
--from-selection` (Voxtype 2.0; may fall back to the clipboard). Review the
result in your private config. To fix the language, replace `language = "auto"`
under `[whisper]` with a language code such as `"en"`.

## Check and disable

`voxtype config validate-selection` checks the local model. `voxtype status
--format json` should report `idle` between recordings. If not, check
`voxtype doctor`, `qs -c kessel ipc show` and `hyprctl configerrors`. For a
manual smoke test, dictate into a disposable editor buffer and an Obsidian
scratch note. Confirm stop inserts once without Enter, cancellation inserts
nothing, and the same actions work offline after model setup.

To disable, cancel any recording, then rename the opt-in marker and reload:

```sh
mv ~/.config/voxtype/kessel.enabled ~/.config/voxtype/kessel.disabled
hyprctl reload && ~/Scripts/desktop/island.sh restart
```

Reverse the rename and reload to re-enable. While disabled the shortcuts are
not reserved. To uninstall, leave disabled, remove `voxtype-bin` and (only if
unused elsewhere) `wtype` with pacman. The model under `~/.local/share/voxtype/models/`
and the private config are intentionally left for you to keep or remove.
