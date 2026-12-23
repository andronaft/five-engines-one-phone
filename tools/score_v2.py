#!/usr/bin/env python3
"""The score by the rules of SCORING_V2.md, with the builds that skip the flowers out of view: frame times of rounds 3 and 3c, memory of round 3d.
usage: tools/score_v2.py [row=weight ...] [--random 100000] [--defaults-only]
--defaults-only: a renderer that does not draw counts only if the engine picks it by default (Defold's Vulkan is optional)."""
import json, pathlib, random, statistics as st, sys
import v3_table

ROOT = pathlib.Path(__file__).resolve().parent.parent
V2 = ROOT / "results" / "v2"
ENGINES = ["godot", "threejs", "bevy", "flutter", "defold"]
WEIGHTS = {"phone": 15, "size": 10, "runs": 20, "tools": 15, "change": 10, "builtin": 15, "maturity": 15}
TOOLS_GB = {"godot": 0.56, "threejs": 0.75, "bevy": 11.0, "flutter": 3.4, "defold": 0.5}     # appendix E
CHANGE_S = {"godot": 15.7, "threejs": 93, "bevy": 15, "flutter": 163, "defold": 19}           # appendix E
BUILTIN = {  # shadows, audio, UI, touch, translations, meshing off the main thread, scene editor, physics
    "godot": "11111111", "threejs": "11110100", "bevy": "11110100", "flutter": "10111100", "defold": "01110011"}
MATURITY = {"godot": 4, "threejs": 3, "bevy": 2, "flutter": 2, "defold": 3}
# Renderers of an engine that we built and that draw nothing on the phone (they are not in time.jsonl, there is nothing to time).
# Defold's Vulkan is optional, its default OpenGL ES works; the rule says "one renderer does not draw", so it counts all the same.
SILENT = {"bevy": ["vulkan"], "defold": ["vulkan"]}
# Control builds: not what a reader would get from the engine, so they do not take part.
CONTROL = ("profilevulkan", "vulkanpatched", "glesown", "uncapped", "nopacing", "noshadows")
IOS_BUILT = {"godot": True, "threejs": True, "bevy": False, "flutter": True, "defold": True}


def points(v, limits):
    return next((5 - i for i, l in enumerate(limits) if v <= l), 1)


def rows(name):
    f = V2 / name
    return [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []


def measured():
    runs = [r for f in ("v3", "v3c") for rs in v3_table.load(f"results/{f}/time.jsonl")[0].values() for r in rs]
    mem = [json.loads(l) for l in (ROOT / "results/v3d/mem.jsonl").read_text().splitlines()]
    out = {}
    for e in ENGINES:
        by = {}
        for r in runs:
            if r["build"].startswith(e + "-") and r["build"].endswith("shadows") and not any(c in r["build"] for c in CONTROL) \
                    or r["build"] == e + "-shadows":
                by.setdefault(r["build"], []).append(r)
        good = {b: [r for r in rs if r.get("results")] for b, rs in by.items()}
        silent = SILENT.get(e, []) + [b for b, rs in good.items() if not rs]
        good = {b: rs for b, rs in good.items() if rs}
        if not good:
            out[e] = {"silent": silent}
            continue
        med = lambda rs, f: st.median(f(r) for r in rs)
        b = min(good, key=lambda b: med(good[b], lambda r: r["results"][0]["all"]["p95"]))
        m = [sum(v for k, v in r["pss_mb"].items() if k != "sh") for r in mem if r["build"] == b and r.get("pss_mb")]
        out[e] = {"build": b, "runs": len(good[b]), "silent": silent,
                  "p95": med(good[b], lambda r: r["results"][0]["all"]["p95"]),
                  "dig": med(good[b], lambda r: r["results"][0]["dig_latency"]["avg_ms"]),
                  "start": med([r for r in good[b] if r.get("world_ready_s")], lambda r: r["world_ready_s"]),
                  "mem": st.median(m) if m else None}
    return out


def apk_mb(e):  # three.js has no native code: one APK for every phone
    return json.loads((V2 / "apk_sizes.json").read_text())[e]["bytes"] / 1e6


def table():
    out = {}
    for e, m in measured().items():
        if "p95" not in m or m["mem"] is None:
            continue
        four = [points(m["p95"], [16.7, 33.4, 50, 100]), points(m["dig"], [33, 66, 100, 200]),
                points(m["mem"], [150, 250, 350, 500]), points(m["start"], [3, 5, 10, 20])]
        runs = 2 if not IOS_BUILT[e] else 3 if m["silent"] else 4 if e == "threejs" else 5
        out[e] = {"phone": sum(four) / 4, "size": points(apk_mb(e), [5, 15, 30, 50]), "runs": runs,
                  "tools": points(TOOLS_GB[e], [0.5, 1, 4, 8]), "change": points(CHANGE_S[e], [20, 60, 120, 240]),
                  "builtin": 1 + 4 * BUILTIN[e].count("1") / 8, "maturity": MATURITY[e]}
    return out


def total(p, w):
    return sum(w[k] * p[k] for k in w) / (5 * sum(w.values())) * 100


if __name__ == "__main__":
    args = sys.argv[1:]
    n = int(args[args.index("--random") + 1]) if "--random" in args else 100000
    if "--defaults-only" in args:
        SILENT.pop("defold")
    w = dict(WEIGHTS)
    for a in args:
        k, _, v = a.partition("=")
        if v:
            w[k] = float(v)
    print(json.dumps(measured(), indent=1))
    t = table()
    for e in sorted(t, key=lambda e: -total(t[e], w)):
        print(f"{e:8} {total(t[e], w):5.1f}  {t[e]}")
    rnd = random.Random(20261221)
    first, tie = dict.fromkeys(t, 0), 0
    for _ in range(n):  # every split of the 100 points is equally likely
        r = {k: rnd.expovariate(1) for k in w}
        s = sorted(((total(t[e], r), e) for e in t), reverse=True)
        if s[0][0] - s[1][0] <= 2:
            tie += 1
        else:
            first[s[0][1]] += 1
    print("random weights:", {e: f"{c / n:.1%}" for e, c in first.items()}, f"tie {tie / n:.1%}")
