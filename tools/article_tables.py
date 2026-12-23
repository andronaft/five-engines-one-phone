#!/usr/bin/env python3
"""Prints round 3 as it was before the flowers were found (the main tables of the article are made by tools/v3c_table.py), the control builds,
the ten-minute runs, the sizes, the memory of round 2 and the real game. Nothing in them is typed by hand except the lines of code (wc -l)."""
import json, pathlib, re, statistics as st
import v3_table

ROOT = pathlib.Path(__file__).resolve().parent.parent
MAIN = ["defold", "threejs-webgl2", "bevy-gles", "godot-gles", "flutter-vulkan"]
GODOT = ["godot-gles", "godot-vulkan", "godot-vulkannopacing"]
CODE = {"defold": 1290, "threejs": 850, "bevy": 1760, "godot": 1120, "flutter": 1480}
APK = json.loads((ROOT / "results/v2/apk_sizes.json").read_text())
rows = lambda n: [json.loads(l) for l in (ROOT / "results/v2" / n).read_text().splitlines()]
good, mem = v3_table.load()[0], rows("mem.jsonl")


def cell(b, f, nd=0):
    return v3_table.cell([f(r) for r in good.get(b, [])], nd)


def pss(b):
    v = [sum(x for k, x in r["pss_mb"].items() if k != "sh") for r in mem if r["build"] == b and r.get("pss_mb")]
    return f"{st.median(v):.0f} MB" if v else "–"


part = lambda p, k: lambda r: r["results"][0][p][k]
FPS = lambda r: v3_table.fps(r["results"][0])
DIG = lambda r: r["results"][0]["dig_latency"]["avg_ms"]
READY = lambda r: r.get("world_ready_s")
ROWS = [("Frames per second, average", FPS, 0), ("Normal frame by day, ms", part("day", "p50"), 0), ("Normal frame by night, ms", part("night", "p50"), 0),
        ("1 frame in 20 is slower than, ms", part("all", "p95"), 0), ("1 frame in 100 is slower than, ms", part("all", "p99"), 0), ("Worst frame, ms", part("all", "max"), 0),
        ("Dig, ms", DIG, 0), ("Start to whole planet, s", READY, 1)]
line = lambda name, cells: print("| " + " | ".join([name, *cells]) + " |")


def block(title, builds):
    print("\n" + title, {b: len(good.get(b, [])) for b in builds})
    for name, f, nd in ROWS:
        line(name, [cell(b, f, nd) for b in builds])


block("MAIN, shadows", [b + "-shadows" for b in MAIN])
line("Memory", [pss(b + "-shadows") for b in MAIN])
line("Release app, 64-bit", [f"{APK[b.split('-')[0]]['bytes'] / 1e6:.1f} MB" for b in MAIN])
line("Our code, lines", [f"{CODE[b.split('-')[0]]:,}" for b in MAIN])
block("MAIN, no shadows", [b + "-noshadows" for b in MAIN])
block("GODOT, shadows", [b + "-shadows" for b in GODOT])
block("GODOT, no shadows", [b + "-noshadows" for b in GODOT])
block("CONTROL", ["godot-glesown-noshadows", "bevy-vulkanpatched-shadows", "bevy-vulkanpatched-noshadows", "flutter-profilevulkan-shadows",
                  "flutter-profilevulkan-noshadows", "threejs-webgl2-uncapped-shadows", "threejs-webgl2-uncapped-noshadows"])
print("\nTEN MINUTES (round 2, free screen)")
for r in rows("long.jsonl"):
    x = [m for m in r.get("results") or [] if "all" in m]
    if x:
        mid = [m["all"]["p50"] for m in x]
        line(r["build"], [f"{mid[0]:.1f}", f"{mid[-1]:.1f}", f"{max(mid):.1f}", f"{x[0]['all']['p95']:.1f}", f"{x[-1]['all']['p95']:.1f}", f"{r['temp_before']:.0f} → {r['temp_after']:.0f}"])
games = sorted((ROOT / "results/v3").glob("game_*.txt"))
for f in games:
    print("\nTHE REAL GAME", f.name)
    seen = {}
    for b in re.split(r"^== ", f.read_text(), flags=re.M)[1:]:
        d = {k: tuple(map(float, v)) for k, *v in re.findall(r"part (.+?) p50 ([\d.]+) p95 ([\d.]+)", b)}
        m = re.search(r"done frame ms p50 ([\d.]+) p95 ([\d.]+).*?frames (\d+)", b)
        if m:
            d["route"] = (float(m[1]), float(m[2]))
            d["frames"] = (float(m[3]), 0)
            seen.setdefault(b.split()[0], []).append(d)
    for name, k, i in [("Walking, median", "walk", 0), ("Digging down, median", "dig down", 0), ("Route, median", "route", 0),
                       ("Route, 1 frame in 20 is slower than", "route", 1), ("Frames drawn", "frames", 0)]:
        line(name, [v3_table.cell([d[k][i] for d in seen[v]], 0) for v in seen])
    print(list(seen), [len(v) for v in seen.values()])
