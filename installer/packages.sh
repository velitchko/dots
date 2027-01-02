# SPDX-License-Identifier: GPL-3.0-or-later
# Package steps: official repos (pacman) and optional AUR (yay, opt-in only).

# missing_pkgs MANIFEST — packages from MANIFEST not currently installed.
missing_pkgs() {
    local p
    while read -r p; do
        # pacman -T: installed under that name OR provided by another package
        # (e.g. hyprmoncfg-bin provides hyprmoncfg); -Qqg: a package group
        pacman -T "$p" >/dev/null 2>&1 || pacman -Qqg "$p" >/dev/null 2>&1 || echo "$p"
    done < <(read_manifest "$1")
}

step_packages() {
    local manifest="$REPO/${1:-pkglist.txt}"
    step "${2:-Official packages} ($(read_manifest "$manifest" | wc -l) in ${manifest##*/})"
    local missing p
    mapfile -t missing < <(missing_pkgs "$manifest")
    if (( ${#missing[@]} == 0 )); then
        ok "all installed"
        return
    fi
    for p in "${missing[@]}"; do
        pacman -Si "$p" >/dev/null 2>&1 || die "'$p' is not in the configured repositories"
    done
    info "missing: ${missing[*]}"
    run sudo pacman -S --needed "${missing[@]}"
}

# Install yay (AUR helper) from the AUR's prebuilt yay-bin, once.
bootstrap_yay() {
    info "yay not found — bootstrapping yay-bin from the AUR"
    local missing; mapfile -t missing < <(for p in git base-devel; do pacman -Qq "$p" >/dev/null 2>&1 || pacman -Qqg "$p" >/dev/null 2>&1 || echo "$p"; done)
    (( ${#missing[@]} )) && run sudo pacman -S --needed "${missing[@]}"
    local tmp; tmp="$(mktemp -d)"
    run git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    if (( DRY_RUN )); then info "[dry-run] (cd $tmp/yay-bin && makepkg -si)"; rm -rf "$tmp"; return 0; fi
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm) || { rm -rf "$tmp"; warn "yay bootstrap failed"; return 1; }
    rm -rf "$tmp"
    ok "yay installed"
}

step_aur() {
    local manifest="$REPO/${1:-pkglist-aur.txt}"
    step "${2:-Optional AUR packages (--with-aur)}"
    local missing
    mapfile -t missing < <(missing_pkgs "$manifest")
    if (( ${#missing[@]} == 0 )); then
        ok "all installed"
        return
    fi
    info "missing: ${missing[*]}"
    if ! command -v yay >/dev/null 2>&1; then
        bootstrap_yay || return 1
    fi
    run yay -S --needed "${missing[@]}"
}

step_dictation() {
    local dir="${XDG_CONFIG_HOME:-$HOME/.config}/voxtype"
    local config="$dir/config.toml" marker="$dir/kessel.enabled"
    # Never adopt an unrelated config: it could select remote transcription.
    if [[ -L $config || ( -e $config && ! -f $marker ) ]]; then
        die "Existing $config left untouched. See docs/DICTATION.md before opting in."
    fi
    step_packages pkglist-dictation.txt 'Dictation: Wayland output'
    step_aur pkglist-dictation-aur.txt 'Dictation: Voxtype (AUR)'
    step 'Dictation: download local Whisper base (~142 MiB)'
    run voxtype setup --download --model base --no-post-install
    # Seed once, not a dotfile link: voxtype learn edits this private copy.
    if [[ ! -e $config ]]; then
        run mkdir -p "$dir"
        run install -m 600 "$REPO/installer/voxtype.toml" "$config"
    fi
    run voxtype config validate-selection
    run touch "$marker"
    info 'Log in again or run: hyprctl reload && ~/Scripts/desktop/island.sh restart'
    info 'Alt+Space toggles dictation; Alt+Escape cancels. See docs/DICTATION.md.'
}

step_translate() {
    step "Offline translation (--with-translate)"
    local t="$REPO/.config/hypr/scripts/translate.sh"
    info "private Python 3.10 + bergamot (via uv) and models: en↔de, en↔bg (de↔bg pivots via en)"
    info "more languages later: ~/.config/hypr/scripts/translate.sh available | add <pair>"
    run "$t" setup en-de de-en en-bg bg-en
}

step_tex() {
    local manifest="$REPO/pkglist-tex.txt"
    step "LaTeX toolchain (--with-tex)"
    local missing
    mapfile -t missing < <(missing_pkgs "$manifest")
    if (( ${#missing[@]} == 0 )); then ok "all installed"; else
        info "missing: ${missing[*]}"
        run sudo pacman -S --needed "${missing[@]}"
    fi
}

step_laptop() {
    local manifest="$REPO/pkglist-laptop.txt"
    step "Laptop extras (--with-laptop)"
    local missing
    mapfile -t missing < <(missing_pkgs "$manifest")
    if (( ${#missing[@]} == 0 )); then ok "all installed"; else
        info "missing: ${missing[*]}"
        run sudo pacman -S --needed "${missing[@]}"
    fi
    info "services are NOT enabled by the installer; if wanted:"
    info "  sudo systemctl enable --now bluetooth.service power-profiles-daemon.service"
}

# npm_user_install PKG... — global npm CLIs as the user, into ~/.local (its bin
# is on PATH via config.fish), never with sudo and independent of ~/.npmrc.
npm_user_install() {
    run npm install -g --prefix "$HOME/.local" "$@"
}
npm_user_has() { [[ -e $HOME/.local/lib/node_modules/$1/package.json ]]; }

step_dev() {
    local manifest="$REPO/pkglist-dev.txt" missing p
    step "Developer toolchain (--with-dev)"
    mapfile -t missing < <(missing_pkgs "$manifest")
    if (( ${#missing[@]} == 0 )); then ok "official: all installed"; else
        info "missing: ${missing[*]}"
        run sudo pacman -S --needed "${missing[@]}"
    fi
    if (( WITH_AUR )); then
        mapfile -t missing < <(missing_pkgs "$REPO/pkglist-dev-aur.txt")
        if (( ${#missing[@]} == 0 )); then ok "AUR: all installed"; else
            info "AUR missing: ${missing[*]}"
            if ! command -v yay >/dev/null 2>&1; then bootstrap_yay || return 1; fi
            run yay -S --needed "${missing[@]}"
        fi
    else
        info "AUR part ($(read_manifest "$REPO/pkglist-dev-aur.txt" | tr '\n' ' ')) needs --with-aur too"
    fi
    missing=()
    while read -r p; do npm_user_has "$p" || missing+=("$p"); done < <(read_manifest "$REPO/npm-dev.txt")
    if (( ${#missing[@]} == 0 )); then ok "npm CLIs: all installed"; else npm_user_install "${missing[@]}"; fi
    info "services are NOT enabled by the installer; see the header of pkglist-dev.txt (docker, postgresql, adb group)"
}

# Pi coding agent (#5): the CLI, then its packages from pi/packages.txt. Pinned:
# bump PI_VERSION / the pins deliberately and re-test.
PI_VERSION=1.8.0
step_pi() {
    step "Pi coding agent (--with-pi)"
    local pi="$HOME/.local/bin/pi" have="" src id
    [[ -x $pi ]] && have="$("$pi" --version 2>/dev/null || true)"
    if [[ $have == "$PI_VERSION" ]]; then ok "pi $PI_VERSION installed"; else
        info "pi ${have:-not installed} → $PI_VERSION (~/.local/bin/pi)"
        # --ignore-scripts: pi needs no lifecycle scripts (its own install docs)
        npm_user_install --ignore-scripts "@earendil-works/pi-coding-agent@$PI_VERSION" || return 1
    fi
    if (( DRY_RUN )) && [[ ! -x $pi ]]; then info "[dry-run] then: pi install each source in pi/packages.txt"; return 0; fi
    local listed; listed="$("$pi" list 2>/dev/null || true)"
    while read -r src; do
        [[ $src == kessel ]] && src="$REPO/pi/kessel"
        # identity as `pi list` prints it: npm name / git repo without the @ref / absolute path
        id="${src#npm:}"; id="${id#git:}"; [[ $src == /* ]] || id="${id%@*}"
        if grep -qF -- "$id" <<<"$listed"; then ok "package $id"; else run "$pi" install "$src"; fi
    done < <(read_manifest "$REPO/pi/packages.txt")
    # Theme: "kessel", generated by theme.sh from the desktop theme (hot-reloaded).
    local st="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/settings.json"
    if [[ ! -s ${st%/*}/themes/kessel.json ]]; then run "$REPO/scripts/desktop/theme.sh" apply; fi
    if [[ "$(jq -r '.theme // empty' "$st" 2>/dev/null)" == kessel ]]; then ok "theme kessel (follows the desktop)"
    elif (( DRY_RUN )); then info "[dry-run] set \"theme\": \"kessel\" in $st"
    else
        local tmp was; tmp="$(mktemp)"; was="$(jq -r '.theme // empty' "$st" 2>/dev/null || true)"
        if [[ -s $st ]]; then jq '.theme = "kessel"' "$st" > "$tmp"; else echo '{"theme": "kessel"}' > "$tmp"; fi
        mv "$tmp" "$st"; ok "theme kessel selected (was: ${was:-default})"
    fi
    command -v ollama >/dev/null 2>&1 && info "local models: ~/Scripts/intelligence.sh status (Ollama needs its 32K context for pi)"
    info "then in pi: /model → ollama/<model>; MCP servers: pi mcp add …"
}
