# SPDX-License-Identifier: GPL-3.0-or-later
# Fish — default interactive shell (end-4-style experience, written from scratch).
# Bash stays installed as the recovery shell (SUPER+SHIFT+Return → kitty bash --norc).

# PATH (~/.local/bin, npm, pnpm, cargo, go, …): conf.d/paths.fish

if status is-interactive
    set -g fish_greeting
    # Keep narrow splits clear: the outer Kitty shell already showed the banner.
    if not set -q TMUX; and command -q fastfetch
        # Follow the config symlink to the bundled ANSI logo.
        set -l config_dir (path dirname (path resolve (status filename)))
        fastfetch --config "$config_dir/fastfetch.jsonc" --file-raw "$config_dir/refhub.txt"
    end

    # Arch ships the three widgets separately from fzf's Shift-Tab completion.
    if test "$TERM" != linux; and not set -q KESSEL_NO_FZF; and command -q fzf; and type -q fzf_key_bindings
        # $dir is resolved by the widget from the current token, not at startup.
        set -l dirs 'fd --hidden --no-require-git --exclude .git --exclude .gitignore --type d --print0 . -- "$dir"'
        if command -q rg; and command -q fd; and not set -q FZF_CTRL_T_COMMAND; and not set -q FZF_CTRL_T_OPTS
            set -l files 'rg --files --hidden --no-require-git --glob "!.git" --glob "!.gitignore" --null -- "$dir"'
            set -g FZF_CTRL_T_COMMAND "begin; $files; $dirs; end"
            set -g FZF_CTRL_T_OPTS --read0
            if command -q bat; and command -q eza
                set -g FZF_CTRL_T_OPTS "$FZF_CTRL_T_OPTS --preview='test -d {} && eza -a --git-ignore --color=always --ignore-glob=\".git|.gitignore\" -- {} || bat --color=always --paging=never --line-range=:200 -- {}'"
            end
        end
        if command -q fd; and not set -q FZF_ALT_C_COMMAND; and not set -q FZF_ALT_C_OPTS
            set -g FZF_ALT_C_COMMAND $dirs
            set -g FZF_ALT_C_OPTS --read0
        end
        # Keep explicit bindings in both emacs and vi insert mode.
        set -l saved
        for mode in default insert
            for key in ctrl-r ctrl-t alt-c
                set -a saved (bind --user -M $mode $key 2>/dev/null)
            end
        end
        fzf_key_bindings
        for binding in $saved
            eval $binding
        end
    end

    if not set -q KESSEL_NO_ZOXIDE; and command -q zoxide; and not type -q z; and not type -q zi
        zoxide init fish | source
    end
    if not set -q KESSEL_NO_LZD; and command -q lazydocker; and not type -q lzd
        alias lzd lazydocker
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
