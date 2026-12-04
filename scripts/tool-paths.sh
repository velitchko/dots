#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# ~/Scripts/tool-paths.sh — where node, npm, pi, claude, codex… resolve in fish, and why not.
#
#   tool-paths.sh            report each tool (path + version) as fish sees it
#   tool-paths.sh <tool>…    report only these
#
# Asks a fresh interactive-free fish (`fish -c`, which loads conf.d/paths.fish),
# so the answer matches a new terminal, not this shell's possibly stale PATH.
# A missing tool that exists in a known bin dir is reported with that dir: then
# conf.d/paths.fish isn't linked (./install.sh --apply-config) or the dir isn't in it.
set -euo pipefail
repo="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
source "$repo/installer/common.sh"

tools=("$@")
(( ${#tools[@]} )) || tools=(node npm npx pnpm pi claude codex qwen netlify supabase gh docker)
command -v fish >/dev/null || die "fish not installed"

# One fish call for all tools: "tool<TAB>path" (empty path = not found).
mapfile -t rows < <(fish -c 'for t in $argv; printf "%s\t%s\n" $t (command -s $t; or echo); end' "${tools[@]}")

# Where a missing tool might be hiding.
search=("$HOME/.local/bin" "$HOME/.npm-global/bin" "$HOME/.local/share/pnpm" "$HOME/.cargo/bin" "$HOME/go/bin" "$HOME/.bun/bin" "$HOME/.deno/bin")
[[ -n ${NPM_CONFIG_PREFIX:-} ]] && search+=("$NPM_CONFIG_PREFIX/bin")

step "Tools on fish's PATH"
for r in "${rows[@]}"; do
    t=${r%%$'\t'*} p=${r#*$'\t'}
    if [[ -n $p ]]; then
        v="$(timeout 5 "$p" --version 2>/dev/null | head -1 || true)"
        ok "$(printf '%-9s %s' "$t" "$p")${v:+  ($v)}"
    else
        hit=""
        for d in "${search[@]}"; do [[ -x $d/$t ]] && { hit=$d; break; }; done
        if [[ -n $hit ]]; then warn "$(printf '%-9s not on PATH, but in %s (add it to conf.d/paths.fish)' "$t" "$hit")"
        else info "$(printf '%-9s not installed' "$t")"; fi
    fi
done
