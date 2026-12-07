# SPDX-License-Identifier: GPL-3.0-or-later
"""rgb-fx.py — animated lighting for every OpenRGB device, coloured from the
current kessel theme. Talks to a local OpenRGB SDK server (`openrgb --server`)
with nothing but the standard library. Started and stopped by rgb.sh.

Effects:
  aurora   slow flowing bands of the theme accents across the whole rig,
           with the odd sparkle drifting over keyboard and fan strips
  pulse    the whole rig breathes the theme accent in sync, like a heartbeat
"""
import argparse
import colorsys
import json
import math
import os
import random
import signal
import socket
import struct
import sys
import time

HOST, PORT = "127.0.0.1", 6742
T0 = time.monotonic()                              # one clock across reconnects
THEME = os.path.expanduser("~/.local/state/kessel/theme/colors.json")

# OpenRGB SDK packet ids (protocol 0: no version negotiation, simplest layout)
REQ_COUNT, REQ_DATA, SET_NAME, LIST_UPDATED = 0, 1, 50, 100
RESIZE_ZONE, UPDATE_LEDS, SET_CUSTOM_MODE = 1000, 1050, 1100

# Addressable headers whose length OpenRGB can't detect. OpenRGB 1.1 renamed
# these zones, so the sizes saved with 1.0 no longer apply: restore them here.
# (device name contains, zone name contains) → LED count, as in the old sizes.ors.
# (NZXT Hue 2 channels report their own length and ignore resizes.)
ZONE_SIZES = {
    ("X570", "Addressable RGB Header 1"): 4,
    ("X570", "Addressable RGB Header 2"): 4,
}


# ---------------------------------------------------------------- protocol
class Client:
    def __init__(self, host, port):
        self.sock = socket.create_connection((host, port), timeout=10)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.list_changed = False
        self.send(SET_NAME, b"kessel rgb-fx\0")

    def send(self, pkt, data=b"", dev=0):
        self.sock.sendall(struct.pack("<4sIII", b"ORGB", dev, pkt, len(data)) + data)

    def _exact(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("OpenRGB server closed the connection")
            buf += chunk
        return buf

    def recv(self, want):
        while True:
            magic, _dev, pkt, size = struct.unpack("<4sIII", self._exact(16))
            if magic != b"ORGB":
                raise ConnectionError("bad packet from server")
            data = self._exact(size)
            if pkt == want:
                return data
            if pkt == LIST_UPDATED:
                self.list_changed = True

    def count(self):
        self.send(REQ_COUNT)
        return struct.unpack("<I", self.recv(REQ_COUNT))[0]

    def controller(self, idx):
        self.send(REQ_DATA, dev=idx)
        return parse_controller(self.recv(REQ_DATA))

    def resize(self, idx, zone, size):
        self.send(RESIZE_ZONE, struct.pack("<ii", zone, size), dev=idx)

    def set_direct(self, idx):
        self.send(SET_CUSTOM_MODE, dev=idx)

    def update(self, idx, colors):
        n = len(colors)
        body = struct.pack("<IH", 4 + 2 + 4 * n, n) + b"".join(
            struct.pack("<BBBx", *c) for c in colors)
        self.send(UPDATE_LEDS, body, dev=idx)


class Reader:
    def __init__(self, b):
        self.b, self.o = b, 0

    def take(self, fmt):
        v = struct.unpack_from("<" + fmt, self.b, self.o)
        self.o += struct.calcsize("<" + fmt)
        return v if len(v) > 1 else v[0]

    def string(self):
        n = self.take("H")
        s = self.b[self.o:self.o + n].rstrip(b"\0").decode("utf-8", "replace")
        self.o += n
        return s


def parse_controller(b):
    r = Reader(b)
    r.take("I")                                    # data size
    dev = {"type": r.take("i"), "name": r.string()}
    for _ in range(4):                             # description, version, serial, location
        r.string()
    nmodes = r.take("H")
    r.take("i")                                    # active mode
    for _ in range(nmodes):
        r.string()
        r.take("iIIIIIIII")                        # value flags spd_min spd_max col_min col_max spd dir color_mode
        ncolors = r.take("H")
        r.o += 4 * ncolors
    zones = []
    for _ in range(r.take("H")):
        z = {"name": r.string()}
        z["type"], _mn, _mx, z["count"] = r.take("iIII")
        if r.take("H"):
            h, w = r.take("II")
            z["matrix"] = [[r.take("I") for _ in range(w)] for _ in range(h)]
        zones.append(z)
    dev["zones"] = zones
    dev["leds"] = sum(z["count"] for z in zones)
    return dev


# ---------------------------------------------------------------- colour
def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def led_safe(rgb, sat=0.9):
    """Theme accents are pastel; on LEDs pastel reads as white. Saturate them."""
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    return colorsys.hsv_to_rgb(h, max(s, sat), 1.0)


def shift_hue(rgb, deg):
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    return colorsys.hsv_to_rgb((h + deg / 360) % 1, s, v)


def theme_palette():
    try:
        with open(THEME) as f:
            t = json.load(f)
        acc, acc2, acc3 = (hex_rgb(t[k]) for k in ("accent", "accent2", "accent3"))
    except (OSError, KeyError, ValueError):
        acc, acc2, acc3 = hex_rgb("#fbb0d7"), hex_rgb("#dfbecc"), hex_rgb("#f3ba9c")
    a = led_safe(acc)
    # a cyclic gradient: accent → deep violet twist of it → accent2 → accent3
    return [a, led_safe(shift_hue(acc, -55), 0.95), led_safe(acc2, 0.8),
            led_safe(acc3, 0.95)], a


def gradient(pal, u):
    u = (u % 1.0) * len(pal)
    i = int(u)
    f = u - i
    f = f * f * (3 - 2 * f)                        # smoothstep between stops
    a, b = pal[i], pal[(i + 1) % len(pal)]
    return tuple(a[k] + (b[k] - a[k]) * f for k in range(3))


def to8(rgb, v=1.0):
    # LEDs are linear; a gamma curve on brightness keeps the dim parts rich
    g = max(0.0, min(1.0, v)) ** 2.2
    return tuple(int(max(0.0, min(1.0, c)) * g * 255 + 0.5) for c in rgb)


# ---------------------------------------------------------------- layout
# Every LED gets a position (x along the rig, y = 0 desk / 1 case) so the
# waves travel across devices instead of each device doing its own thing.
CASE = {"DRAM": 0.45, "GPU": 0.6, "Motherboard": 0.5, "Kraken": 0.35, "Smart Device": 0.7}
DESK = {"Keyboard": (0.15, 0.75), "Mouse": (0.82, 0.86), "Mousemat": (0.1, 0.95),
        "Headset Stand": (0.95, 1.0)}
TYPES = {0: "Motherboard", 1: "DRAM", 2: "GPU", 4: "LED Strip", 5: "Keyboard",
         6: "Mouse", 7: "Mousemat", 8: "Headset", 9: "Headset Stand"}


def positions(dev):
    kind = TYPES.get(dev["type"], "")
    pts = []
    if kind in DESK:
        x0, x1 = DESK[kind]
        for z in dev["zones"]:
            if z.get("matrix"):
                m = z["matrix"]
                h, w = len(m), len(m[0])
                xs = [0.5] * z["count"]
                for row in range(h):
                    for col in range(w):
                        led = m[row][col]
                        if led < z["count"]:
                            xs[led] = col / max(1, w - 1)
                pts += [(x0 + (x1 - x0) * x, 0.0) for x in xs]
            else:
                n = z["count"]
                pts += [(x0 + (x1 - x0) * (i / max(1, n - 1)), 0.0) for i in range(n)]
        return pts
    base = next((v for k, v in CASE.items() if k in dev["name"]), CASE.get(kind, 0.5))
    for z in dev["zones"]:
        n = z["count"]
        ring = "Ring" in z["name"]
        for i in range(n):
            if ring:                               # spin around the pump head
                a = 2 * math.pi * i / n
                pts.append((base + 0.08 * math.cos(a), 1.0 + 0.3 * math.sin(a)))
            else:
                pts.append((base - 0.15 + 0.3 * i / max(1, n - 1), 1.0))
    return pts


# ---------------------------------------------------------------- effects
class Aurora:
    def __init__(self, pal, accent, n_leds):
        self.pal, self.accent = pal, accent
        self.spark = {}                            # (dev, led) → brightness

    def frame(self, t, dev, pts, sparkly):
        out = []
        for i, (x, y) in enumerate(pts):
            u = (0.35 * x + 0.05 * t
                 + 0.12 * math.sin(2.1 * x + 0.23 * t + 1.7 * y)
                 + 0.06 * math.sin(5.3 * x - 0.41 * t))
            v = 0.62 + 0.38 * math.sin(3.1 * x - 0.6 * t + 0.9 * y) ** 2
            c = gradient(self.pal, u)
            if sparkly:
                s = self.spark.get((dev, i), 0.0)
                if s > 0.02:
                    c = tuple(c[k] + (1.0 - c[k]) * s * 0.8 for k in range(3))
                    v = max(v, s)
                    self.spark[(dev, i)] = s * 0.9
                elif random.random() < 0.0025:
                    self.spark[(dev, i)] = 1.0
                else:
                    self.spark.pop((dev, i), None)
            out.append(to8(c, v))
        return out


class Pulse:
    def __init__(self, pal, accent, n_leds):
        self.pal, self.accent = pal, accent

    def frame(self, t, dev, pts, sparkly):
        # lub-dub: two quick beats then a rest, ~56 bpm
        p = (t * 0.93) % 1.0
        beat = math.exp(-((p - 0.08) / 0.05) ** 2) + 0.6 * math.exp(-((p - 0.28) / 0.06) ** 2)
        out = []
        for x, y in pts:
            delay = 0.04 * abs(x - 0.5)            # beat radiates out from the case
            q = (t * 0.93 - delay) % 1.0
            b = math.exp(-((q - 0.08) / 0.05) ** 2) + 0.6 * math.exp(-((q - 0.28) / 0.06) ** 2)
            c = gradient(self.pal, 0.15 * b + 0.02 * t)
            out.append(to8(c, 0.25 + 0.75 * min(1.0, b if delay else beat)))
        return out


EFFECTS = {"aurora": Aurora, "pulse": Pulse}


# ---------------------------------------------------------------- main loop
def load_devices(cl):
    devs = []
    for idx in range(cl.count()):
        d = cl.controller(idx)
        fixed = False
        for zi, z in enumerate(d["zones"]):
            want = next((n for (dk, zk), n in ZONE_SIZES.items()
                         if dk in d["name"] and zk in z["name"]), None)
            if want and z["count"] == 0:
                cl.resize(idx, zi, want)
                fixed = True
        if fixed:
            d = cl.controller(idx)
        if d["leds"] == 0:
            continue
        d["idx"], d["pts"] = idx, positions(d)
        # slow buses (I2C: RAM, GPU, motherboard SMBus) get fewer updates
        d["every"] = 2 if TYPES.get(d["type"]) in ("DRAM", "GPU") else 1
        d["sparkly"] = TYPES.get(d["type"]) in ("Keyboard", "LED Strip")
        cl.set_direct(idx)
        devs.append(d)
    return devs


def run(effect, fps, brightness):
    pal, accent = theme_palette()
    theme_mtime = os.path.getmtime(THEME) if os.path.exists(THEME) else 0
    cl = Client(HOST, PORT)
    devs = load_devices(cl)
    if not devs:
        print("rgb-fx: no RGB devices found", flush=True)
        return "none"
    fx = EFFECTS[effect](pal, accent, sum(d["leds"] for d in devs))
    print(f"rgb-fx: {effect} on {len(devs)} devices: "
          + ", ".join(d["name"] for d in devs), flush=True)
    frame = 0
    cl.sock.settimeout(0.0)
    while True:
        start = time.monotonic()
        t = start - T0
        for d in devs:
            if frame % d["every"]:
                continue
            cols = fx.frame(t, d["idx"], d["pts"], d["sparkly"])
            if brightness < 1.0:
                cols = [tuple(int(c * brightness) for c in px) for px in cols]
            cl.update(d["idx"], cols)
        frame += 1
        # drain anything the server pushed (device list changes, etc.)
        try:
            while cl.sock.recv(65536):
                cl.list_changed = True
        except BlockingIOError:
            pass
        if cl.list_changed or frame % (fps * 5) == 0:
            mt = os.path.getmtime(THEME) if os.path.exists(THEME) else 0
            if cl.list_changed or mt != theme_mtime:   # replug or new wallpaper
                return "reload"
        time.sleep(max(0.0, 1 / fps - (time.monotonic() - start)))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("effect", nargs="?", default="aurora", choices=sorted(EFFECTS))
    ap.add_argument("--fps", type=int, default=20)
    ap.add_argument("--brightness", type=float, default=1.0, help="0..1")
    ap.add_argument("--accent", action="store_true",
                    help="print the LED-safe theme accent as RRGGBB and exit")
    a = ap.parse_args()
    if a.accent:
        print("%02X%02X%02X" % to8(theme_palette()[1]))
        return
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    while True:
        try:
            if run(a.effect, a.fps, a.brightness) == "none":
                sys.exit(3)                        # rgb.sh stops the server then
        except (OSError, ConnectionError) as e:
            print(f"rgb-fx: {e}; retrying in 3s", file=sys.stderr, flush=True)
            time.sleep(3)
        except KeyboardInterrupt:
            return


if __name__ == "__main__":
    main()
