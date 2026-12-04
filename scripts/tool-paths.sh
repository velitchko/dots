#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# ~/Scripts/tool-paths.sh — where node, npm, nvm, python, uv, pi… resolve in fish, and why not.
#
#   tool-paths.sh            report each tool (path + version) as fish sees it;
#                            claude and codex only when installed (optional)
#   tool-paths.sh <tool>…    report only these
#
# Asks a fresh interactive-free fish (`fish -c`, which loads conf.d/paths.fish),
# so the answer matches a new terminal, not this shell's possibly stale PATH.
# A missing tool that exists in a known bin dir is reported with that dir: then
# conf.d/paths.fish isn't linked (./install.sh --apply-config) or the dir isn't in it.
set -euo pipefail
repo="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
source "$repo/installer/common.sh"

tools=("$@") optional=()
if (( ${#tools[@]} == 0 )); then
    tools=(node npm npx pnpm nvm python python3 pip uv pi netlify supabase gh docker)
    optional=(claude codex)   # listed only when present
    tools+=("${optional[@]}")
fi
command -v fish >/dev/null || die "fish not installed"

# One fish call for all tools: "tool<TAB>path" (empty = not found). A fish
# function (nvm: our wrapper around Arch's bash nvm) reports as "fn:<file>".
mapfile -t rows < <(fish -c 'for t in $argv
    set -l p (command -s $t)
    test -z "$p"; and functions -q $t; and set p fn:(functions --details $t)
    printf "%s\t%s\n" $t "$p"
end' "${tools[@]}")

# Where a missing tool might be hiding.
search=("$HOME/.local/bin" "$HOME/.npm-global/bin" "$HOME/.local/share/pnpm" "$HOME/.cargo/bin" "$HOME/go/bin" "$HOME/.bun/bin" "$HOME/.deno/bin")
[[ -n ${NPM_CONFIG_PREFIX:-} ]] && search+=("$NPM_CONFIG_PREFIX/bin")

step "Tools on fish's PATH"
for r in "${rows[@]}"; do
    t=${r%%$'\t'*} p=${r#*$'\t'}
    if [[ $p == fn:* ]]; then
        v="$(timeout 5 fish -c "$t --version" 2>&1 | head -1 || true)"   # the nvm wrapper prints on stderr
        ok "$(printf '%-9s fish function %s' "$t" "${p#fn:}")${v:+  ($v)}"
    elif [[ -n $p ]]; then
        v="$(timeout 5 "$p" --version 2>&1 | head -1 || true)"
        ok "$(printf '%-9s %s' "$t" "$p")${v:+  ($v)}"
    else
        [[ " ${optional[*]} " == *" $t "* ]] && continue
        hit=""
        for d in "${search[@]}"; do [[ -x $d/$t ]] && { hit=$d; break; }; done
        if [[ -n $hit ]]; then warn "$(printf '%-9s not on PATH, but in %s (add it to conf.d/paths.fish)' "$t" "$hit")"
        else info "$(printf '%-9s not installed' "$t")"; fi
    fi
done
