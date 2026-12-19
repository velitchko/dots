#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# calendar-events.sh — events from Thunderbird's offline calendar cache, for the island's calendar.
#   calendar-events.sh                          the next 7 days as a readable list
#   calendar-events.sh --days 30 --from 2026-12-01   another range (from = YYYY-MM-DD, default today)
#   calendar-events.sh --calendars "[VF],proton"     only these calendars (names as in Thunderbird, comma-separated)
#   calendar-events.sh --json                   JSON for services/Agenda.qml
#
# Read-only. Thunderbird holds its database locked while it runs, so this reads
# a private copy in $XDG_RUNTIME_DIR (re-copied only when the original changes).
# Only calendars with "Offline support" ticked (calendar → Properties) are in
# that cache; requested calendars that aren't come back under "missing".
# The storage format is Thunderbird's internal one (calStorageCalendar): flags
# 8 = all-day, 16 = recurring; times are µs since the epoch, in the event's zone.
# Needs python-dateutil for recurrence rules.
exec python3 -I - "$@" <<'PY'
import argparse, configparser, datetime as dt, json, os, re, shutil, sqlite3, sys
from pathlib import Path
from zoneinfo import ZoneInfo

ALLDAY, RECURRING = 8, 16
MAX_STEPS = 20000  # per recurring event: ~55 years daily, ~380 years weekly
UTC = dt.timezone.utc
LOCAL = dt.datetime.now().astimezone().tzinfo

ap = argparse.ArgumentParser(prog="calendar-events.sh")
ap.add_argument("--from", dest="start", default=None)
ap.add_argument("--days", type=int, default=7)
ap.add_argument("--calendars", default="")
ap.add_argument("--json", action="store_true")
args = ap.parse_args(sys.argv[1:])


def fail(msg):
    if args.json:
        print(json.dumps({"ok": False, "error": msg, "events": [], "calendars": [], "missing": []}))
        sys.exit(0)
    sys.exit(f"calendar-events: {msg}")


def profile_dir():
    if os.environ.get("KESSEL_TB_PROFILE"):
        return Path(os.environ["KESSEL_TB_PROFILE"])
    config = os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"
    base = Path(config) / "thunderbird"
    if not (base / "profiles.ini").is_file():
        base = Path.home() / ".thunderbird"
    ini = configparser.ConfigParser()
    if not ini.read(base / "profiles.ini"):
        return None
    chosen = None
    for s in ini.sections():  # [Install…] Default= is what Thunderbird actually opens
        if s.startswith("Install") and ini[s].get("Default"):
            chosen = (ini[s]["Default"], "1")
    if not chosen:
        for s in ini.sections():
            if s.startswith("Profile") and ini[s].get("Default") == "1":
                chosen = (ini[s]["Path"], ini[s].get("IsRelative", "1"))
    if not chosen:
        return None
    path, rel = chosen
    return base / path if rel == "1" else Path(path)


def registry(prof):
    cals = {}
    pat = re.compile(r'user_pref\("calendar\.registry\.([^.]+)\.([\w.]+)",\s*(.*)\);')
    try:
        text = (prof / "prefs.js").read_text(errors="replace")
    except OSError:
        return cals
    for m in pat.finditer(text):
        val = m.group(3).strip()
        val = json.loads(val) if val.startswith('"') else val
        cals.setdefault(m.group(1), {})[m.group(2)] = val
    return cals


def private_copy(src_dir):
    """Copy cache.sqlite (+ its WAL, which holds recent writes) unless unchanged."""
    # Never a shared /tmp path: XDG_RUNTIME_DIR (private tmpfs), else ~/.cache.
    base = os.environ.get("XDG_RUNTIME_DIR") or str(Path.home() / ".cache")
    dst = Path(base) / "kessel" / "calendar"
    dst.mkdir(parents=True, exist_ok=True, mode=0o700)
    st = os.lstat(dst)
    import stat as _stat
    if not _stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid():
        fail(f"{dst} is not a directory owned by you")
    os.chmod(dst, 0o700)
    names = ["cache.sqlite", "cache.sqlite-wal"]
    stamp = "|".join(f"{n}:{(src_dir / n).stat().st_mtime_ns}:{(src_dir / n).stat().st_size}"
                     for n in names if (src_dir / n).exists())
    stamp_file = dst / "stamp"
    if not (stamp_file.exists() and stamp_file.read_text() == stamp and (dst / names[0]).exists()):
        for n in names:
            (dst / n).unlink(missing_ok=True)
            if (src_dir / n).exists():
                shutil.copyfile(src_dir / n, dst / n)
        (dst / "cache.sqlite-shm").unlink(missing_ok=True)
        tmp = dst / "stamp.tmp"
        tmp.unlink(missing_ok=True)
        tmp.write_text(stamp)
        os.replace(tmp, stamp_file)
    return dst / names[0], stamp_file


def zone(name):
    if name in (None, "", "floating"):
        return None
    if name == "UTC":
        return UTC
    try:
        return ZoneInfo(name)
    except Exception:
        return UTC


def wall(us, tzname):
    """Stored µs → (naive wall-clock datetime in the event's zone, zone or None if floating)."""
    z = zone(tzname)
    t = dt.datetime.fromtimestamp(us / 1e6, UTC)
    return (t.astimezone(z).replace(tzinfo=None) if z else t.replace(tzinfo=None)), z


def instant(naive, z):
    """Naive wall clock in zone z (None = floating → this machine's zone) → aware datetime."""
    return naive.replace(tzinfo=z or LOCAL)


def parse_ical_dates(line):
    """EXDATE/RDATE line → list of (naive datetime, zone or None, is_date)."""
    head, _, vals = line.partition(":")
    params = dict(p.split("=", 1) for p in head.split(";")[1:] if "=" in p)
    out = []
    for v in vals.strip().split(","):
        v = v.strip()
        if not v:
            continue
        if len(v) == 8:
            out.append((dt.datetime.strptime(v, "%Y%m%d"), None, True))
        elif v.endswith("Z"):
            out.append((dt.datetime.strptime(v[:-1], "%Y%m%dT%H%M%S"), UTC, False))
        else:
            out.append((dt.datetime.strptime(v, "%Y%m%dT%H%M%S"), zone(params.get("TZID")), False))
    return out


def main():
    try:
        from dateutil.rrule import rrulestr
    except ImportError:
        fail("python-dateutil is not installed")
    prof = profile_dir()
    if not prof or not (prof / "calendar-data" / "cache.sqlite").exists():
        fail("no Thunderbird calendar cache found")
    reg = registry(prof)
    want = [n.strip() for n in args.calendars.split(",") if n.strip()]
    by_name = {v.get("name", "").lower(): k for k, v in reg.items() if v.get("disabled") not in ("true", True)}
    if want:
        ids = {by_name[n.lower()]: n for n in want if n.lower() in by_name}
        not_found = [n for n in want if n.lower() not in by_name]
    else:
        ids = {k: reg[k].get("name", k) for k in by_name.values()}
        not_found = []

    day0 = dt.date.fromisoformat(args.start) if args.start else dt.date.today()
    w_start = dt.datetime.combine(day0, dt.time(), LOCAL)
    w_end = w_start + dt.timedelta(days=args.days)

    db_path, stamp_file = private_copy(prof / "calendar-data")
    rows = None
    for attempt in range(2):  # a copy taken mid-checkpoint can be torn: re-copy once
        try:
            con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
            con.row_factory = sqlite3.Row
            ph = ",".join("?" * len(ids)) or "''"
            rows = con.execute(f"""select cal_id, id, title, flags, ical_status, event_start, event_end,
                                   event_start_tz, event_end_tz, recurrence_id, recurrence_id_tz
                                   from cal_events where cal_id in ({ph})""", list(ids)).fetchall()
            rec = {}
            for r in con.execute(f"select cal_id, item_id, icalString from cal_recurrence where cal_id in ({ph})", list(ids)):
                rec.setdefault((r["cal_id"], r["item_id"]), []).append(r["icalString"])
            locs = {}
            for r in con.execute(f"""select cal_id, item_id, recurrence_id, value from cal_properties
                                     where key = 'LOCATION' and cal_id in ({ph})""", list(ids)):
                locs[(r["cal_id"], r["item_id"], r["recurrence_id"])] = r["value"]
            break
        except sqlite3.DatabaseError as e:
            stamp_file.unlink(missing_ok=True)
            if attempt:
                fail(f"can't read Thunderbird's calendar cache ({e})")
            db_path, stamp_file = private_copy(prof / "calendar-data")

    have = {r["cal_id"] for r in rows}
    missing = not_found + [ids[i] for i in ids if i not in have]
    events = []

    def emit(r, start_naive, start_z, dur, allday, rid_us=None):
        if allday:
            s = dt.datetime.combine(start_naive.date(), dt.time(), LOCAL)
            e = s + dt.timedelta(days=max(1, round(dur.total_seconds() / 86400)))
        else:
            s = instant(start_naive, start_z).astimezone(LOCAL)
            e = s + dur
        if e <= w_start or s >= w_end:
            return
        cid = r["cal_id"]
        info = reg.get(cid, {})
        events.append({
            "id": r["id"], "cal": info.get("name", cid), "color": info.get("color", "#8aadf4"),
            "title": r["title"] or "(no title)", "allDay": allday,
            "start": int(s.timestamp() * 1000), "end": int(e.timestamp() * 1000),
            "location": locs.get((cid, r["id"], rid_us)) or locs.get((cid, r["id"], None)) or "",
        })

    masters = [r for r in rows if r["recurrence_id"] is None]
    overrides = {}
    for r in rows:
        if r["recurrence_id"] is not None:
            overrides.setdefault((r["cal_id"], r["id"]), []).append(r)

    for r in masters:
        if (r["ical_status"] or "").upper() == "CANCELLED":
            continue
        allday = bool(r["flags"] & ALLDAY)
        s_naive, s_z = wall(r["event_start"], r["event_start_tz"])
        e_naive, _ = wall(r["event_end"], r["event_end_tz"] or r["event_start_tz"])
        dur = e_naive - s_naive if allday else dt.timedelta(microseconds=r["event_end"] - r["event_start"])
        if not (r["flags"] & RECURRING):
            emit(r, s_naive, s_z, dur, allday)
            continue
        lines = rec.get((r["cal_id"], r["id"]), [])
        # Expand in the event's own wall clock (RFC 5545 semantics: 9:00 stays 9:00 across DST).
        occ = set()
        for ln in lines:
            if ln.startswith("RRULE"):
                try:
                    rule = rrulestr(ln.split(":", 1)[1], dtstart=s_naive, ignoretz=True)
                except Exception:
                    continue
                if re.search(r"FREQ=(SECONDLY|MINUTELY)", ln):
                    continue  # no real calendar needs these; they'd expand to millions
                lo = (w_start - dur - dt.timedelta(days=1)).astimezone(s_z or LOCAL).replace(tzinfo=None)
                hi = w_end.astimezone(s_z or LOCAL).replace(tzinfo=None)
                # Walk from dtstart with a hard cap, so one odd rule can't stall the island.
                for n, o in enumerate(rule):
                    if o > hi or n >= MAX_STEPS:
                        break
                    if o >= lo:
                        occ.add(o)
            elif ln.startswith("RDATE"):
                occ.update(n for n, _, _ in parse_ical_dates(ln))
        for ln in lines:
            if ln.startswith("EXDATE"):
                for n, z, is_date in parse_ical_dates(ln):
                    if is_date or allday:
                        occ = {o for o in occ if o.date() != n.date()}
                    else:
                        ex = instant(n, z)
                        occ = {o for o in occ if instant(o, s_z) != ex}
        # Moved / edited / cancelled single occurrences (rows with a recurrence_id).
        ovr = overrides.get((r["cal_id"], r["id"]), [])
        for o in ovr:
            rid_naive, rid_z = wall(o["recurrence_id"], o["recurrence_id_tz"])
            if allday:
                occ = {x for x in occ if x.date() != rid_naive.date()}
            else:
                rid = instant(rid_naive, rid_z)
                occ = {x for x in occ if instant(x, s_z) != rid}
        for o_naive in occ:
            emit(r, o_naive, s_z, dur, allday)
        for o in ovr:
            if (o["ical_status"] or "").upper() == "CANCELLED":
                continue
            o_allday = bool(o["flags"] & ALLDAY)
            on, oz = wall(o["event_start"], o["event_start_tz"])
            oe, _ = wall(o["event_end"], o["event_end_tz"] or o["event_start_tz"])
            odur = oe - on if o_allday else dt.timedelta(microseconds=o["event_end"] - o["event_start"])
            emit(o, on, oz, odur, o_allday, o["recurrence_id"])

    events.sort(key=lambda e: (e["start"], not e["allDay"], e["title"]))
    cal_list = [{"name": reg.get(i, {}).get("name", n), "color": reg.get(i, {}).get("color", "")} for i, n in ids.items()]

    if args.json:
        print(json.dumps({"ok": True, "error": "", "events": events, "calendars": cal_list, "missing": missing}))
        return
    day = None
    for e in events:
        s = dt.datetime.fromtimestamp(e["start"] / 1000, LOCAL)
        if s.date() != day:
            day = s.date()
            print(f"\n{s:%a %d %b}")
        when = "all day" if e["allDay"] else f"{s:%H:%M}–{dt.datetime.fromtimestamp(e['end'] / 1000, LOCAL):%H:%M}"
        loc = f"  @ {e['location']}" if e["location"] else ""
        print(f"  {when:<12} {e['title']}  [{e['cal']}]{loc}")
    if not events:
        print("no events")
    for m in missing:
        print(f"\nnote: '{m}' is not in the offline cache (Thunderbird → calendar Properties → Offline support)", file=sys.stderr)


main()
PY
