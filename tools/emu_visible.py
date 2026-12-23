#!/usr/bin/env python3
"""When is the whole planet really on screen? Launch each app cold on the emulator, grab raw screenshots as fast as
it allows, and find the first one where every sample point on the ground is grass (green over blue). This needs no
log line from the app, so it is the same clock and the same definition for all engines. Resolution: about 0.5-1 s.
usage: tools/emu_visible.py <emulator-serial> <label> [engine ...]   (the APKs must be installed)"""
import json, os, struct, subprocess, sys, time

ADB = os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")
PKG = {"godot": "com.dredev.enginestudy.godot", "threejs": "study.lanternplanet.threejs",
       "bevy": "com.lanternroot.enginestudy.bevy", "flutter": "dev.lanternroot.lantern_flutter",
       "defold": "com.dredev.enginestudy.defold"}
LIMIT = 30


def adb(*a):
    return subprocess.run([ADB, "-s", SER, *a], capture_output=True).stdout


def grass(raw):
    w, h = struct.unpack("<II", raw[:8])
    if w < h:
        return False  # still the launcher in portrait
    off = len(raw) - w * h * 4
    for fx in (0.15, 0.3, 0.5, 0.65):  # the Dig button is on the right
        for fy in (0.75, 0.9):
            i = off + (int(h * fy) * w + int(w * fx)) * 4
            r, g, b = raw[i], raw[i + 1], raw[i + 2]
            if not (g > b + 15 and g > r + 5):
                return False
    return True


SER, label = sys.argv[1], sys.argv[2]
if not SER.startswith("emulator-"):
    sys.exit("emulators only")
out = f"{os.path.dirname(os.path.abspath(__file__))}/../results/emulator/{label}"
os.makedirs(out, exist_ok=True)
path = f"{out}/visible.json"
res = json.load(open(path)) if os.path.exists(path) else {}
for e in sys.argv[3:] or PKG:
    adb("shell", "am", "force-stop", PKG[e]); adb("shell", "input", "keyevent", "KEYCODE_HOME"); time.sleep(2)
    act = adb("shell", "cmd", "package", "resolve-activity", "--brief", PKG[e]).decode().split()[-1]
    t0 = time.time(); adb("shell", "am", "start", "-n", act)
    seen, last = None, 0.0
    while time.time() - t0 < LIMIT:
        t = time.time() - t0  # the moment the grab starts
        raw = adb("exec-out", "screencap")
        if len(raw) > 1000 and grass(raw):
            seen = t; break
        last = t
    res.setdefault(e, []).append({"not_yet_s": round(last, 1), "visible_s": seen and round(seen, 1)})
    print(e, res[e][-1], flush=True)
    adb("shell", "am", "force-stop", PKG[e])
    json.dump(res, open(path, "w"), indent=1)
