#!/usr/bin/env python3
"""results/v2/time.jsonl as a table: for every build the median over its runs, and the lowest and highest run."""
import json, pathlib, statistics as st
R = pathlib.Path(__file__).resolve().parent.parent / "results" / "v2"
by = {}
for l in (R / "time.jsonl").read_text().splitlines():
    d = json.loads(l)
    by.setdefault(d["build"], []).append(d)
print(f"{'build':34} runs {'p50':>17} {'p95':>19} {'p99':>19} {'max':>17} {'dig ms':>17} {'ready s':>16} {'fps':>14}  Hz")
for b, rs in sorted(by.items()):
    ok = [r for r in rs if r.get("results") and "all" in r["results"][0]]
    if not ok:
        print(f"{b:34} {len(ok)}/{len(rs)}  no result")
        continue
    def c(f):
        v = [f(r) for r in ok if f(r) is not None]
        return f"{st.median(v):.1f} ({min(v):.1f}-{max(v):.1f})" if v else "-"
    a = lambda k: (lambda r: r["results"][0]["all"][k])
    hz = sorted({str(r.get("refresh_start", "?")) + ">" + str(r.get("refresh_end", "?")) for r in ok})
    print(f"{b:34} {len(ok)}/{len(rs)} {c(a('p50')):>18} {c(a('p95')):>19} {c(a('p99')):>19} {c(a('max')):>19}"
          f" {c(lambda r: r['results'][0]['dig_latency']['avg_ms']):>19} {c(lambda r: r.get('world_ready_s')):>16}"
          f" {c(lambda r: r['results'][0]['frames'] / r['results'][0]['seconds']):>16}  {' '.join(hz)}")
