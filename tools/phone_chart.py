#!/usr/bin/env python3
"""Draws article/img/phone-fps.svg: average frames per second over the minute on the moto e15, every port with the flowers out of view skipped
(rounds 3 and 3c) and with all 2,000 drawn (rounds 3b and 3). A bar is the median of five runs, the dotted mark goes from the lowest to the highest run where they differ by more than 2.
The PNG of the same name is this SVG in headless Chrome, twice the size (command in results/README.md)."""
import statistics as st
import v3_table, v3c_table as t

SUBS = {"Defold": "OpenGL ES", "three.js": "WebGL 2 in a WebView", "Godot": "OpenGL ES", "Bevy": "OpenGL ES", "Flutter": "flutter_scene, OpenGL ES"}
W, PANEL, GAP, LEFT, TOP, H, BAR, MAX = 860, 290, 46, 188, 132, 58, 18, 90.0
SKIP, ALL, INK, GREY = "#257de0", "#a9c4e4", "#191919", "#5c5c5c"
bottom = TOP + H * len(SUBS)


def spread(a, b, y):
    """A dotted line from a to b with a small tick at each end, on a white edge so it reads on both blues."""
    ticks = f"M{a:.1f} {y - 4}v8M{b:.1f} {y - 4}v8"
    return (f'<path d="{ticks}M{a:.1f} {y}H{b:.1f}" stroke="#ffffff" stroke-width="4.5" stroke-linecap="round" fill="none" opacity=".85"/>'
            f'<path d="{ticks}" stroke="{INK}" stroke-width="1.5" stroke-linecap="round" fill="none"/>'
            f'<line x1="{a + 3.2:.1f}" y1="{y}" x2="{b - 2:.1f}" y2="{y}" stroke="{INK}" stroke-width="2" stroke-linecap="round" stroke-dasharray="0 3.6"/>')


o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {bottom + 34}" font-family="system-ui, -apple-system, Segoe UI, Roboto, sans-serif" '
     'role="img" aria-label="Average frames per second of five engines on a moto e15 at 90 Hz, with and without shadows, with the flowers out of view skipped or drawn">',
     '<rect width="100%" height="100%" fill="#ffffff"/>',
     f'<text x="24" y="32" font-size="17" font-weight="600" fill="{INK}">Average frames per second on a moto e15. The screen allows 90.</text>',
     f'<text x="24" y="54" font-size="13" fill="{GREY}">First ports, one phone. Longer is better. A bar is the middle one of five runs.</text>',
     f'<rect x="24" y="68" width="14" height="12" rx="2" fill="{SKIP}"/><text x="44" y="79" font-size="13" fill="{INK}">Flowers out of view are skipped</text>',
     f'<rect x="262" y="68" width="14" height="12" rx="2" fill="{ALL}"/><text x="282" y="79" font-size="13" fill="{INK}">All 2,000 flowers are drawn</text>',
     spread(476, 502, 74) + f'<text x="512" y="79" font-size="13" fill="{INK}">Lowest to highest run, if more than 2 apart</text>']
for i, (n, sub) in enumerate(SUBS.items()):
    y = TOP + H * i + H / 2
    o.append(f'<text x="24" y="{y - 1:.0f}" font-size="14" font-weight="600" fill="{INK}">{n}</text><text x="24" y="{y + 15:.0f}" font-size="12" fill="{GREY}">{sub}</text>')
for p, (title, tail) in enumerate([("With shadows", "-shadows"), ("Without shadows", "-noshadows")]):
    x0 = LEFT + p * (PANEL + GAP)
    x = lambda v: x0 + PANEL * v / MAX
    o.append(f'<text x="{x0}" y="{TOP - 14}" font-size="13" font-weight="600" fill="{INK}">{title}</text>')
    for v in (0, 30, 60, 90):
        o.append(f'<line x1="{x(v):.1f}" y1="{TOP - 4}" x2="{x(v):.1f}" y2="{bottom}" stroke="#e7e7e7"/><text x="{x(v):.1f}" y="{bottom + 18}" font-size="12" fill="{GREY}" text-anchor="middle">{v}</text>')
    for i, n in enumerate(SUBS):
        for k, skips in enumerate((True, False)):
            v = [v3_table.fps(r["results"][0]) for r in t.runs(n, skips, tail)]
            assert len(v) == 5, (n, skips, tail, len(v))
            m, r, y = min(st.median(v), MAX), 4, TOP + H * i + H / 2 + (k - 1) * (BAR + 2) + 1
            o.append(f'<path d="M{x0} {y}H{x(m) - r:.1f}q{r} 0 {r} {r}v{BAR - 2 * r}q0 {r} -{r} {r}H{x0}z" fill="{SKIP if skips else ALL}"/>')
            if max(v) - min(v) > 2:
                o.append(spread(x(min(v)), x(max(v)), y + BAR / 2))
            o.append(f'<text x="{x(max(max(v), m) if max(v) - min(v) > 2 else m) + 8:.1f}" y="{y + 14}" font-size="13" fill="{INK}">{st.median(v):.0f}</text>')
o.append("</svg>")
(v3_table.ROOT / "article/img/phone-fps.svg").write_text("\n".join(o) + "\n")
