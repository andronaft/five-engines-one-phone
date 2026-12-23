#!/usr/bin/env python3
"""Re-score the five engines with your own weights.
usage: tools/score.py                        our weights
       tools/score.py runtime=30 features=0  change any of them; the total is normalised to 100"""
import sys

ENGINES = ["Godot", "three.js", "Bevy", "Flutter", "Defold"]
# criterion: (our weight, scores 1-5 in the order of ENGINES); the scale is in article/ARTICLE.md, "How we scored"
TABLE = {
    "builds32": (20, [5, 4, 2, 5, 5]),
    "runtime": (15, [2, 4, 1, 1, 5]),
    "size": (10, [3, 5, 1, 3, 5]),
    "access": (15, [5, 5, 3, 4, 3]),
    "iteration": (10, [5, 4, 2, 2, 5]),
    "features": (15, [5, 4, 5, 5, 3]),
    "maturity": (15, [4, 3, 2, 2, 3]),
}
weights = {k: float(w) for k, (w, _) in TABLE.items()}
for arg in sys.argv[1:]:
    key, _, value = arg.partition("=")
    if key not in weights or not value.replace(".", "", 1).isdigit():
        sys.exit(f"bad argument '{arg}'. Criteria: {', '.join(weights)}")
    weights[key] = float(value)
total = sum(weights.values()) or sys.exit("all weights are 0")
scores = [sum(weights[k] * s[i] for k, (_, s) in TABLE.items()) / (5 * total) * 100 for i in range(5)]
for score, name in sorted(zip(scores, ENGINES), reverse=True):
    print(f"{name:9} {score:5.1f}  {'#' * round(score / 2)}")
