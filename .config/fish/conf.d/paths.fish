# SPDX-License-Identifier: GPL-3.0-or-later
# User bin directories on PATH, in one place: npm/node CLIs (pi, codex, claude,
# netlify…), pnpm, cargo, go, bun, deno. Only directories that exist are added,
# so a missing toolchain costs nothing. Global (-g) on purpose: no universal
# variables, so removing a line here really removes the entry.
# Check what resolves where: ~/Scripts/tool-paths.sh

# npm's global prefix (`npm config get prefix` costs ~200 ms, so read it directly):
# $NPM_CONFIG_PREFIX, else prefix= in ~/.npmrc (e.g. ~/.npm-global, where an
# `npm i -g` without sudo puts pi/codex).
set -l npm_prefix $NPM_CONFIG_PREFIX
if test -z "$npm_prefix"; and test -r ~/.npmrc
    set npm_prefix (string replace -r '^\s*prefix\s*=\s*' '' -- (string match -r '^\s*prefix\s*=.*' < ~/.npmrc))[1]
    set npm_prefix (string replace -r '^~' $HOME -- $npm_prefix)
end

set -l dirs
test -n "$npm_prefix"; and set -a dirs $npm_prefix/bin
set -a dirs \
    (set -q PNPM_HOME; and echo $PNPM_HOME; or echo ~/.local/share/pnpm) \
    ~/.cargo/bin \
    (set -q GOPATH; and echo $GOPATH/bin; or echo ~/go/bin) \
    ~/.bun/bin \
    ~/.deno/bin

for d in $dirs
    test -d $d; and fish_add_path -g $d
end
# Last, so it ends up first: CLIs installed by the dots (./install.sh --with-pi,
# --with-dev) and Claude Code live here and win over older global copies.
fish_add_path -g ~/.local/bin
