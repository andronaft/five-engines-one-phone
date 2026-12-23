# Raw results

**The article's main table** is made by `tools/v3c_table.py` from three folders:

- `v3/`: Defold and Bevy, whose normal builds skip the flowers out of view, and the first builds of three.js, Godot and Flutter, which draw all 2,000.
- `v3b/`: Defold and Bevy made to draw all 2,000 flowers, the normal builds of both once more, and `start.jsonl` (a first start after installing and three later ones).
- `v3c/`: three.js, Godot and Flutter made to skip the flowers out of view.

`v3d/`: Godot's frame pacing on that lighter scene, and the memory of the five builds of the main table. Every folder has `shots/` for the new builds. The rules of each part were written before
its runs: `SPEC_V3.md`. The chart is drawn by `tools/phone_chart.py`; its PNG is the SVG opened in headless Chrome (`--force-device-scale-factor=2 --window-size=860,456 --screenshot=…`).

**Round 3: `v3/`.** `time.jsonl`: one minute per line, screen held at 90 Hz. Lines without a result are runs that a second installation, a lost
connection or a question of the phone stopped; where one run has several good lines, the first counts (`tools/v3_table.py`). `game_90hz.txt`: the real game on three renderer settings.

**Round 2: `v2/`.** The article takes sizes, pictures and the ten-minute runs from it. One JSON line for every start on the phone: `time.jsonl` (one minute), `long.jsonl` (ten
minutes), `mem.jsonl` (memory), `shots.jsonl` and `shots/` (pictures at 6, 28, 44 and 50 s). Failed starts are lines too, and
these are the reasons: in 8 of the 20 main three.js starts (a white page) and in some others the test script was at fault, not the engine. It stopped apps while they were on screen, after which
this phone does not start the WebView's helper process again, and it lost patience with slow installations and installed twice. `game_ab.txt`: the real game on both Godot renderers.
Pictures with another app's notice on them were deleted, and log excerpts were cut to the lines about the demo itself.
In all logs the home folder of the machine is written as `~`.

**Round 1 and older** (different rules in each engine, debug and release builds mixed; kept for the record):

- `run-20261220/`: first desktop run. Bevy ran with the screen locked, so its frame times and dig latency are invalid.
- `rerun-20261221-0152/`: second run. **Flutter is invalid** (window covered, 21 s without frames). No vsync-on three.js run.
- `rerun-20261221-0202/`: third run, all six configurations. The CPU was nearly fully busy at times, see `load.txt`.
- `rerun-20261221-0348/`: fourth run, on a calmer machine (62–85% idle), all six configurations valid, fixed scenes.
- `*.json` in this folder: a copy of the latest run.
- `emulator/`: the Android emulator run.
- `phone/moto-e15-run1..3/`: the target phone (32-bit, Android 14). `godotgl` is Godot with the OpenGL renderer. Run 1 was
  made without Defold's result file (the script did not fetch it yet). Bevy never drew, so it has no pictures. The top strip of
  these pictures (the phone's status bar) is painted black.
