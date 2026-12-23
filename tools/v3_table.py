#!/usr/bin/env python3
"""Round 3 (results/v3/time.jsonl): one line per build, medians over the good runs with (lowest–highest).
A run counts if it has a result and the screen was at 90 Hz before and after (Godot's default Vulkan is excused, see SPEC_V3.md)."""
import json, pathlib, statistics as st

ROOT = pathlib.Path(__file__).resolve().parent.parent
MAIN = ["defold", "threejs-webgl2", "bevy-gles", "godot-gles", "godot-vulkannopacing", "godot-vulkan", "flutter-vulkan"]
CTRL = ["godot-glesown", "bevy-vulkanpatched", "flutter-profilevulkan", "threejs-webgl2-uncapped"]


def load(path="results/v3/time.jsonl"):
    """{build: [first good run of every run number]} and {build: number of lines that do not count}"""
    good, bad = {}, {}
    for l in (ROOT / path).read_text().splitlines():
        r = json.loads(l)
        b, ok = r["build"], bool(r.get("results") and "all" in r["results"][0])
        if ok and not b.startswith("godot-vulkan-"):
            ok = r.get("refresh_start") == 90 and r.get("refresh_end") == 90
        if ok and r["run"] not in good.setdefault(b, {}):
            good[b][r["run"]] = r
        elif not ok:
            bad[b] = bad.get(b, 0) + 1
    return {b: list(g.values()) for b, g in good.items()}, bad


def fps(m):
    """All ports leave out seconds 0..2 of the first minute, but the three.js port still reports the whole 60 s as its seconds."""
    return m["frames"] / (m["seconds"] - (2 if m["engine"].startswith("three") else 0))


FIELDS = {"fps": fps, "day p50": lambda m: m["day"]["p50"], "night p50": lambda m: m["night"]["p50"],
          "all p50": lambda m: m["all"]["p50"], "p95": lambda m: m["all"]["p95"], "p99": lambda m: m["all"]["p99"],
          "max": lambda m: m["all"]["max"], "dig": lambda m: m["dig_latency"]["avg_ms"]}


def cell(v, nd=1):
    v = sorted(x for x in v if x is not None)
    if not v:
        return "–"
    a, lo, hi = (f"{x:.{nd}f}" for x in (st.median(v), v[0], v[-1]))
    return a + (f" ({lo}–{hi})" if lo != hi else "")


if __name__ == "__main__":
    good, bad = load()
    for tail in ("-shadows", "-noshadows"):
        print(f"\n| {tail[1:]} | n | " + " | ".join(FIELDS) + " | ready s |\n|" + "---|" * (len(FIELDS) + 3))
        for b in MAIN + CTRL:
            rs = good.get(b + tail, [])
            if rs:
                print(f"| {b} | {len(rs)} | " + " | ".join(cell([f(r["results"][0]) for r in rs]) for f in FIELDS.values())
                      + f" | {cell([r.get('world_ready_s') for r in rs])} |")
    print("\nlines that do not count:", bad)
