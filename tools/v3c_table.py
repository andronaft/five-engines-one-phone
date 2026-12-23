#!/usr/bin/env python3
"""The article's main table: every port when it skips the flowers out of view (rounds 3 + 3b for Defold and Bevy, which do it by themselves, round 3c for the others)
and when it draws all 2,000 (round 3b for Defold and Bevy, round 3 for the others). See SPEC_V3.md. Medians of the good runs, (lowest–highest)."""
import json
import v3_table as v

R3, R3B = v.load()[0], v.load("results/v3b/time.jsonl")[0]
R3C, BAD = v.load("results/v3c/time.jsonl") if (v.ROOT / "results/v3c/time.jsonl").exists() else ({}, {})
ENGINES = {"Defold": ("defold", "defold-allflowers"), "three.js": ("threejs-webgl2-culled", "threejs-webgl2"),
           "Godot": ("godot-gles-culled", "godot-gles"), "Bevy": ("bevy-gles", "bevy-gles-allflowers"), "Flutter": ("flutter-vulkan-culled", "flutter-vulkan")}


def runs(engine, skips, tail):
    """The five runs of one port. Defold and Bevy normal: round 3, as published, not mixed with the repeat in 3b."""
    b = ENGINES[engine][0 if skips else 1] + tail
    return (R3C if "culled" in b else R3B if "allflowers" in b else R3).get(b, [])


if __name__ == "__main__":
    for tail in ("-shadows", "-noshadows"):
        for skips in (True, False):
            print(f"\n**{tail[1:]}, {'flowers out of view skipped' if skips else 'all 2,000 flowers drawn'}**\n\n| | n | " + " | ".join(v.FIELDS) + " | ready s |\n|" + "---|" * (len(v.FIELDS) + 3))
            for e in ENGINES:
                rs = runs(e, skips, tail)
                if rs:
                    print(f"| {e} | {len(rs)} | " + " | ".join(v.cell([f(r["results"][0]) for r in rs]) for f in v.FIELDS.values()) + f" | {v.cell([r.get('world_ready_s') for r in rs])} |")
    print("\nWHOLE NUMBERS, for the article")
    for tail in ("-shadows", "-noshadows"):
        for skips in (True, False):
            print(f"\n{tail} skips={skips} | " + " | ".join(ENGINES))
            for k, f in list(v.FIELDS.items()) + [("ready", None)]:
                print(f"| {k} | " + " | ".join(v.cell([(f(r["results"][0]) if f else r.get("world_ready_s")) for r in runs(e, skips, tail)], 0 if f else 1) for e in ENGINES) + " |")
    rs = R3C.get("godot-glesown-culled-noshadows", [])
    print("\ngodot-glesown-culled-noshadows", len(rs), {k: v.cell([f(r["results"][0]) for r in rs]) for k, f in v.FIELDS.items()})
    print("lines that do not count:", BAD)
    f = v.ROOT / "results/v3d"
    if f.exists():
        d, bad = v.load("results/v3d/time.jsonl")
        print("\nGODOT, round 3d")
        for b, rs in d.items():
            print(f"| {b} | {len(rs)} | " + " | ".join(v.cell([g(r["results"][0]) for r in rs], 0) for g in v.FIELDS.values()) + " |")
        print("lines that do not count:", bad)
        mem = {}
        for r in map(json.loads, (f / "mem.jsonl").read_text().splitlines()):
            if r.get("pss_mb"):
                mem.setdefault(r["build"], []).append(sum(x for k, x in r["pss_mb"].items() if k != "sh"))
        print("MEMORY, MB", {b: v.cell(x, 0) for b, x in mem.items()})
