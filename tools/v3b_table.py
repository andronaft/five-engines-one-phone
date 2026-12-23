#!/usr/bin/env python3
"""Round 3b (results/v3b/): what drawing the 2,000 flowers out of view costs, and first against later starts."""
import json, statistics as st
import v3_table as v

if __name__ == "__main__":
    good, bad = v.load("results/v3b/time.jsonl")
    for tail in ("-shadows", "-noshadows"):
        print(f"\n| {tail[1:]} | n | " + " | ".join(v.FIELDS) + " |\n|" + "---|" * (len(v.FIELDS) + 2))
        for b in ("defold", "defold-allflowers", "bevy-gles", "bevy-gles-allflowers"):
            rs = good.get(b + tail, [])
            if rs:
                print(f"| {b} | {len(rs)} | " + " | ".join(v.cell([f(r["results"][0]) for r in rs]) for f in v.FIELDS.values()) + " |")
    print("\nlines that do not count:", bad)
    f = v.ROOT / "results/v3b/start.jsonl"
    rows = [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []
    print("\n| start to whole planet, s | first after installing | the next three |\n|---|---|---|")
    for b in dict.fromkeys(r["build"] for r in rows):
        t = [r["world_ready_all_s"] for r in rows if r["build"] == b and r.get("world_ready_s")]
        if t:
            print(f"| {b} | {v.cell([x[0] for x in t])} | {v.cell([y for x in t for y in x[1:]])} |")
