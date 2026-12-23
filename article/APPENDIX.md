# Appendix: the rest of the tables

The main article is [ARTICLE.md](ARTICLE.md). The frame times are from rounds 3, 3b, 3c and 3d (`results/v3/`, `v3b/`, `v3c/`, `v3d/`), sizes and section B from round 2
(`results/v2/`). Round 1 on a Mac and an emulator is in [ROUND1.md](ROUND1.md).

## A. Round 3 in full

**The phone:** Motorola moto e15, MediaTek MT6769V/CB, Mali-G52 MC2 (OpenGL ES 3.2, driver r32p1), 32-bit Android 14, WebView 159.0.8154.107. Screen held at 90 Hz, battery
26 to 31 °C, Android's thermal status 0 in every run. The [rules](../SPEC_V3.md) were written down before the runs of each part, with the changes on the way marked as such.

A run counts if the screen was at 90 Hz just before and just after the minute. The one exception is Godot's Vulkan build as it comes: in round 3 the phone always went down to 60 Hz with it, so
its runs count as they are. In round 3d that happened in one run of five. The build without frame pacing lost the 90 Hz too, in 4 of 9 runs of round 3d. We do not know the cause.

**Which runs are where:**

| | Defold, Bevy | three.js, Godot, Flutter |
|---|---|---|
| Flowers out of view skipped | the normal builds, round 3 | new builds, round 3c |
| All 2,000 flowers drawn | new builds, round 3b | the normal builds, round 3 |

Round 3b also ran the normal Defold and Bevy builds again, the following night: 89 and 36 frames a second with shadows, 89 and 44 without. Round 3 had 89 and 37, 89 and 44.

### Shadows on, flowers out of view skipped, five runs each

| | Defold | three.js | Godot | Bevy | Flutter |
|---|---|---|---|---|---|
| Frames per second, average | 89 | 83 (82–83) | 58 (58–59) | 37 (36–38) | 26 (25–26) |
| Normal frame by day, ms | 11 | 12 | 18 | 37 (35–39) | 66 (66–77) |
| Normal frame by night, ms | 11 | 11 | 16 (15–16) | 19 | 22 |
| 1 frame in 20 is slower than, ms | 14 | 16 (16–18) | 21 | 41 (39–43) | 88 (88–89) |
| 1 frame in 100 is slower than, ms | 26 (25–26) | 25 (25–26) | 23 | 43 (41–45) | 109 (100–110) |
| Worst frame, ms | 66 | 47 (37–71) | 683 (41–763) | 73 (57–93) | 829 (755–1011) |
| Dig to the next frame, ms | 40 (39–41) | 25 (24–28) | 68 (62–69) | 57 (56–59) | 56 (54–58) |
| Start to whole planet, s (mostly first starts, see below) | 6.7 (5.7–7.1) | 5.0 (4.6–5.8) | 15.3 (6.6–15.5) | 5.9 (5.9–6.4) | 11.4 (10.4–14.1) |
| Memory (round 3d, three runs) | 189 MB (177–191) | 351 MB (340–358) | 281 MB (280–296) | 325 MB (315–326) | 350 MB (347–360) |
| Release app, 64-bit | 7.8 MB | 1.3 MB | 25.9 MB | 22.8 MB | 23.4 MB |
| Our code, lines | 1,290 | 850 | 1,120 | 1,760 | 1,480 |

### Shadows on, all 2,000 flowers drawn, five runs each

| | Defold | three.js | Godot | Bevy | Flutter |
|---|---|---|---|---|---|
| Frames per second, average | 65 (64–65) | 40 (40–41) | 28 | 23 (22–24) | 19 (19–20) |
| Normal frame by day, ms | 13 | 29 | 37 (37–38) | 52 (51–59) | 77 (68–77) |
| Normal frame by night, ms | 16 (16–18) | 20 | 32 (31–32) | 33 | 33 |
| 1 frame in 20 is slower than, ms | 24 (23–24) | 41 (40–45) | 42 (42–44) | 57 (55–65) | 121 (99–121) |
| 1 frame in 100 is slower than, ms | 40 (37–41) | 58 (56–62) | 51 (46–53) | 60 (59–69) | 133 (122–143) |
| Worst frame, ms | 81 (77–89) | 90 (86–386) | 679 (634–897) | 86 (70–105) | 1111 (867–1211) |
| Dig to the next frame, ms | 46 (45–48) | 41 (39–41) | 96 (95–98) | 97 (97–99) | 77 (75–82) |
| Start to whole planet, s (mostly first starts, see below) | 6.7 (6.4–6.9) | 5.5 (5.1–6.0) | 14.7 (14.3–17.7) | 5.9 (5.7–6.0) | 11.3 (10.6–14.5) |

### Shadows off, flowers out of view skipped, five runs each

| | Defold | three.js | Godot | Bevy | Flutter |
|---|---|---|---|---|---|
| Frames per second, average | 89 (89–90) | 90 (90–91) | 61 (61–62) | 44 (41–45) | 37 (36–37) |
| Normal frame by day, ms | 11 | 11 | 16 | 25 (25–27) | 33 |
| Normal frame by night, ms | 11 | 11 | 15 (15–16) | 19 (18–21) | 22 |
| 1 frame in 20 is slower than, ms | 14 | 12 | 20 | 28 (28–31) | 44 |
| 1 frame in 100 is slower than, ms | 26 (25–27) | 14 (13–14) | 21 | 31 (30–35) | 66 (66–77) |
| Worst frame, ms | 68 (66–76) | 30 (24–37) | 669 (662–689) | 63 (56–88) | 100 (99–110) |
| Dig to the next frame, ms | 40 (40–41) | 25 (24–25) | 67 (66–69) | 59 (55–64) | 56 (54–57) |
| Start to whole planet, s (mostly first starts, see below) | 6.8 (6.3–7.7) | 5.0 (3.7–5.7) | 14.4 (13.5–15.6) | 5.9 (5.1–6.0) | 9.9 (6.2–10.6) |

### Shadows off, all 2,000 flowers drawn, five runs each

| | Defold | three.js | Godot | Bevy | Flutter |
|---|---|---|---|---|---|
| Frames per second, average | 74 (66–75) | 50 (49–50) | 30 | 26 | 25 (24–25) |
| Normal frame by day, ms | 11 (11–13) | 20 | 34 (33–34) | 41 (41–42) | 34 (33–34) |
| Normal frame by night, ms | 15 (14–17) | 20 | 31 (31–32) | 33 | 33 |
| 1 frame in 20 is slower than, ms | 21 (19–23) | 27 (26–28) | 36 (35–37) | 46 (46–47) | 78 |
| 1 frame in 100 is slower than, ms | 38 (35–40) | 42 (40–42) | 52 (40–53) | 50 (49–52) | 99 (89–99) |
| Worst frame, ms | 78 (71–82) | 69 (66–80) | 606 (599–662) | 90 (66–104) | 121 (110–132) |
| Dig to the next frame, ms | 48 (45–49) | 39 (38–40) | 95 (94–97) | 99 (97–99) | 75 (73–80) |
| Start to whole planet, s (mostly first starts, see below) | 6.9 (6.7–7.6) | 5.4 (3.8–6.6) | 13.6 (12.4–15.2) | 6.2 (5.9–7.3) | 10.0 (9.5–10.7) |

**How the flowers are skipped.** Defold and Bevy have 2,000 separate flowers, and each one is tested. Bevy does it by itself, Defold because our render script passes the camera's view (`frustum`), as its standard script does. In three.js and Godot the planet is cut into 96 patches (the six faces of a cube, 4 × 4 on each),
and every patch is one `InstancedMesh` or `MultiMesh`, which the engine tests as a whole. flutter_scene tests every flower itself with `cullInstances: true`. We compared the pictures of all these builds with the old ones by eye, at the same
seconds: same flowers, same places, same colours. Our counter of triangles gives 320,000 for the flowers in every build. It counts what exists, not what is drawn, and that is how we missed this.

**Ties.** Our rule from before the runs: two builds less than one step of the screen (11.1 ms) apart, both paced by the screen, are a tie. Defold and three.js are such a tie. Bevy and Flutter by night are too (19 and 22 ms), but by day
they are 30 ms apart. A tie at the screen's limit does not mean equal speed: with all flowers drawn, where neither reaches the limit, Defold has 65 frames a second and three.js 40.
Without shadows some averages are a little above 90 (90.5), because the screen's real rate is not exactly 90. Godot's normal frame is only 6 ms behind three.js by day, but its frames do not follow the steps of the screen, and it was slower in every run.

### First start and later starts

One start right after installing and three more without installing again, twice for each build (`results/v3b/start.jsonl`). Seconds from launch to the whole planet. These builds have shadows; three.js, Godot and Flutter draw all flowers.

| | First after installing | Later |
|---|---|---|
| Defold | 6.9 (6.6–7.2) | 5.1 (5.0–5.4) |
| three.js | 6.1 (5.1–7.0) | 3.7 (3.1–4.3) |
| Godot, OpenGL | 14.4 (14.1–14.8) | 6.5 (6.4–6.8) |
| Godot, Vulkan, frame pacing off | 19.5 (18.3–20.6) | 13.8 (13.6–13.8) |
| Bevy, OpenGL | 6.4 (5.6–7.1) | 2.2 (1.9–3.1) |
| Flutter | 11.0 | 6.4 (6.1–7.3) |

In the one-minute runs the test script installs a build again only if another build of the same engine ran before it. In the shuffled order most runs are therefore first starts, but not all, and the script did not write down which. The low ends of the start times in the tables
above are often later starts. In round 3c there are four: Godot with shadows (6.6 s, and no freeze: its worst frame was 41 ms), Flutter without shadows (6.2 s), three.js without shadows (3.7 s) and Godot with Defold's
light (7.0 s). Round 3 has some too. For a clean number use the table here.

### Godot three ways, all 2,000 flowers drawn, five runs each

Shadows on:

| | OpenGL | Vulkan, default | Vulkan, frame pacing off |
|---|---|---|---|
| Frames per second, average | 28 | 17 (13–19) | 28 (26–28) |
| Normal frame by day, ms | 37 (37–38) | 50 (49–63) | 32 (31–33) |
| Normal frame by night, ms | 32 (31–32) | 50 (44–61) | 23 (23–27) |
| 1 frame in 20 is slower than, ms | 42 (42–44) | 129 (112–154) | 109 (107–113) |
| 1 frame in 100 is slower than, ms | 51 (46–53) | 166 (135–216) | 125 (121–136) |
| Worst frame, ms | 679 (634–897) | 268 (217–459) | 234 (147–308) |
| Dig to the next frame, ms | 96 (95–98) | 133 (122–168) | 90 (87–98) |
| Start to whole planet, s | 14.7 (14.3–17.7) | 19.3 (18.0–20.1) | 19.7 (19.3–23.5) |

Shadows off:

| | OpenGL | Vulkan, default | Vulkan, frame pacing off |
|---|---|---|---|
| Frames per second, average | 30 | 17 (16–19) | 33 (23–36) |
| Normal frame by day, ms | 34 (33–34) | 49 (45–60) | 24 (24–26) |
| Normal frame by night, ms | 31 (31–32) | 54 (46–57) | 25 (23–34) |
| 1 frame in 20 is slower than, ms | 36 (35–37) | 116 (91–129) | 93 (54–119) |
| 1 frame in 100 is slower than, ms | 52 (40–53) | 140 (123–173) | 113 (106–147) |
| Worst frame, ms | 606 (599–662) | 208 (159–236) | 191 (177–244) |
| Dig to the next frame, ms | 95 (94–97) | 139 (125–146) | 99 (88–136) |
| Start to whole planet, s | 13.6 (12.4–15.2) | 19.3 (7.2–22.1) | 19.2 (17.6–22.0) |

Shadows on, flowers out of view skipped (round 3d, right after 3c, where the same OpenGL build had 58; we do not know why it differs):

| | OpenGL | Vulkan, default | Vulkan, frame pacing off |
|---|---|---|---|
| Frames per second, average | 56 | 24 (24–29) | 46 (43–47) |
| Normal frame by day, ms | 18 | 35 (33–37) | 23 (22–23) |
| Normal frame by night, ms | 17 | 44 (33–44) | 18 (18–22) |
| 1 frame in 20 is slower than, ms | 22 | 45 (44–46) | 27 (26–28) |
| 1 frame in 100 is slower than, ms | 23 (23–24) | 57 (51–62) | 46 (41–47) |
| Worst frame, ms | 671 (666–675) | 89 (72–100) | 57 (53–67) |
| Dig to the next frame, ms | 72 (71–72) | 116 (98–118) | 78 (76–84) |

- **Runs that do not count:** without frame pacing the screen had gone to 60 Hz at the end of 4 of the 9 runs of round 3d, although we held it at 90. By our rule they were repeated. They
  had 34, 40, 30 and 30 frames a second. No OpenGL build of any engine ever lost the 90 Hz, and in round 3 this build had not either. We do not know why it happened here.
- **Start times:** Vulkan without pacing took 19.4 s in two first starts and 13.4 to 14.0 in three later ones. Vulkan as it comes took 18.7 to 19.7 in four first starts and 14.0 in one later one.

- **The odd start of 7.2 seconds** in "Vulkan, default" without shadows belongs to one run for which Android reported a launch time of 0 ms. We do not trust that start; the other four took 18.6 to 22.1 seconds.
- **"Dig to the next frame"** starts just before the carve and stops when the frame after the one that drew the new mesh begins. It is a clock in the app, the same in every
  engine. It does not say when the light leaves the screen.
- **Our code, lines:** source and shaders, without generated files.
- **Frame pacing:** `display/window/frame_pacing/android/enable_frame_pacing` is on by default in Godot 4.8, with `swappy_mode` 2 (finds a rate by itself). In a trial run that does not count, the
  app's rate went to 20 and then 22.5 frames a second about 20 seconds after the start, and the screen to 60 Hz and back. The OpenGL build held 90 Hz in every run.

### Control runs, three runs each

Builds that are not a fair entry for their engine, made to answer one question each. The Godot, Flutter and three.js builds here draw all 2,000 flowers, except the second line, which has five runs.

| | Frames per second | Normal frame by day, ms | by night | 1 in 20 slower than | Worst frame | Dig |
|---|---|---|---|---|---|---|
| Godot with Defold's light, OpenGL, no shadows | 40 | 24 | 24 | 30 (30–31) | 53 (49–57) | 75 (74–79) |
| Godot with Defold's light, OpenGL, no shadows, flowers out of view skipped | 90 | 11 | 11 | 13 | 36 (30–39) | 55 (53–56) |
| Bevy, Vulkan, patched, shadows | 30 (29–30) | 41 | 25 (24–25) | 46 (45–48) | 126 (109–128) | 73 (72–74) |
| Bevy, Vulkan, patched, no shadows | 35 (34–36) | 31 | 24 (24–25) | 34 (34–35) | 81 (72–160) | 71 (69–75) |
| Flutter, Vulkan forced, profile build, shadows | 26 | 33 | 22 | 99 | 595 (585–618) | 57 (56–58) |
| Flutter, Vulkan forced, profile build, no shadows | 30 (29–30) | 22 | 22 | 78 (78–88) | 122 (99–165) | 54 (52–54) |
| three.js without the screen's pace, shadows | 25 (24–25) | 42 (42–43) | 31 | 76 (75–77) | 107 (104–108) | 76 (76–77) |
| three.js without the screen's pace, no shadows | 30 | 32 (31–33) | 32 (30–32) | 56 (52–57) | 81 (79–86) | 76 (76–78) |

- **Godot with Defold's light** (`godot/own_light.gd`): the same few lines of Lambert shader as in the Defold port, compared by eye with the Defold picture on a Mac. No shadows.
- **Bevy, Vulkan, patched:** `wgpu-hal` 30.0.2 with the change of [pull request 11397](https://github.com/gfx-rs/wgpu/pull/11397). The unpatched build
  panics at `wgpu-hal-30.0.2/src/vulkan/descriptor.rs:208` two to three seconds after the world is ready, on every start.
- **Flutter, Vulkan forced:** a profile build, because only that accepts the switch. The release build uses OpenGL ES on this phone. Its source
  (`android_context_dynamic_impeller.cc`) leaves Vulkan aside on MediaTek chips whose vendor software is older than API level 32, and this one is.
- **Bevy's clock, checked from outside:** Android writes into the log how many pictures a second an app hands over. For Bevy by day with shadows it says 25 to 31. The clock in the app says 37 ms, which is 27.
- **three.js without the screen's pace:** a loop that asks the graphics chip for one pixel after each frame, to get past the screen's steps. That question itself costs
  a lot, so the numbers are worse than with the normal loop. A failed experiment: it does not show how fast three.js could be.
- **Defold with Vulkan:** the engine asks Google's VkQuality list and takes OpenGL on this phone. We gave it an unreadable list, which makes it allow Vulkan. The app then closed at the start without a
  message, both times we tried, so it has no row. That is a forced path, not a fair test of Defold's Vulkan.

### What is still not equal between the ports

| | Defold | three.js | Bevy | Godot | Flutter |
|---|---|---|---|---|---|
| Material of the ground | our own short shader | `MeshLambertMaterial`, a simple matte one | `StandardMaterial`, matte (Burley, not Lambert) | `StandardMaterial3D`, set to Lambert | `PhysicallyBasedMaterial`, matte |
| Shadow area | box of ±25 m around the keeper | box of ±25 m around the keeper | the camera's view up to 50 m | up to 50 m from the camera | up to 50 m |
| Flowers, main builds | one object each | 96 `InstancedMesh` | one entity each | 96 `MultiMesh` | one instanced mesh, `cullInstances` |
| Shadow edge | one hard comparison | PCF | 2 × 2 in hardware | hard | 4 taps |
| Fog | linear, 35–170 m | linear, 30–120 m | linear, 35–140 m | exponential | exponential |
| Day and night drawn once before the clock starts | no | **yes** | no | no | no |
| Clock starts when the shaders are compiled | no | yes, see above | **yes** | no | no |
| Buffer it draws into | 1604 × 720 | 1603 × 719 | 1604 × 720 | 1604 × 720 | 1604 × 720 |
| Else | clock not monotonic: Lua has only the system clock; the lamp ball casts a small sun shadow | | on OpenGL: several flower draws instead of one, one empty extra shadow pass by day, one shader function replaced | sun energy lowered in the OpenGL shadow build, to match the picture | |

The languages differ too: Lua, TypeScript, Rust, GDScript and Dart. World building and digging measure our code in that language as much as the engine.

### Building the planet

Medians of the shadow builds, in seconds. **The clocks do not cover the same work,** so read this as rough sizes only.

| | Defold | three.js | Bevy | Godot | Flutter |
|---|---|---|---|---|---|
| Density grid | 1.8 | | 0.07 | 2.2 | 3.2 |
| Meshing | | | 0.09 | 5.1 | 0.3 |
| Flowers | | | not counted | not counted | 1.4 |
| Together | 4.6 | 1.5 | 0.2 | 7.3 | 4.9 |

Defold's and three.js's totals include the flowers. Launch to whole planet, in the first table, is the same clock for all.

## B. Ten minutes

From round 2: **one run each**, shadows on, and the phone was free to change its screen rate. No build was clearly slower at the end, but the battery warmed by 2 °C at most, so this is not a heat test. Defold had one slower minute (76 frames a second) and recovered. Battery temperature before and after; Android's thermal status stayed 0 (none) in all of them.

| | Normal frame, 1st minute, ms | 10th minute | slowest minute | 1 in 20 slower than, 1st minute | 10th minute | Battery, °C |
|---|---|---|---|---|---|---|
| Godot, OpenGL | 36.2 | 37.1 | 37.6 | 44.0 | 46.0 | 29 → 29 |
| Defold | 10.9 | 10.6 | 12.6 | 13.6 | 13.6 | 29 → 29 |
| Flutter | 43.5 | 44.0 | 44.9 | 116.8 | 116.2 | 28 → 28 |
| three.js | 33.3 | 33.3 | 33.3 | 36.5 | 40.3 | 28 → 28 |
| Bevy, OpenGL | 34.4 | 34.9 | 34.9 | 40.7 | 41.7 | 26 → 28 |

## C. What we corrected

The raw results of round 1 are in `results/phone/` and those of round 2 in `results/v2/`. Critical readings by AI agents, line by line through all five ports, and new runs changed this:

| We had written | What is true |
|---|---|
| Round 1: Defold has no shadows, and needs C++ for them | It has render targets and custom shaders. A shadow map took about 40 lines. Shadows cost it almost nothing here. |
| Round 1: Bevy draws nothing on this phone | It crashes on Vulkan because of a known bug and runs on OpenGL ES. |
| Round 1: Dig times of 39 to 135 ms, side by side | Five different clocks. Now one rule. |
| Round 1: three.js: half its memory is hidden | Now counted: the WebView's own process is in the table. |
| Round 1: Defold is 42 triangles short, reason unknown | Found: 42 triangles with no area, which its mesher skipped. They draw nothing. Now all ports end at 97,612. |
| Round 1: after one fix, OpenGL and Vulkan pictures in Godot look the same | Not quite: some light and sky colours differ. |
| Round 1: our game got faster with OpenGL, 42 to 25 ms | The two builds were not the same code. Measured again with one commit. |
| Round 2: three.js needs 33 ms for a normal frame, Bevy 35 | At a steady 90 Hz: 29 ms by day and 20 by night, and 37 and 19. Round 2 let the phone change its screen rate and mixed day and night in one median. |
| Round 2: three.js moves in whole steps of the screen, 22 or 33 ms | Not at a steady 90 Hz. |
| Round 2: a dig takes 68 ms in three.js and 97 in Bevy | 41 and 57. The rest was waiting for a slower screen. |
| Round 2: Vulkan is much slower than OpenGL in Godot | Most of that is its default frame pacing. Without it both draw 28 frames a second when all flowers are drawn. In the lighter scene OpenGL is ahead, 56 to 46. |
| Round 3: Defold draws at least twice as many frames as anyone else | Mostly because it skipped the flowers out of view. When all skip them, three.js comes close (83 to 89), and the screen's limit hides the rest. When all draw them, Defold leads 65 to 40. |
| Round 3: the short shader explains a part of the gap between Godot and Defold, not most of it | With the short shader and the flowers skipped, Godot reaches the limit of the screen, without shadows. |
| Round 3: with the short shader Godot starts in 7 seconds | Those were later starts, not the first after installing. On first starts it takes 11.4 to 12.2 s, against 13.5 to 15.6 with Godot's own material, so the shader saves 2 to 3 seconds. |
| Round 2: patched Bevy is faster on Vulkan than on OpenGL | Slower: 30 frames a second against 37. |

We also found that round 1 changed its scoring scale after the phone results (Defold's tools from 4 to 3, which put Godot first), and that 98 lines were cut from the
published Bevy phone logs (engine chatter) without saying so in the article.

### The score, and why it does not decide

[The scale](../SCORING_V2.md) was written down before the phone runs of round 2, when we already knew the numbers of round 1. The rows: phone results, size, 32-bit and iOS builds, tools, build
time, what is built in, maturity. With the builds that skip the flowers out of view (rounds 3, 3c and 3d):

| | Godot | Defold | three.js | Flutter | Bevy |
|---|---|---|---|---|---|
| Our weights, the rule as written | **84.0** | 76.5 | 75.5 | 63.7 | 53.2 |
| … if Defold's optional Vulkan is not held against it | 84.0 | **84.5** | 75.5 | 63.7 | 53.2 |
| … and without the two rows that nobody measured | 81.4 | **92.9** | 80.0 | 67.5 | 52.5 |
| First place in 100,000 random sets of weights, rule as written | 54 % | 15 % | 9 % | 0 % | 0 % |
| … if Defold's optional Vulkan is not held against it | 29 % | 40 % | 4 % | 0 % | 0 % |

*In the remaining draws, 22 to 27 in 100, the first two are within 2 points of 100, which we had said in advance is a tie.*

Our rule takes points away when "one renderer does not draw". Defold's Vulkan does not, but only because we forced it past the engine's own device check, so **the second row is the fairer one**. That sentence alone turns a clear lead for Godot into a tie. So do two rows that are our judgement: "what is built in", a list
of what our game needs, and "maturity". Your own weights: `python3 tools/score_v2.py phone=40 builtin=5`.

## D. Is it the same planet?

All ports share one integer noise function and check it against reference values. All end with 97,612 terrain triangles and 320,000 flower triangles. For Defold
every one of its triangles was compared with the three.js mesher: the largest difference in position is 0.00005 m. That comparison found one more thing the
count had hidden: half of Defold's quads were split along the other diagonal. For the other engines "the same planet" rests on the triangle count and the pictures.

## E. Building and tools

| | Godot | three.js | Bevy | Flutter | Defold |
|---|---|---|---|---|---|
| Licence | MIT | MIT (plus Capacitor MIT, TypeScript Apache-2.0) | MIT / Apache-2.0 | BSD (Flutter) + MIT (flutter_scene) | Defold licence: free, no royalties |
| Account needed | no | no | no | no | no |
| Toolchain on disk | 127 MB editor + 2.0 GB export templates for all platforms (about 435 MB of them for Android and iOS) | npm, 125 MB of `node_modules` (183 MB with Capacitor); Gradle 570 MB for Android | Rust; **11 GB `target/`** | Flutter SDK 3.4 GB; 250–550 MB `.dart_tool` per project | about 500 MB; **needs Java 25** |
| Desktop: one-line change to screen | live on next launch (no build); export 4.7 s | hot reload; build 1.6 s | 9 s rebuild | hot reload; release build 38 s | 4.9 s |
| Android: one-line change | 15.7 s | 93 s | 15 s | 163 s | 13–19 s |
| Android: clean build | 21.5 s | 215 s | 325 s without LTO; 381 s for the release build with fat LTO | 539 s | 13–19 s |
| iOS | Xcode project exports (signing not done) | `cap add ios` works | not attempted (needs another Rust target) | simulator build OK | unsigned .ipa, 1.8 MB, in 5 s |

**All build times were taken on a busy machine** (load 25–250), and not at the same moment. Read them as orders of
magnitude: seconds (Godot, Defold, Bevy incremental), a minute or two (three.js), several minutes (Flutter, Bevy
clean). Flutter's builds were at load 85–200 and Godot's at 100–250, so the gap between them is not explained by
load alone, but the exact ratio is not reliable.

## F. Engine by engine

### Godot 4.8 (GDScript, Mobile renderer)

What it gives:

- **The 3D basics out of the box:** shadows, a `WorkerThreadPool` for meshing, `MultiMesh` instancing and custom
  shaders.
- **Easy Android:** a 32-bit build with one checkbox, and a 20-second Android build.
- **No account, MIT licence:** nothing to sign in to, nothing to pay.
- **Built-in performance monitors** for GPU time, draw calls and memory. Few of the other engines exposed this
  much.
- **The rest of a game:** audio, UI, input, localisation, saving. Our real game uses all of them.

Against:

- **Bigger APKs:** 25.9 MB release for arm64, 51.4 MB with 32-bit included.
- **A slow start:** 9.4 s on the very first launch on the Mac, 15 s to the whole planet on the phone for the first start, 6.5 s later.
- **The heaviest on the emulator:** 265 MB PSS and 372 ms per dig (debug build).
- **GDScript is slow at tight loops.** A plain port of the noise took 4.8 s, and caching the noise lattice brought
  it to 0.24 s. In the real game we keep the hot paths in small, cache-friendly functions on worker threads.

### three.js (TypeScript, WebGL2, Capacitor)

What it gives:

- **The smallest app and the fastest loop:** a 1.3 MB release APK (5.1 MB debug) and hot reload on desktop.
- **Fast:** second only to Defold on the phone.
- **No native code,** so the same APK runs on 32-bit and 64-bit phones.

Against:

- **The phone's WebView is now your GPU driver.** On weak Android phones it is the least predictable layer, and
  the emulator's was Chrome 109. Its memory is in another process, so it is easy to under-count.
- **Turning a shadow on or off recompiles every shader.** It froze the game for 522 ms, so the demo keeps shadows
  on and dims the sun instead.
- **Everything around the renderer is yours to build:** audio, UI, saving.
- **Slow Android builds** because of Gradle and Capacitor: 93 s for a one-line change.

### Bevy 0.20 (Rust)

What it gives:

- **The fastest meshing by far:** a 12–14 ms world build on the task pool.
- **A modern renderer** with automatic batching: 2,000 flowers become one indirect draw.
- **Rust's safety** and strong performance.

Against:

- **A large library:** 172 MB as first built, 22.8 MB as the compressed release APK of round 2.
- **Slow and heavy builds:** a clean build takes 5 to 6 minutes and fills an 11 GB `target/` folder.
- **No reported draw-call count,** so we could not compare it on that measure.
- **A pre-1.0 API.** Shader imports changed, and our sway shader had to be written in WESL rather than WGSL.
- **Android packaging is less turnkey:** Bevy supports Android (GameActivity or NativeActivity), but our build
  went through the community tool cargo-apk, which refuses a release APK without a release keystore. iOS needs
  another Rust target and Xcode setup.

### Flutter 3.47 with flutter_scene 0.25 (Dart, Impeller and Flutter GPU)

What it gives:

- **A great UI layer and a language we already ship.** Our 2D game is Flutter.
- **Real 3D features:** isolates for meshing, instancing and cascaded shadows.

Against:

- **flutter_scene is pre-1.0** and Flutter GPU is **off by default** on every platform. It has to be enabled per
  platform (`EnableFlutterGPU`).
- **flutter_scene's shader bundle is about 29 MB uncompressed** and is part of every APK.
- **Vsync has no off switch,** so frame-time comparisons rely on Flutter's own timings.
- **Slow first setup and builds:** the first `flutter_scene:init` took 4 min 43 s, and a one-line Android change
  took over 2 minutes.

### Defold 1.14 (Lua)

What it gives:

- **The smallest native APK:** 7.8 MB release for arm64.
- **The fastest cold start:** 0.5 s on the emulator, and the lowest dig latency there (92 ms).
- **Tiny, fast builds:** 5–19 s.
- **A 1.8 MB unsigned iOS build** in 5 s.
- **32-bit Android** builds out of the box.

Against:

- **No ready-made shadows** (we wrote them, about 40 lines) **and no threads in Lua.** Threads need a native extension, which is built on Defold's cloud build
  server. On the emulator the single thread made the world build take 16 s.
- **Slow bit operations.** Defold replaces LuaJIT's `bit` library, and a hash loop alone ran **120 times slower** than in
  plain LuaJIT, and filling the whole planet about 40 times slower, until we cached the hashes. (On iOS and in our
  Android build LuaJIT runs without the JIT at all.)
- **The build tool needs Java 25.**
- **3D is clearly the second citizen** next to its strong 2D side.

### Unity 6 and Unreal Engine 5 (desk research only)

Unity's free licence is activated by signing in, and Epic's download page asks for an Epic account. We set ourselves a rule not to create
accounts, so neither was built. The full notes, with every source and how reliable it is, are in
[`research/desk_research.md`](../research/desk_research.md).

**Unity 6:**

- **Cost:** free under USD 200K of revenue a year; Pro from USD 2,310 per seat a year above that
  ([pricing](https://unity.com/products/pricing-updates)).
- **Account and online check:** Personal activates by signing in to Unity Hub and must go online about every 30
  days ([activation](https://docs.unity3d.com/Manual/LicenseActivationMethods.html)).
- **Android:** still lists 32-bit ARMv7 as supported; minimum API 23–26 depending on the 6.x line
  ([6.3 requirements](https://docs.unity.com/en-us/engine/6000.3/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements)).
- **Voxel meshes:** writable `MeshData` can be filled from Burst jobs, a strong fit for chunk meshing
  ([AllocateWritableMeshData](https://docs.unity.com/en-us/engine/6000.3/script-reference/unityengine/mesh/allocatewritablemeshdata)).
- **App size:** an empty APK is about 14–37 MB, from community reports only
  ([one experiment](https://dev.to/hanostudio/what-actually-makes-a-unity-build-so-large-3jh4),
  [forum](https://discussions.unity.com/t/libil2cpp-so-is-too-big/1603857)).

**Unreal Engine 5:**

- **Cost:** 5% royalty above USD 1M of lifetime revenue ([licence](https://www.unrealengine.com/license)). Epic's
  own pages were not reachable by our research tool and the EULA changed in December 2026, so re-read the
  [EULA change log](https://www.unrealengine.com/en-US/eula-change-log/unreal) yourself.
- **Android:** needs a 64-bit Arm CPU
  ([Android quick start](https://dev.epicgames.com/documentation/en-us/unreal-engine/android-quick-start)), which
  rules out our 32-bit target outright.
- **App size:** an empty UE5 APK of 400 MB or more, from forum reports
  ([forum](https://forums.unrealengine.com/t/huge-apk-file-size-for-just-a-widget-in-an-empty-world/1164440),
  low reliability).

## G. Traps we hit, by engine

Each of these cost us real time and is easy to search for. Full logs are in every engine's `NOTES.md`.

| Engine | What you see | Why, and what to do |
|---|---|---|
| Godot | "Could not find type" when you run a fresh checkout from the command line | The class cache is written by the editor. Run `godot --headless --path . --import` once. |
| Godot | Noise over 2.1 M points takes 4.8 s | GDScript function calls. Hash the lattice corners once and only interpolate per point: 0.24 s. |
| Godot, OpenGL | A full-screen quad vanishes after the switch from Vulkan | OpenGL's depth starts at −1, Vulkan's at 0 and reversed. Use `CLIP_SPACE_FAR` in the vertex shader. |
| Godot, Vulkan on Android | Around 20 frames a second although vsync is off, and the screen drops to 60 Hz | Frame pacing (Swappy) is on by default. Try `display/window/frame_pacing/android/enable_frame_pacing=false`, or OpenGL. |
| three.js, Godot, flutter_scene | Thousands of instanced plants are slow, although few are in view | `InstancedMesh` and `MultiMesh` are drawn whole if any part is in view. Give each patch of ground its own group. In flutter_scene set `cullInstances: true`. |
| Any engine | The same app is a third faster on another day | The phone changes its screen rate by itself. Log it before and after every run, or hold it for the test. |
| Godot | `MEMORY_STATIC` reads 0 | It is only filled in debug builds. Read the process RSS instead. |
| three.js | A 522 ms freeze at dusk | Toggling `castShadow` changes the shader key and recompiles every material. Keep it on and lower the light's intensity. |
| Capacitor 9 | `invalid source release: 21` | It wants JDK 21. Install it, or force Java 17 in `build.gradle`; that compiled without other changes. |
| Bevy 0.20 | A plain `.wgsl` file cannot import Bevy's mesh functions | Shaders are WESL now. Rename the file to `.wesl` and use `import bevy_pbr::render::{...}`. |
| Bevy | A 172 MB APK | An unstripped library. LTO, strip and a compressed library in the APK bring it to 23 MB. |
| Bevy on Mali chips | `panicked at … wgpu-hal-30.0.2/src/vulkan/descriptor.rs:208` a few seconds after the start | [wgpu issue 10263](https://github.com/gfx-rs/wgpu/issues/10263). Use the OpenGL ES backend, or the open pull request 11397. |
| three.js in a WebView | A blank page; the log says `Unable to launch app … SandboxedProcessService0 … process is bad` | On our phone (a Motorola with a MediaTek chip) this follows `am force-stop` while the app is in front: the log has `DuraSpeed: Set to suppress restart`. In a test script, send the app to the background first, then stop it. |
| Capacitor | The status bar comes back although you hid it | The SystemBars plugin shows it after `onCreate`. Set `"SystemBars": {"hidden": true}` and hide the bars again in `onWindowFocusChanged`. |
| Defold | The number of triangles is right and the ground still looks different | Quads split along the other diagonal. Compare the triangles, not the count. |
| Defold | Nothing in the log of a release build | `project.write_log_file = 2`, or write your own file. |
| Flutter | The first `dart run flutter_scene:init` looks hung for minutes | It is compiling all shaders without printing anything. Wait. |
| Flutter (macOS) | One frame, then nothing, no error | The binary was started directly and its window is in the background. Start it with `open`. |
| Defold | Noise takes 1,349 ms in the engine, 48 ms in plain LuaJIT | Defold's `bit` is its own C module, so the JIT cannot compile those calls. Cache the hashes: 33 ms. |
| Defold | The release build hangs without a message | `profiler` is nil in release and `print` is silent. Wrap `update()` in `pcall` and write the error to a file. |

