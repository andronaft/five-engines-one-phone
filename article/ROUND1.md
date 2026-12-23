# Round 1 on a Mac and an emulator

Kept for the record. The ports have changed since, and these numbers are **not for comparing engines**. What is still useful here is how a benchmark goes wrong on a desktop.
The main article is [ARTICLE.md](ARTICLE.md), the phone tables are in [APPENDIX.md](APPENDIX.md).

## A. On a Mac

### Lessons from benchmarking on a Mac (these will bite you too)

- **Vsync off is not a fact, it is a request.** In our first run Godot and Defold sat at 120 Hz with vsync off, and
  we nearly published "it cannot be turned off". In two later runs, with the same settings, Godot's median was
  6.9 ms and Defold's 2.6–3.5 ms. Bevy asked for no vsync and got 60 Hz in three runs, then 3.7 ms
  in the fourth, quieter one. Flutter has no switch
  at all. We do not know what macOS bases this on. Check the frame rate you got, not the flag you set.
- **A covered or locked window silently ruins a bench.** With the screen locked, Bevy stalled for up to 5.5 s.
  When another window covered Flutter's, it drew nothing for 21 s and its dig latency went from 5 ms to 127 ms.
  Both JSON files looked valid and the medians looked perfect. Only the frame count (2,246 instead of about 6,900)
  and the maximum gave it away.
- **App Nap.** A window that is visible but not the active app can be throttled after about 30 s, which gave the
  Flutter build p99 frames of 100–200 ms. Opting out (`NSProcessInfo.beginActivity`) helped, but the third run
  still showed 50–109 ms stalls from t = 28 s, so keep the bench window in front too.
- **A shared machine.** This is a working laptop. Load average was 25–250 on the first day and 26–88 in the two
  re-runs, with the CPU at times under 2% idle. We publish the spread of those three
  runs, and next to it a fourth run made when the machine was calmer (62–85% idle, load 8–22).

### Desktop (M1 Max, 1280×720, 60 s)

**The calmer run (the fourth, 21 December, 03:48).** Other work was paused, the screen was unlocked and no window
was covered. It is still one run on a laptop that was not empty, and it uses the fixed scenes:

| | Godot | three.js (Chrome) | Bevy | Flutter | Defold |
|---|---|---|---|---|---|
| Frame time p50 / p95 | 3.9 / 11.2 ms | 2.5 / 7.6 ms (vsync on: 8.3 / 10.3 ms) | 3.7 / 8.1 ms | 8.3 / 8.6 ms (vsync) | 8.3 / 9.8 ms (held at 120 Hz) |
| Startup to first frame | 1.7 s | 0.4–0.5 s after page load | 0.5 s | 1.1 s | 0.7 s |
| World meshing (190 chunks) | 193 ms | 143–180 ms | **10 ms** | 37 ms | 191 ms |
| Dig → new mesh drawn, avg | 12.4 ms | 8.7–12.3 ms | 12.6 ms | 3.4 ms | 9.1 ms |
| Memory, peak | 267 MB | 835–851 MB, whole Chrome | 288 MB | 215 MB | 176 MB |

**The table below shows the range over the first three runs** on a busy machine. Where a range is wide, the number is not reliable,
and that is the point of showing it. One Flutter run is left out because its window was covered.

**Do not rank engines by frame time here.** They ran under different frame caps, and "work per frame" is measured in
a different place in each engine. The rows only show that all five have plenty of room on a desktop.

| | Godot | three.js (Chrome) | Bevy | Flutter | Defold |
|---|---|---|---|---|---|
| Frame time p50 | 6.9–8.3 ms | 2.1–2.2 ms (vsync on: 8.3 ms) | 16.7 ms (held at 60 Hz) | 8.3 ms (vsync) | 2.6–8.3 ms |
| Frame time p95 | 7.6–14.0 ms | 2.7–3.0 ms (vsync on: 9.3–10.2 ms) | 17.2–28.7 ms | 8.4–9.8 ms | 9.0–9.5 ms |
| Work per frame, p50 (not comparable) | GPU 1.0–1.6 ms; main thread 0.3 ms | JS CPU 0.5–0.6 ms, vsync on | – | build + raster 2.3–4.0 ms | process CPU 1.0–1.1 ms |
| Startup to first frame | 1.6–2.0 s; 9.4 s on the very first launch (Metal pipeline compile) | 0.2–1.3 s after page load | 0.5–0.6 s (3.2 s with the screen locked) | 0.7–0.8 s | 0.7–1.0 s |
| World meshing (190 chunks) | 119–214 ms (10 threads) | 109–135 ms, once 1,043 ms (8 workers) | **12–14 ms** (task pool) | 34–35 ms (4 isolates) | 206–496 ms (main thread, time-sliced) |
| Dig → new mesh drawn, avg per run | 9.6–18.4 ms | 8.4–8.8 ms (vsync on) | 20.3–65.1 ms (see below) | 4.8–8.0 ms | 4.1–8.3 ms |
| Memory, peak | 260–272 MB, process RSS | 806–868 MB, **whole Chrome** | 274–296 MB, process RSS | 214–220 MB, process RSS | 157–177 MB, process RSS |

What survives the noise: Bevy meshes the world about ten times faster than Godot and three.js, Defold uses the
least memory, and Godot has the longest first launch. What does not: any claim about who digs faster.

How the dig timer ends in each engine (none of them reaches true scan-out on the display):

- **Godot:** `frame_post_draw` of the frame that shows the last re-meshed chunk.
- **three.js:** right after the `render()` call of the first frame that has every re-meshed chunk.
- **Flutter:** `rasterFinish` of the frame that applied the last chunk.
- **Defold:** the end of the frame of the dig (it re-meshes synchronously inside that frame).
- **Bevy:** the end of the render system of the frame that carried the chunks, which means commands submitted to
  the GPU. In the first three runs its window was also held at 60 Hz, so two frames already cost 33 ms. **Bevy's dig latency is not
  comparable**.

So the dig row is a rough guide (in every engine it is one or two frames), not a contest.

Other notes:

- **Defold drew four times the pixels** of the others on the Mac: its engine reported a 2560×1440 drawable for the
  1280×720 window.
- **Memory:** three.js on desktop is the whole browser. On the emulator (section B) it is the opposite: only the app's own
  process, without the WebView's renderer process. Neither number is comparable with the other engines.
- **Godot's 9.4 s first launch** is shader pipeline compilation. On a phone that becomes a long first load unless
  the pipelines are warmed up ahead of time.

## B. On the emulator

*Made with the first version of the ports: at that time the Defold keeper
stood inside its own pit in the dark and the Flutter camera went underground. The numbers are of that version.*

### Android emulator (arm64, software rendering, same emulator for all)

| | Godot | three.js | Flutter | Defold | Bevy |
|---|---|---|---|---|---|
| APK installed | debug, 27.5 MB | debug, 5.1 MB | release, 23.4 MB | debug, 8.6 MB | release, 68.0 MB: did not install |
| Cold start (`am start -W`) | 0.8–1.1 s | 1.3 s | 1.5 s | **0.5 s** | – |
| First frame of the world | **14.4 s** | 1.5 s | not logged | 1.9 s (world complete at 16.4 s) | – |
| Memory (PSS) at 60 s | 265 MB (306 peak) | 94–103 MB (app process only) | 147 MB | 119 MB | – |
| Dig → mesh, avg | 372 ms | 136 ms | not logged | 92 ms | – |
| Draws the scene correctly? | yes | yes | partly: the camera ends up inside the planet while digging | **partly: near-black ground, no keeper in the shot** | – |

The same spec did not give the same picture. These are the emulator screenshots, taken at different moments of the
run, in the orientation each app chose:

| Godot | three.js | Flutter | Defold |
|---|---|---|---|
| ![Godot: keeper with a lantern on a green hill at night](img/emulator-godot_55s.png) | ![three.js: keeper beside a freshly dug pit](img/emulator-threejs.png) | ![Flutter: camera inside the dug tunnel](img/emulator-flutter.png) | ![Defold: almost black ground under a night sky](img/emulator-defold.png) |

**What was wrong.** The Defold port had been written without ever looking at a rendered frame: its counters were right and its picture was
not. Both ports have been fixed since, and the phone runs in the [main article](ARTICLE.md) use the fixed ones.

What this run shows:

- **Godot's first frame took 14 s** on a software GPU. That is the shader compile cost from section A again, made worse
  by a slow device. It is the main risk we carry into the real game.
- **Godot, three.js and Defold ran debug builds here** (no release keys, by our own rule); only Flutter ran a
  release build. Debug builds are slower by an amount we did not measure, so the table is not fully even.
- **Defold has no threads in Lua.** Building the world on one thread, 8 ms per frame by our choice, took 16 s on the
  emulator. On
  desktop it took 0.2 s, so the problem only shows on slow devices.
- **three.js is the lightest** in app memory, but most of its work happens in the WebView's own process, which
  this number does not include.
- **Bevy did not install** because the shared emulator had 476 MB free, and we were not going to delete other
  people's apps. That is a limit of our machine, not of Bevy. It ran on the phone later.
- **The emulator is 64-bit only.** None of the 32-bit builds were run.
