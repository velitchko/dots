# SPDX-License-Identifier: GPL-3.0-or-later
# Syntax colours are set as *universal* variables by ~/.config/hypr/scripts/theme.sh
# from the matugen palette (running shells update instantly). These are only
# fallbacks for a machine where theme.sh hasn't run yet.
status is-interactive; or return

# Use Kitty's live ANSI slots (4 primary, 5 tertiary, 6 secondary), not fixed RGB.
if test "$TERM" != linux
    if not set -q FZF_DEFAULT_OPTS; and not set -q FZF_DEFAULT_OPTS_FILE; and not set -q KESSEL_NO_FZF
        set -gx FZF_DEFAULT_OPTS '--color=16,fg:-1,bg:-1,fg+:-1,bg+:-1,hl:5,hl+:5,pointer:4,marker:6,prompt:4,border:6,info:6 --border=rounded'
    end
    set -q BAT_THEME; or set -gx BAT_THEME ansi
end

set -q fish_color_command; or set -U fish_color_command blue
set -q fish_color_quote; or set -U fish_color_quote yellow
set -q fish_color_error; or set -U fish_color_error brred
set -q fish_color_comment; or set -U fish_color_comment brblack
set -q fish_color_autosuggestion; or set -U fish_color_autosuggestion brblack
