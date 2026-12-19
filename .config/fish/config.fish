# SPDX-License-Identifier: GPL-3.0-or-later
# Fish — default interactive shell (end-4-style experience, written from scratch).
# Bash stays installed as the recovery shell (SUPER+SHIFT+Return → kitty bash --norc).

# PATH (~/.local/bin, npm, pnpm, cargo, go, …): conf.d/paths.fish

if status is-interactive
    set -g fish_greeting
    if command -q fastfetch
        # Follow the config symlink to the bundled ANSI logo.
        set -l config_dir (path dirname (path resolve (status filename)))
        fastfetch --config "$config_dir/fastfetch.jsonc" --file-raw "$config_dir/refhub.txt"
    end

    # Starship with a transient prompt (old prompts collapse to the glyph).
    # The plain Linux console can't draw the Nerd Font pills, so skip it there.
    if test "$TERM" != linux; and command -q starship
        # matugen-coloured copy written by ~/.config/hypr/scripts/theme.sh (falls back to ~/.config/starship.toml)
        set -l themed ~/.local/state/kessel/theme/starship.toml
        test -r $themed; and set -gx STARSHIP_CONFIG $themed
        starship init fish | source
        enable_transience
    end
end
