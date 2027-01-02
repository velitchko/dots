# SPDX-License-Identifier: GPL-3.0-or-later
# Familiar shortcuts. Optional tools are only aliased when installed.
status is-interactive; or return

# kitty needs the full escape sequence to really clear scrollback
alias clear "printf '\033[2J\033[3J\033[1;1H'"
alias celar clear
alias claer clear
alias pamcan pacman
alias q 'qs -c kessel'

if test "$TERM" != linux; and command -q eza
    alias ls 'eza --icons=auto --group-directories-first'
    alias ll 'eza -l --icons=auto --git --group-directories-first'
    alias la 'eza -la --icons=auto --git --group-directories-first'
    alias lt 'eza --tree --level=2 --icons=auto'
else
    alias ll 'ls -lh --color=auto'
    alias la 'ls -lAh --color=auto'
end

# Kitty owns SSH integration. Only interactive logins opt into remote tmux;
# `kitten ssh` bypasses persistence, `command ssh` bypasses both layers.
if test "$TERM" = xterm-kitty; and command -q kitten
    function ssh --description 'Kitty SSH with remote session recovery'
        if set -q KESSEL_NO_SSH_RESUME; or not isatty stdin; or not isatty stdout; or not test -r ~/Scripts/ssh-session.py
            kitten ssh $argv
            return $status
        end
        if set -q argv[1]; and contains -- (string replace -r '^.*@' '' -- "$argv[-1]") $KESSEL_SSH_PLAIN
            kitten ssh $argv
            return $status
        end
        python -I ~/Scripts/ssh-session.py auto $argv
    end
    function ssht --wraps ssh --description 'Kitty SSH with a named remote tmux session'
        python -I ~/Scripts/ssh-session.py named $argv
    end
end

abbr -a -g g git
abbr -a -g gs 'git status -sb'
abbr -a -g gl 'git log --oneline --graph -20'
abbr -a -g hc hyprctl
abbr -a -g up 'sudo pacman -Syu'
abbr -a -g yup 'yay -Syu'
