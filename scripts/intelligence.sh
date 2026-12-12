#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# ~/Scripts/intelligence.sh — local models (Ollama) for the AI chat (SUPER+I).
#
#   intelligence.sh status           package, service, API, pulled models, chat's model
#   intelligence.sh setup [model]    install + start Ollama (32K context), pull a model (default qwen2.5:3b), point the chat at it (sudo)
#   intelligence.sh pull <model>     pull another model and make it the chat's Ollama model
#   intelligence.sh complete [model] code completion for Neovim: pick a FIM model for this hardware, register it as kessel-complete
#   …add --dry-run to setup / pull / complete to only show what would happen
#
# Completion (Neovim ghost text, .config/nvim/lua/plugins/complete.lua) gets its
# own Ollama model name, `kessel-complete`, so the editor config is the same on
# every machine and only this script knows the hardware:
#   NVIDIA (ollama-cuda) or AMD (ollama-rocm) with ≥ 12 GB VRAM  qwen2.5-coder:14b
#   … with ≥ 6 GB VRAM                                           qwen2.5-coder:7b
#   CPU / iGPU, ≥ 12 GB RAM                                      JetBrains Mellum 4B base (Q8_0, Hugging Face)
#   CPU / iGPU, less RAM                                         qwen2.5-coder:1.5b
# `complete <model>` overrides the pick (any Ollama or hf.co/… model whose
# template supports FIM); context sizes still follow the hardware.
#
# Why a script and not install.sh: ollama ships a system service, and the
# installer never enables services (AGENTS.md rule 3). Running this is the
# explicit opt-in, once per machine.
#
# GPU: an NVIDIA card gets ollama-cuda as well (Ollama loads it on its own);
# everything else runs on the CPU, which is fine for 3B models. Override the
# extra package with OLLAMA_GPU_PKG=ollama-rocm (or "" for none).
#
# The chat's settings (~/.local/state/kessel/ai/settings.json) are only filled
# in, never overridden: an Ollama model you already picked stays, and so does
# a different provider. `pull` sets the Ollama model explicitly.
set -euo pipefail
repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
source "$repo/installer/common.sh"

api="http://localhost:11434"
default_model="qwen2.5:3b"
settings="$HOME/.local/state/kessel/ai/settings.json"

args=()
for a in "$@"; do if [[ $a == --dry-run ]]; then DRY_RUN=1; else args+=("$a"); fi; done
set -- "${args[@]+"${args[@]}"}"

api_up() { curl -fsS --max-time 2 "$api/api/version" >/dev/null 2>&1; }
chat_model() { jq -r '.providerModels.ollama // empty' "$settings" 2>/dev/null || true; }

gpu_pkg() {
    if [[ -n ${OLLAMA_GPU_PKG+x} ]]; then printf '%s' "$OLLAMA_GPU_PKG"; return; fi
    # Not `lspci | grep -q`: with pipefail, grep -q quitting early SIGPIPEs lspci and the match reads as a failure.
    local pci; pci="$(lspci 2>/dev/null || true)"
    if grep -Eqi '(vga|3d).*nvidia' <<<"$pci"; then printf 'ollama-cuda'; fi
}

install_pkgs() {
    local want=(ollama) missing=() g
    g="$(gpu_pkg)"; [[ -n $g ]] && want+=("$g")
    for p in "${want[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p"); done
    if (( ${#missing[@]} )); then run sudo pacman -S --needed "${missing[@]}"
    else ok "installed: ${want[*]}"; fi
}

start_service() {
    if systemctl is-enabled ollama.service >/dev/null 2>&1 && systemctl is-active ollama.service >/dev/null 2>&1; then
        ok "ollama.service enabled and running"
    else
        run sudo systemctl enable --now ollama.service
    fi
    (( DRY_RUN )) && return 0
    for _ in $(seq 30); do api_up && { ok "API answering on $api"; return 0; }; sleep 0.5; done
    die "ollama.service started but $api doesn't answer: journalctl -u ollama -b"
}

# Ollama serves 4096 tokens of context by default, whatever the model supports:
# far too little for agentic coding (pi), where the system prompt and tool
# definitions alone take several thousand. A drop-in raises it for every client.
# 32768 matches what pi/kessel/extensions/ollama.ts tells pi the window is.
ctx_len=32768
ctx_dropin=/etc/systemd/system/ollama.service.d/kessel-context.conf
set_context() {
    if grep -qx "Environment=OLLAMA_CONTEXT_LENGTH=$ctx_len" "$ctx_dropin" 2>/dev/null; then
        ok "context length $ctx_len ($ctx_dropin)"; return 0
    fi
    info "context length → $ctx_len (systemd drop-in; remove the file to undo)"
    run sudo mkdir -p "$(dirname "$ctx_dropin")"
    if (( DRY_RUN )); then info "[dry-run] write $ctx_dropin"
    else printf '[Service]\nEnvironment=OLLAMA_CONTEXT_LENGTH=%s\n' "$ctx_len" | sudo tee "$ctx_dropin" >/dev/null; fi
    run sudo systemctl daemon-reload
    if systemctl is-active ollama.service >/dev/null 2>&1; then run sudo systemctl restart ollama.service; fi
}

pull_model() {
    if ollama list 2>/dev/null | awk 'NR > 1 { print $1 }' | grep -qxF "$1"; then ok "model $1 already pulled"
    else run ollama pull "$1"; fi
}

# set_chat_model MODEL force — fill providerModels.ollama (force=1 overrides an existing one).
set_chat_model() {
    local cur; cur="$(chat_model)"
    if [[ $cur == "$1" ]]; then ok "AI chat already uses $1"; return 0; fi
    if [[ -n $cur && $2 == 0 ]]; then info "AI chat keeps its Ollama model $cur (intelligence.sh pull $1 to switch)"; return 0; fi
    if (( DRY_RUN )); then info "[dry-run] set AI chat's Ollama model to $1 in $settings"; return 0; fi
    mkdir -p "$(dirname "$settings")"
    local tmp; tmp="$(mktemp)"
    { cat "$settings" 2>/dev/null || echo '{}'; } \
        | jq --arg m "$1" '(if type == "object" then . else {} end)
                           | .provider //= "ollama" | .providerModels = ((.providerModels // {}) + {ollama: $m})' > "$tmp"
    mv "$tmp" "$settings"
    ok "AI chat's Ollama model: $1"
    # The island reads settings.json only at startup (and would write its old
    # values back on the next change), so reload it if it's running.
    if pgrep -x qs >/dev/null || pgrep -x quickshell >/dev/null; then
        "$repo/scripts/desktop/island.sh" restart >/dev/null 2>&1 && info "island restarted to pick it up" \
            || warn "restart the island to pick it up: ~/.config/hypr/scripts/island.sh restart"
    fi
}

# ── Code completion ────────────────────────────────────────────────────────────
complete_alias="kessel-complete"
complete_state="$HOME/.local/state/kessel/ai/complete.json"
mellum="hf.co/JetBrains/Mellum-4b-base-gguf:Q8_0"

# Largest VRAM (MiB) that Ollama can actually use: a GPU counts only with its backend installed.
vram_mib() {
    local best=0 v f
    if pacman -Qq ollama-cuda >/dev/null 2>&1 && command -v nvidia-smi >/dev/null; then
        while read -r v; do [[ $v =~ ^[0-9]+$ ]] && (( v > best )) && best=$v; done \
            < <(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null || true)
    fi
    if pacman -Qq ollama-rocm >/dev/null 2>&1; then
        for f in /sys/class/drm/card*/device/mem_info_vram_total; do
            [[ -r $f ]] || continue
            v=$(( $(<"$f") / 1048576 )); (( v > best )) && best=$v
        done
    fi
    printf '%s' "$best"
}
ram_gib() { awk '/^MemTotal:/ { print int($2 / 1048576) }' /proc/meminfo; }

# Sets tier, base, chars (minuet context, characters), num_ctx, max_tokens, timeout.
# On a CPU, prompt processing dominates latency, so the context stays small there.
complete_pick() {
    local vram ram; vram="$(vram_mib)"; ram="$(ram_gib)"
    if   (( vram >= 12000 )); then tier="GPU ${vram} MiB"; base="qwen2.5-coder:14b"; chars=12000; num_ctx=4096; max_tokens=128; timeout=3
    elif (( vram >= 6000 ));  then tier="GPU ${vram} MiB"; base="qwen2.5-coder:7b";  chars=8000;  num_ctx=4096; max_tokens=96;  timeout=3
    elif (( ram >= 12 ));     then tier="CPU, ${ram} GiB RAM"; base="$mellum";      chars=1500;  num_ctx=2048; max_tokens=48;  timeout=6
    else                           tier="CPU, ${ram} GiB RAM"; base="qwen2.5-coder:1.5b"; chars=2000; num_ctx=2048; max_tokens=48; timeout=3
    fi
}

# Mellum is suffix-first (SPM): <fim_suffix>AFTER<fim_prefix>BEFORE<fim_middle>, per its model
# card. Its GGUF ships no FIM template, so we supply one; Ollama fills .Suffix from the request.
mellum_modelfile() {
    cat <<EOF
FROM $1
TEMPLATE """{{- if .Suffix }}<fim_suffix>{{ .Suffix }}<fim_prefix>{{ .Prompt }}<fim_middle>
{{- else }}{{ .Prompt }}{{- end }}"""
PARAMETER num_ctx $2
PARAMETER stop "<|endoftext|>"
PARAMETER stop "<fim_prefix>"
PARAMETER stop "<fim_suffix>"
PARAMETER stop "<fim_middle>"
PARAMETER stop "<filename>"
EOF
}

setup_complete() {
    local override="${1:-}" tier base chars num_ctx max_tokens timeout
    complete_pick
    [[ -n $override ]] && base="$override"
    step "Code completion ($tier)"
    info "model: $base → $complete_alias"
    pull_model "$base"

    local mf; mf="$(mktemp)"
    if [[ ${base,,} == *mellum* ]]; then
        mellum_modelfile "$base" "$num_ctx" > "$mf"
    else
        # Library coder models carry their own FIM template; refuse ones that don't.
        if (( ! DRY_RUN )) && ! ollama show --template "$base" 2>/dev/null | grep -q '\.Suffix'; then
            die "$base has no fill-in-the-middle template (.Suffix): pick a coder/FIM model"
        fi
        printf 'FROM %s\nPARAMETER num_ctx %s\n' "$base" "$num_ctx" > "$mf"
    fi
    run ollama create "$complete_alias" -f "$mf"; rm -f "$mf"

    if (( DRY_RUN )); then info "[dry-run] write $complete_state"; return 0; fi
    mkdir -p "$(dirname "$complete_state")"
    jq -n --arg model "$complete_alias" --arg base "$base" --arg tier "$tier" \
          --argjson chars "$chars" --argjson max "$max_tokens" --argjson timeout "$timeout" \
          '{model: $model, base: $base, tier: $tier, endpoint: "http://localhost:11434/v1/completions",
            context_window: $chars, max_tokens: $max, request_timeout: $timeout}' > "$complete_state"
    ok "Neovim settings: $complete_state"

    # Smoke test through the same endpoint and fields minuet uses. The first call also loads the model.
    local t0 out; t0=$(date +%s%N)
    out="$(curl -fsS --max-time 120 "$api/v1/completions" -H 'Content-Type: application/json' \
        -d "$(jq -n --arg m "$complete_alias" '{model: $m, prompt: "def fib(n):\n    ", suffix: "\n\nprint(fib(10))\n", max_tokens: 32, temperature: 0.1}')" \
        | jq -r '.choices[0].text // empty')" || die "completion request failed: journalctl -u ollama -b"
    ok "test completion in $(( ($(date +%s%N) - t0) / 1000000 )) ms (cold): $(head -c 80 <<<"$out" | sed -z 's/\n/⏎/g')"
    info "restart Neovim to load minuet-ai.nvim; <Tab> accepts ghost text"
}

case "${1:-status}" in
    status)
        if pacman -Qq ollama >/dev/null 2>&1; then ok "ollama installed ($(pacman -Q ollama | cut -d' ' -f2))"
        else warn "ollama not installed: intelligence.sh setup"; exit 0; fi
        g="$(gpu_pkg)"
        if [[ -n $g ]]; then
            if pacman -Qq "$g" >/dev/null 2>&1; then ok "$g installed"; else warn "$g missing (GPU detected): intelligence.sh setup"; fi
        else info "no GPU backend (CPU inference)"; fi
        if grep -q OLLAMA_CONTEXT_LENGTH "$ctx_dropin" 2>/dev/null; then ok "context: $(sed -n 's/.*OLLAMA_CONTEXT_LENGTH=//p' "$ctx_dropin") tokens"
        else warn "context: Ollama default (4096, too small for pi): intelligence.sh setup"; fi
        if systemctl is-active ollama.service >/dev/null 2>&1; then ok "ollama.service running"
        else warn "ollama.service not running: intelligence.sh setup"; fi
        if api_up; then
            ok "API answering on $api"
            models="$(ollama list 2>/dev/null | awk 'NR > 1 { print $1 }' | tr '\n' ' ')"
            if [[ -n $models ]]; then ok "models: $models"; else warn "no models pulled: intelligence.sh pull $default_model"; fi
        fi
        m="$(chat_model)"
        if [[ -n $m ]]; then ok "AI chat's Ollama model: $m"; else info "AI chat has no Ollama model set"; fi
        if [[ -f $complete_state ]]; then ok "code completion: $complete_alias = $(jq -r '"\(.base) (\(.tier))"' "$complete_state")"
        else info "no code completion model: intelligence.sh complete"; fi
        ;;
    setup)
        model="${2:-$default_model}"
        step "Ollama"
        install_pkgs
        set_context
        start_service
        step "Model $model"
        pull_model "$model"
        set_chat_model "$model" 0
        ;;
    pull)
        [[ -n ${2:-} ]] || die "usage: intelligence.sh pull <model>   (e.g. qwen2.5:7b, llama3.2:3b)"
        api_up || (( DRY_RUN )) || die "Ollama isn't running: intelligence.sh setup"
        pull_model "$2"
        set_chat_model "$2" 1
        ;;
    complete)
        # No set_context: kessel-complete sets its own num_ctx (the 32K drop-in is for pi).
        step "Ollama"
        install_pkgs
        start_service
        setup_complete "${2:-}"
        ;;
    -h|--help|help)
        sed -n '3,9p' "$0" | sed 's/^# \{0,1\}//'
        ;;
    *)
        die "unknown command '$1' (status | setup [model] | pull <model> | complete [model])"
        ;;
esac
