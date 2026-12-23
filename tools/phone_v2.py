#!/usr/bin/env python3
"""Round 2 on a real phone. Nothing from outside runs while a minute is being timed: the log is read afterwards.

  tools/phone_v2.py <serial> time  --runs 5 --minutes 30   shuffled 60 s runs; stops after 30 minutes, call it again to go on
  tools/phone_v2.py <serial> long  --minutes 35            one 10 minute run of each engine (shadows build)
  tools/phone_v2.py <serial> mem                           memory of every process of the app at scene second 45
  tools/phone_v2.py <serial> start --runs 2                a first start after installing and three more without installing again
  tools/phone_v2.py <serial> shots                         pictures at scene seconds 6, 28, 50

Results: results/v2/<mode>.jsonl, one line per run; what is already there is not run again. The order is fixed by --seed.
Only the study's own packages are installed, stopped and removed."""
import argparse, html, json, pathlib, random, re, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADB = str(pathlib.Path.home() / "Library/Android/sdk/platform-tools/adb")
OURS = {"com.dredev.enginestudy.defold", "com.lanternroot.enginestudy.bevy", "study.lanternplanet.threejs", "dev.lanternroot.lantern_flutter"}
PKG = re.compile(r"enginestudy|lanternplanet", re.I)
ap = argparse.ArgumentParser()
ap.add_argument("serial")
ap.add_argument("mode", choices=["time", "long", "mem", "shots", "start"])
ap.add_argument("--runs", type=int, default=5)
ap.add_argument("--minutes", type=float, default=30)
ap.add_argument("--seed", type=int, default=20261221)
ap.add_argument("--only", default="")
ap.add_argument("--retries", type=int, default=2, help="how often a run without a result is tried again")
ap.add_argument("--cool", type=float, default=33.0, help="wait (at most 90 s) until the battery is at or below this, degrees C")
ap.add_argument("--round", default="v2", help="the folder in results/")
ap.add_argument("--hz", type=float, default=0, help="the screen must run at this rate before and after a run, or the run does not count")
A = ap.parse_args()
OUT = ROOT / "results" / A.round


def adb(*args, raw=False, timeout=180):
    for _ in range(6):  # other work on this Mac restarts the adb daemon now and then
        try:
            p = subprocess.run([ADB, "-s", A.serial, *args], capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            continue
        err = p.stderr.decode("utf-8", "replace")
        if p.returncode == 0 or not re.search(r"offline|not found|daemon|closed|no devices", err):
            return p.stdout if raw else p.stdout.decode("utf-8", "replace") + err
        time.sleep(5)
    raise SystemExit("phone lost")


def sh(cmd, **k):
    return adb("shell", cmd, **k)


def aapt():
    return sorted((pathlib.Path.home() / "Library/Android/sdk/build-tools").glob("*/aapt2"))[-1]


def info(apk):
    t = subprocess.run([str(aapt()), "dump", "badging", str(apk)], capture_output=True, text=True).stdout
    return re.search(r"package: name='([^']+)'", t)[1], (re.search(r"launchable-activity: name='([^']+)'", t) or [0, ""])[1], "application-debuggable" in t


def builds():
    found = []
    for apk in sorted(ROOT.glob("*/out/v2/*shadows.apk")):
        if A.only and not re.search(A.only, apk.stem):
            continue
        pkg, act, dbg = info(apk)
        assert pkg in OURS or PKG.search(pkg), pkg
        if not act:
            act = "com.godot.game.GodotAppLauncher" if "godot" in pkg else "android.app.NativeActivity"  # an alias, aapt2 does not list it
        found.append({"name": apk.stem, "apk": apk, "pkg": pkg, "act": act, "debuggable": dbg})
    return found


def battery():
    t = sh("dumpsys battery")
    return int(re.search(r"temperature: (\d+)", t)[1]) / 10.0


def thermal():
    m = re.search(r"Thermal Status: (\d+)", sh("dumpsys thermalservice"))
    return int(m[1]) if m else None


installed = {}
LABELS = {"com.lanternroot.enginestudy.bevy": "Lantern Bevy", "com.dredev.enginestudy.defold": "LanternDefold",
          "dev.lanternroot.lantern_flutter": "Lantern Flutter", "com.dredev.enginestudy.godot": "Lantern Planet mini Godot",
          "study.lanternplanet.threejs": "Lantern Planet three.js"}
ASKS, NO = "Надіслати додаток на перевірку безпеки?", "Не надсилати"


def protect_button(xml):
    """Where to tap "Do not send" in Play Protect's question about one of the study's own apps; None for anything else."""
    nodes = re.findall(r"<node [^>]*>", xml)
    texts = [(html.unescape((re.search(r' text="([^"]*)"', n) or [0, ""])[1]), n) for n in nodes if 'package="com.android.vending"' in n]
    words = [t for t, _ in texts]
    if ASKS not in words or not set(words) & set(LABELS.values()) or words.count(NO) != 1:
        return None
    x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', dict(texts)[NO]).groups())
    return (x1 + x2) // 2, (y1 + y2) // 2


def answer_protect(b):
    """The phone's owner allowed exactly this on 22.12.2026: "Do not send", for the study's own apps. Any other question stops
    the work and waits for the owner."""
    if "PlayProtectDialogs" not in sh("dumpsys window | grep mCurrentFocus"):
        return
    time.sleep(1.5)
    f = "/data/local/tmp/enginestudy_ui.xml"
    at = protect_button(sh(f"uiautomator dump {f} > /dev/null 2>&1; cat {f}; rm -f {f}"))
    if at:
        print(f"Play Protect asked while {b['name']} was being installed: do not send", flush=True)
        sh(f"input tap {at[0]} {at[1]}")
        time.sleep(2)
        return
    if "PlayProtectDialogs" in sh("dumpsys window | grep mCurrentFocus"):
        b["unknown"] = b.get("unknown", 0) + 1
        if b["unknown"] >= 3:
            raise SystemExit("ASK THE OWNER: Play Protect shows a question that is not the known one")


def install(b):
    if installed.get(b["pkg"]) == b["name"]:
        return
    sh("pm uninstall " + b["pkg"])
    # This phone sometimes takes six minutes to install. Asking a second time meanwhile is worse than waiting: the first
    # installation then lands in the middle of the run and closes the app.
    # The phone installs by itself and writes the answer down: a lost connection (other work on this Mac restarts adb) must
    # not start a second installation, which would close the app in the middle of its run.
    apk, note = "/data/local/tmp/enginestudy.apk", "/data/local/tmp/enginestudy.txt"
    sh(f"rm -f {note} {note}.lock")
    adb("push", str(b["apk"]), apk)
    # The brackets and </dev/null: otherwise adb itself waits for the end, and nobody sees Play Protect's question meanwhile.
    sh(f"(nohup sh -c 'touch {note}.lock; pm install {apk} > {note}.part 2>&1; mv {note}.part {note}; rm -f {note}.lock {apk}' ) > /dev/null 2>&1 < /dev/null &")
    out, end = "", time.time() + 420
    while not out.strip() and time.time() < end:
        time.sleep(3)
        out = sh(f"cat {note} 2>/dev/null")
        if not out.strip():
            answer_protect(b)
    if "Success" not in out:
        raise RuntimeError("install: " + out.strip()[-300:])
    sh(f"rm -f {note}")
    installed[b["pkg"]] = b["name"]


def close(b):
    """Home first, then stop. When an app is force-stopped while it is in front, this phone's own app manager ("DuraSpeed: Set to
    suppress restart" in the log) keeps its helper processes from starting again. three.js then has no WebView renderer: a blank page."""
    if on_top(b):
        sh("input keyevent HOME")
        time.sleep(6)
    sh("am force-stop " + b["pkg"])


def launch(b):
    t0, total = start(b)
    if "threejs" in b["name"]:
        time.sleep(4)
        if "webview:sandboxed" not in sh("ps -A -o NAME"):  # still suppressed from an earlier stop: a background kill clears it
            sh("input keyevent HOME")
            time.sleep(4)
            sh("am kill " + b["pkg"])
            time.sleep(3)
            b["relaunched"] = True
            t0, total = start(b)
    return t0, total


def start(b):
    """Returns the phone's own clock just before the start and Android's own report of the start."""
    sh("am force-stop " + b["pkg"])
    adb("logcat", "-c")
    if "Awake" not in sh("dumpsys power | grep mWakefulness="):
        sh("input keyevent WAKEUP")
        time.sleep(1)
    out = sh(f"date +%s.%N; am start -W -n {b['pkg']}/{b['act']}")
    t0 = float(out.split()[0])
    total = re.search(r"TotalTime: (\d+)", out)
    return t0, int(total[1]) if total else None


def study(b):
    """Every STUDY_ line of this start: [(phone clock, text)]."""
    lines = []
    for l in adb("logcat", "-d", "-v", "epoch").splitlines():
        m = re.match(r"\s*(\d+\.\d+)\s.*?(STUDY_[A-Z_]+.*)$", l)
        if m:
            lines.append((float(m[1]), m[2]))
    if not any(t.startswith("STUDY_RESULT") for _, t in lines) and "defold" in b["name"]:
        f = sh(f"cat /sdcard/Android/data/{b['pkg']}/files/study.log 2>/dev/null")
        have = [(None, l.strip()) for l in f.splitlines() if l.startswith("STUDY_")]
        lines = have or lines
    return lines


def ready(lines, t0):
    for t, l in lines:
        if l.startswith("STUDY_INFO world_ready_epoch="):
            return round(float(re.match(r"[\d.]+", l.split("=")[1])[0]) - t0, 2)
    for t, l in lines:
        if l.startswith("STUDY_WORLD_READY") and t:
            return round(t - t0, 2)


def results(lines):
    parts = {}
    for _, l in lines:
        m = re.match(r"STUDY_RESULT (\d+) (\d+)/(\d+) (.*)$", l)
        if m:
            parts.setdefault((int(m[1]), int(m[3])), {})[int(m[2])] = m[4]
    out = {}
    for (minute, n), p in parts.items():
        if len(p) == n:
            try:
                out[minute] = json.loads("".join(p[i] for i in sorted(p)))
            except ValueError as e:
                out[minute] = {"broken": str(e), "text": "".join(p[i] for i in sorted(p))[:2000]}
    return out


def own_lines(text, pkg):
    """Only what concerns our app: the phone's log also names the other apps its owner has installed."""
    keep = []
    for l in text.splitlines():
        if re.search(r"AppsFilter|A11y|Finsky|Launcher|launcher|SQLite|InputMethod|ImeTracker|wellbeing", l):
            continue
        others = set(re.findall(r"\b(?:com|org|ua|net|io|me|dev|study)\.[a-z0-9_]+(?:\.[a-z0-9_]+)+", l))
        if all(o.startswith((pkg, "com.android.", "com.google.android.webview", "org.chromium.", "com.mediatek.", "com.godot.")) for o in others):
            keep.append(l)
    return "\n".join(keep)


def last_words(b):
    """When an app closes without a crash report: what the log says about it."""
    t = adb("logcat", "-d").splitlines()
    pids = {m[1] for l in t if (m := re.search(r"Start proc (\d+):" + re.escape(b["pkg"]) + "/", l))}
    mine = [l for l in t if b["pkg"] in l or any(re.match(r"\S+ \S+\s+" + p + r"\s", l) for p in pids)]
    return own_lines("\n".join(l[:240] for l in mine), b["pkg"])[-6000:]


def crash():
    t = adb("logcat", "-d", "-s", "AndroidRuntime:E", "DEBUG:F", "libc:F", "RustStdoutStderr:E", "RustPanic:E")
    return "\n".join(l for l in t.splitlines() if l.strip())[-3000:]


def backend():
    """The engine's own words in the log about the graphics API it took."""
    t = adb("logcat", "-d")
    return sorted({m[0][:120] for m in re.finditer(r"Using the Impeller rendering backend \(\w+\)|(OpenGL API|Vulkan) [\d.]+[^\n]{0,90}|AdapterInfo[^\n]{0,110}|INFO:GRAPHICS[^\n]{0,90}|Installed graphics device[^\n]{0,60}", t)})[:4]


def refresh():
    """The rate the screen runs at now: this phone moves between 60 and 90 Hz by itself."""
    m = re.search(r"mActiveSfDisplayMode=[^\n]*?(?:refreshRate|peakRefreshRate)=([\d.]+)", sh("dumpsys display")) or \
        re.search(r"refresh-rate\s*:\s*([\d.]+)", sh("dumpsys SurfaceFlinger"))
    return round(float(m[1]), 1) if m else None


def alive(b):
    return bool(sh("pidof " + b["pkg"]).strip())


def wait_minutes(b, t0, n):
    """Leaves the phone alone for the time the run needs, then looks every 5 s."""
    time.sleep(62 * n + 2)
    end = time.time() + 45
    while True:
        lines = study(b)
        if len(results(lines)) >= n or not on_top(b) or time.time() > end:
            return lines
        time.sleep(5)


def on_top(b):
    """Only our own app may be photographed, never the owner's home screen."""
    return b["pkg"] in sh("dumpsys activity activities | grep -m1 topResumedActivity")


def cool():
    end = time.time() + 90
    while battery() > A.cool and time.time() < end:
        time.sleep(10)


def memory(b):
    """PSS of the app's own processes and of the sandboxed WebView renderer it has started."""
    got = {}
    ps = sh("ps -A -o PID,PPID,NAME,ARGS")
    for l in ps.splitlines():
        if b["pkg"] in l or "webview" in l and "sandboxed_process" in l:
            pid = l.split()[0]
            if l.split()[2] == "sh":  # our own shell command, its text holds the name of the app
                continue
            t = sh("dumpsys meminfo " + pid)
            m = re.search(r"TOTAL PSS:\s+(\d+)", t) or re.search(r"TOTAL\s+(\d+)", t)
            if m:
                got[l.split()[2]] = round(int(m[1]) / 1024.0, 1)
    return got


def first_and_later(b, row):
    """The start right after an installation and three more. Every start gets 12 s with the finished planet, then the app is closed."""
    row["world_ready_all_s"], row["am_start_all_ms"], row["relaunched_starts"] = [], [], []
    try:
        installed.pop(b["pkg"], None)
        install(b)
        for k in range(4):
            cool()
            t0, ms = launch(b)
            at, end = None, time.time() + 60
            while at is None and time.time() < end and on_top(b):
                time.sleep(2)
                at = ready(study(b), t0)
            row["world_ready_all_s"].append(at)
            row["am_start_all_ms"].append(ms)
            if b.pop("relaunched", False):
                row["relaunched_starts"].append(k + 1)
            time.sleep(12)
            close(b)
            time.sleep(3)
        if None not in row["world_ready_all_s"]:
            row["world_ready_s"] = row["world_ready_all_s"][0]
    except (RuntimeError, ValueError, TypeError) as e:
        row["errors"] = ["script: " + repr(e)]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    book = OUT / (A.mode + ".jsonl")
    done = [json.loads(l) for l in book.read_text().splitlines()] if book.exists() else []
    # A run without a result stays in the file as a failed start and is tried again, at most --retries times.
    # Godot's Vulkan build moves the screen itself, through Android's frame pacing (SPEC_V3.md, "Added on the way").
    steady = lambda d: not A.hz or d.get("refresh_start") == A.hz and (d.get("refresh_end") == A.hz or d["build"].startswith("godot-vulkan-"))
    good = lambda d: steady(d) and any("all" in r for r in d.get("results") or []) if A.mode in ("time", "long") else d.get("world_ready_s") is not None
    fails = [(d["build"], d["run"]) for d in done if not good(d)]
    seen = {(d["build"], d["run"]) for d in done if good(d) or fails.count((d["build"], d["run"])) > A.retries}
    bs = builds()
    if A.mode in ("long", "mem", "start"):
        bs = [b for b in bs if not b["name"].endswith("noshadows")]
    runs = A.runs if A.mode in ("time", "start") else (3 if A.mode == "mem" else 1)
    rnd = random.Random(A.seed)
    plan = []
    for r in range(1, runs + 1):  # every round holds each build once, in its own order
        turn = sorted(bs, key=lambda b: b["name"])
        rnd.shuffle(turn)
        plan += [(b, r) for b in turn]
    left = [(b, r) for b, r in plan if (b["name"], r) not in seen]
    print(f"{A.mode}: {len(left)} of {len(plan)} runs left", flush=True)
    stop = time.time() + A.minutes * 60
    need = {"time": 170, "long": 720, "mem": 120, "shots": 120, "start": 260}[A.mode]
    try:
        for b, r in left:
            if time.time() + need > stop:
                print("out of time, call again", flush=True)
                break
            row = {"build": b["name"], "run": r, "debuggable": b["debuggable"], "apk_bytes": b["apk"].stat().st_size,
                   "when": time.strftime("%Y-%m-%d %H:%M:%S")}
            if A.mode == "start":
                first_and_later(b, row)
                with book.open("a") as f:
                    f.write(json.dumps(row) + "\n")
                print(row["when"][11:], b["name"], r, row.get("world_ready_all_s"), row.get("am_start_all_ms"), row.get("errors", ""), flush=True)
                continue
            try:
                install(b)
                if A.mode != "shots":
                    cool()
                row["temp_before"], row["thermal_before"] = battery(), thermal()
                t0, row["am_start_ms"] = launch(b)
                time.sleep(2)
                row["refresh_start"] = refresh()
                if A.mode in ("time", "long"):
                    n = 1 if A.mode == "time" else 10
                    lines = wait_minutes(b, t0, n)
                    res = results(lines)
                    row["results"] = [res[k] for k in sorted(res)]
                else:
                    lines = []
                    end = time.time() + 45
                    while time.time() < end and ready(lines, t0) is None:
                        time.sleep(1)
                        lines = study(b)
                    at = ready(lines, t0)
                    if at is not None and A.mode == "mem":
                        now = float(sh("date +%s.%N").strip())
                        time.sleep(max(0.0, t0 + at + 45 - now))
                        row["pss_mb"] = memory(b)
                    elif at is not None:
                        d = OUT / "shots"
                        d.mkdir(exist_ok=True)
                        for s in (6, 28, 44, 50):
                            now = float(sh("date +%s.%N").strip())
                            time.sleep(max(0.0, t0 + at + s - now))
                            if not on_top(b):
                                row.setdefault("not_on_screen_at", []).append(s)
                                continue
                            png = adb("exec-out", "screencap", "-p", raw=True)
                            if on_top(b):
                                (d / f"{b['name']}_{s:02d}.png").write_bytes(png)
                    lines = study(b)
                row["refresh_end"] = refresh()
                row["on_screen_at_end"] = on_top(b)
                row["world_ready_s"] = ready(lines, t0)
                row["errors"] = [l for _, l in lines if l.startswith("STUDY_ERROR")]
                row["alive"] = alive(b)
                row["backend_log"] = backend()
                if not row["on_screen_at_end"] or row["errors"] or row["world_ready_s"] is None or A.mode in ("time", "long") and not row["results"]:
                    row["crash"] = crash()
                    row["last_words"] = last_words(b).replace(str(pathlib.Path.home()), "~")
                row["temp_after"], row["thermal_after"] = battery(), thermal()
                close(b)
                if b.pop("relaunched", False):
                    row["relaunched"] = True
            except (RuntimeError, ValueError, TypeError) as e:
                row["errors"] = ["script: " + repr(e)]
            with book.open("a") as f:
                f.write(json.dumps(row) + "\n")
            a = (row.get("results") or [{}])[0].get("all", {})
            print(row["when"][11:], b["name"], r, a, "Hz", row.get("refresh_start"), row.get("refresh_end"), "ready", row.get("world_ready_s"), "temp", row.get("temp_before"), row.get("temp_after"),
                  row.get("pss_mb", ""), (row.get("errors") or [""])[0][:200], flush=True)
    finally:
        for pkg in installed:
            sh("am force-stop " + pkg)
            sh("pm uninstall " + pkg)
        print("own apps removed", flush=True)


main()
