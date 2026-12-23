# The score of round 2, written down before its phone runs (21 December 2026)

In round 1 we changed the scale after we had seen the phone results, and one of those changes (Defold's toolchain from 4 to 3)
decided who came first. So this time the rules were committed first. (The public copy of this repository has no history, so there you have only our word for the order.) `tools/score_v2.py` does the sums.

- Every measured row turns into points with the limits below. No row is adjusted by hand afterwards. If a limit turns out to be
  silly, the article says so, and the limit stays.
- The weights are those of round 1. They fit our game, not yours, so the script also draws 100,000 random sets of weights and
  counts how often each engine comes first. **A lead of 2 points of 100 or less is a tie.**
- An engine that could not be measured is "not measured", not "1 point": it gets no total.
- The renderer that counts is the engine's faster one with shadows on (95th percentile of the frame time).

| Row (weight) | 5 | 4 | 3 | 2 | 1 |
|---|---|---|---|---|---|
| Phone (15), mean of four: | | | | | |
| – slowest 5 % of frames, from | ≤ 16.7 ms | ≤ 33.4 | ≤ 50 | ≤ 100 | more |
| – dig to new mesh, mean | ≤ 33 ms | ≤ 66 | ≤ 100 | ≤ 200 | more |
| – memory, all processes | ≤ 150 MB | ≤ 250 | ≤ 350 | ≤ 500 | more |
| – start to whole planet | ≤ 3 s | ≤ 5 | ≤ 10 | ≤ 20 | more |
| Release APK, arm64 (10) | ≤ 5 MB | ≤ 15 | ≤ 30 | ≤ 50 | more |
| Runs on the 32-bit phone and builds for iOS (20) | both, native | both, in a WebView | one renderer does not draw | iOS not built | draws nothing |
| Tools on disk for Android and iOS (15) | ≤ 0.5 GB | ≤ 1 | ≤ 4 | ≤ 8 | more |
| One-line change to an Android package (10) | ≤ 20 s | ≤ 60 | ≤ 120 | ≤ 240 | more |
| Built in, of 8 things our game needs (15) | 1 + 4 × share | | | | |
| Maturity for 3D mobile games (15) | our judgement, as in round 1 | | | | |

The eight things: sun shadows, audio, UI with text layout, touch input, translations, meshing off the main thread from the
engine's own language, a scene editor, physics.

What we knew when we wrote this: all numbers of round 1. The limits for disk size and build time were therefore written with the values
known; those rows did not change in round 2. The phone rows were measured again, with changed ports.
