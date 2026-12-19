#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# rgb.sh — case, keyboard and desk lighting via OpenRGB, in the theme's colours.
#
#   rgb.sh start [aurora|pulse]   animated effect (default aurora); runs at login
#   rgb.sh stop                   stop the effect and the OpenRGB server
#   rgb.sh static [RRGGBB]        one solid colour (default: theme accent)
#   rgb.sh rainbow                the devices' own rainbow modes (no daemon)
#   rgb.sh off                    all lights off
#   rgb.sh status                 what's running
#
# Devices are matched by name, never by /dev/hidraw or /dev/i2c path: those
# change between boots, which is what broke the saved OpenRGB profiles.
# The SDK server listens on 127.0.0.1 only. Logs: $XDG_RUNTIME_DIR/kessel-rgb/.
set -euo pipefail

# Login runs this on every machine; OpenRGB is opt-in via --with-desktop.
if ! command -v openrgb >/dev/null; then
    [[ ${1:-} == start ]] || echo "rgb.sh: install OpenRGB with ./install.sh --with-desktop" >&2
    exit 0
fi

here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
run="${XDG_RUNTIME_DIR:-/tmp}/kessel-rgb"
mkdir -p "$run"
port=6742

alive() { [[ -f "$run/$1.pid" ]] && kill -0 "$(cat "$run/$1.pid")" 2>/dev/null; }

listening() { (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; }

kill_pid() {
    alive "$1" || { rm -f "$run/$1.pid"; return 0; }
    local pid; pid="$(cat "$run/$1.pid")"
    # each is started with setsid, so its pid is also its process group
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 30); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    kill -9 -- "-$pid" 2>/dev/null || true
    rm -f "$run/$1.pid"
}

server_up() {
    listening && return 0
    if ! alive server; then
        setsid openrgb --server --server-host 127.0.0.1 --server-port "$port" \
            >"$run/server.log" 2>&1 < /dev/null &
        echo $! > "$run/server.pid"
    fi
    # detection takes ~10 s on this machine (I2C buses are slow)
    for _ in $(seq 1 60); do listening && { sleep 1; return 0; }; sleep 0.5; done
    echo "rgb.sh: OpenRGB server did not start; see $run/server.log" >&2
    return 1
}

# One-shot changes go through the server when it's up (instant), or detect on their own.
oneshot() { kill_pid fx; timeout 60 openrgb "$@" >/dev/null; }

case "${1:-status}" in
    start)
        effect="${2:-aurora}"
        kill_pid fx
        server_up
        # no RGB devices (the laptop): don't leave a server running for nothing
        setsid bash -c 'python3 -I "$1" "$2"; [[ $? == 3 ]] && exec "$3" stop' _ \
            "$here/rgb-fx.py" "$effect" "$here/rgb.sh" >"$run/fx.log" 2>&1 < /dev/null &
        echo $! > "$run/fx.pid"
        echo "rgb: $effect"
        ;;
    stop)
        kill_pid fx
        kill_pid server
        echo "rgb: stopped"
        ;;
    static)
        hex="${2:-$(python3 -I "$here/rgb-fx.py" --accent)}"
        oneshot -m static -c "${hex#\#}"
        echo "rgb: static #${hex#\#}"
        ;;
    off)
        oneshot -m static -c 000000
        echo "rgb: off"
        ;;
    rainbow)
        oneshot -d "ENE DRAM" -m rainbow \
                -d "GeForce" -m "spectrum cycle" \
                -d "X570" -m rainbow \
                -d "Kraken" -m "rainbow flow" \
                -d "Smart Device" -m "rainbow flow" \
                -d "Huntsman" -m wave \
                -d "Base Station" -m wave \
                -d "Naga" -m "spectrum cycle" \
                -d "Goliathus" -m "spectrum cycle"
        echo "rgb: rainbow"
        ;;
    status)
        alive server && echo "server: running (pid $(cat "$run/server.pid"))" || echo "server: stopped"
        alive fx && echo "effect: $(tail -n 1 "$run/fx.log" 2>/dev/null)" || echo "effect: none"
        ;;
    *)
        sed -n '3,10p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
