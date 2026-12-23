# three.js entry: notes

Date of work: 2026-12-20, 11:31 to 12:10 CET (about 40 min wall time for one agent, including all builds and
benches). Machine: MacBookPro18,2, Apple M1 Max (10 cores), 64 GB, macOS 26.6.2.

## Stack

| piece | version | licence |
|---|---|---|
| three.js (npm `three`) | 0.187.0 (r187) | MIT |
| Vite | 8.4.4 (Rolldown bundler) | MIT |
| TypeScript | 7.1.2 | Apache-2.0 |
| Capacitor (core, cli, android, ios, app plugin) | 9.2.0 (app plugin 9.0.2) | MIT |
| Playwright (bench driver only) | 1.66.1 | Apache-2.0 |
| Node / npm | 26.14.0 / 11.21.3 | MIT / Artistic-2.0 |
| Browser for the desktop bench | Google Chrome 159.0.8154.108 (already installed) | free |

Renderer: `WebGLRenderer` = WebGL2 (on macOS Chrome it goes through ANGLE on Metal). WebGPU would be an option:
three.js ships `WebGPURenderer` (`three/webgpu`, with TSL node materials and a WebGL2 fallback). It was not used here,
because `onBeforeCompile` (used for the flower sway) does not exist there (you write TSL nodes instead), and because
WebGPU on Android WebView is only on recent Chrome WebViews on Android 12+ with supported GPUs; our 32-bit moto e15
class phone would fall back to WebGL2 anyway.

## What was built (SPEC.md, all of it)

- `src/noise.ts`: port of common/noise.md (`Math.imul` for the wrapped multiplies).
- `src/mesher.worker.ts`: Web Worker that builds density slabs and surface-nets meshes (one vertex per crossed cell,
  quads across crossed edges, flat-shaded unshared triangles, colour by radius). Results are transferred typed arrays.
- `src/world.ts`: the 128^3 density grid on the main thread, a pool of 8 workers (hardwareConcurrency - 1, max 8),
  a job queue (digs go to the front, superseded versions are dropped), digging, trilinear density sampling.
- `src/flowers.ts`: 2,000 flowers, one `InstancedMesh` (1 draw call), 188 triangles each (stem 36, centre 80,
  6 petals x 12), per-instance tint and phase as `InstancedBufferAttribute`s, sway in the vertex shader through
  `onBeforeCompile` on `MeshLambertMaterial`.
- `src/main.ts`: keeper (cone, head, lantern + `PointLight` range 6), third-person camera, sun turning round Z every
  60 s with a 2048^2 PCF shadow map, ambient, fog, sky gradient shader (day and night colours), DOM HUD, Dig button,
  the bench and its JSON.
- `bench.sh`, `tools/bench.mjs`: 60 s desktop bench (see below). `tools/shots.mjs`: screenshots for the article.
- `build_android.sh`: Capacitor Android debug APK into `out/`.
- `tools/check_vectors.ts`: the noise check.

Choices where SPEC.md leaves room (other entries may differ):
- Keeper path: it walks the great circle in the XY plane (angle = arc / 50 m), arriving at the top (0, 50, 0) at
  t = 20 s (so it starts 60 m before it), stands still from 20 to 35 s without re-snapping (otherwise it would fall into
  the tunnel), then walks on towards +X. Snap: march from r = 58 m down along -up in 0.1 m steps until density > 0.
- "Above the horizon" for day/night = sun direction dot the keeper's up. Day/night blend is a smoothstep over
  elevation -0.15..0.15.
- Flowers are placed from the density grid (trilinear) by marching inward from r = 60 m in 0.1 m steps.
- Initial chunks: those whose padded 18^3 block has a sign change: **209** chunks (SPEC estimated "about 300").
- Pixel ratio: `window.devicePixelRatio` (native resolution on phones); `?dpr=1` overrides it.
- Materials are `MeshLambertMaterial` (per-vertex lighting, cheap on phones), no tone mapping, sRGB output.

## Noise check

`node tools/check_vectors.ts` matches all 6 lines of common/vectors.txt (largest difference 3.6e-10, limit 1e-6):
hash(0,0,0,1), hash(1,2,3,1), hash(-5,7,-11,7), fbm(10.5,20.25,-3.75), density(0,50,0), density(12,-30,25).
Note: the grid itself stores Float32, so grid values carry about 1e-6 relative rounding.

## Desktop bench results (Chrome, 1280x720, DPR 1, MSAA off)

`./bench.sh` builds, serves `dist/` locally, starts the installed Google Chrome **headed** (real GPU; headless
Chromium can fall back to software GL) through Playwright, waits for the in-page 60 s bench, samples the RSS of
Chrome's whole process tree every 0.5 s, and writes `../results/threejs-macos-chrome.json`. Per-frame times are the
deltas between `requestAnimationFrame` timestamps. In a browser rAF is locked to the display (120 Hz here,
ProMotion) unless Chrome is started with `--disable-gpu-vsync --disable-frame-rate-limit`; the main result uses those
flags (SPEC: vsync off). `./bench.sh vsync` writes `threejs-macos-chrome-vsync.json`.

Three vsync-off runs (the results file is run 3) and one vsync-on run:

| run | frames (58 s) | avg fps | frame ms p50 / p95 / p99 / max | rAF-callback CPU ms p50 / p99 | startup ms | world mesh ms | density ms | dig avg / max ms (frames) | RSS peak / end MB |
|---|---|---|---|---|---|---|---|---|---|
| novsync 1 | 37,812 | 652 | 2.23 / 3.00 / 3.20 / 17.5 | 2.90 / 5.23 | 331 | 133 | 154 | 4.20 / 8.73 (2.20) | 837 / 704 |
| novsync 2 | 37,199 | 641 | 2.20 / 3.04 / 3.36 / 11.9 | 2.92 / 5.40 | 292 | 130 | 120 | 3.93 / 6.19 (2.05) | 853 / 722 |
| novsync 3 | 37,652 | 649 | 2.16 / 3.01 / 3.24 / 21.3 | 2.90 / 5.21 | 256 | 123 | 131 | 4.01 / 6.18 (2.08) | 843 / 732 |
| vsync on | 6,961 | 120 | 8.32 / 10.18 / 10.33 / 10.38 | 0.51 / 1.31 | 231 | 109 | 114 | 8.36 / 10.49 (2.00) | 806 / 682 |

How to read them:
- With vsync off the rAF deltas are bimodal (about 0.5 ms and about 3 ms alternating), so p50 says little; the
  average (about 645 fps, 1.55 ms a frame) is the honest throughput figure. With vsync on, the frame callback costs
  0.51 ms of CPU (p50); uncapped, the callback grows to 2.9 ms because WebGL calls block on a full GPU queue. So the
  scene is GPU-bound at roughly 1.5 ms per frame on an M1 Max, CPU about 0.5 ms.
- Draw calls: 116 at most per frame (`renderer.info.render.calls`, includes the shadow-map pass), 87-104 typical.
- Triangles: terrain 97,612 at the end (after the tunnel), flowers 376,000 (2,000 x 188), keeper 516.
- startup_ms = `performance.now()` after the first `render()` call returns (navigation start of the page, includes
  shader compilation). Marks in run 3: module start 40 ms, density done 225 ms, first rAF 250 ms, first render done
  256 ms. Browser launch to first frame: 1.0-1.4 s; the very first run of the session (cold caches) took 1,125 ms
  to first frame and 584 ms to mesh the world.
- world_mesh_ms: start of meshing to the last of the 209 initial chunks in the scene (8 workers). Density
  (2.1 M points) is built in the same 8 workers first: 114-154 ms.
- Dig latency: dig call to the end of the first `render()` that contains every re-meshed chunk. 2.0-2.2 frames;
  each dig touched 1-8 chunks.
- Memory: `mem_mb` is the RSS sum of the whole Chrome process tree (browser + GPU + renderer + utilities: 700-850 MB;
  much of it is Chrome itself, an empty tab is already several hundred MB). `mem_mb_js_heap` is
  `performance.memory.usedJSHeapSize` (2.9 MB: the typed arrays live outside the JS heap and are not counted).
  `mem_mb_uasm_end` is `performance.measureUserAgentSpecificMemory()` (page made cross-origin isolated for it): 38 MB.
  None of these is comparable to a native engine's process RSS one-to-one; the article should say so.
- Meshing off the main thread: yes (Web Workers). Shadows: yes (directional, 2048^2 PCF; flowers receive but do not
  cast, because the sway is in the vertex shader and casting would need a matching depth material).

Screenshots: `out/screenshot-macos-chrome*.png` (end of the bench), `out/shot-t4.png`, `t16` (night), `t30` (tunnel
at night), `t37`, `t47`. Per-frame dumps: `out/frames-macos-chrome*.json`. Per-run JSONs: `out/run*-novsync.json`.

## Developer metrics

**Toolchain install**: the engine is an npm package. `npm install` of three + vite + typescript + @types/three +
playwright: 33 s, 125 MB of node_modules; with Capacitor (android, ios, cli, app) 183 MB in all (three itself 23 MB,
TypeScript 7 native compiler 36 MB, Rolldown 21 MB, Playwright 20 MB). Node via Homebrew: 77 MB (already installed).
No browser download: the bench drives the installed Google Chrome (`channel: 'chrome'`), so
`npx playwright install chromium` was not needed. Android side: the first Gradle run downloaded the Gradle 9.8.2
distribution (570 MB in ~/.gradle) plus AGP 9.4.1 and AndroidX artifacts (part of the 180 s first attempt).
No Android SDK packages were installed (SDK checked afterwards: unchanged). Android SDK and JDK not counted (already
on the machine).

**Lines of code written** (`wc -l`, no generated files): 891 in all. Game: 661 (main.ts 252, world.ts 163,
mesher.worker.ts 114, flowers.ts 81, noise.ts 37, constants.ts 14). Bench and tooling: 137 (bench.mjs 93,
check_vectors.ts 22, shots.mjs 22). Config and scripts: 93 (index.html, vite/ts/capacitor config, bench.sh,
build_android.sh). The generated `android/` and `ios/` projects were not edited by hand (build_android.sh appends one
Gradle block, see problems).

**Build times** (M1 Max):
- Desktop (tsc --noEmit + vite build): cold 1.8 s (Vite bundles in 0.5 s), incremental after a one-line change 1.6 s.
  There is no build at all during development (`npm run dev`, hot reload).
- Android debug APK (`build_android.sh`: web build + cap sync + gradle assembleDebug, no Gradle daemon kept):
  first successful build 215 s (Gradle distribution and Maven deps were already fetched by the failed first attempt,
  which took 180 s); incremental after a one-line change 93 s (Gradle without a warm daemon dominates; the web part
  is 2 s). Release (`assembleRelease`, R8 on, unsigned) after that: 392 s (lint-vital and R8).

**APK size**: debug 4.93-5.10 MB (`out/lantern-threejs-debug.apk`), release unsigned 1.26 MB
(`out/lantern-threejs-release-unsigned.apk`, could not be signed: no keys by rule). The game's JS is 557 KB
(140 KB gzip) of which three.js is most. The APK contains **no native libraries** (`.so`): rendering is done by the
system WebView, so one APK installs on arm64-v8a, **armeabi-v7a** (32-bit, e.g. moto e15), x86 and x86_64 alike. On a
32-bit phone the WebView is the 32-bit Chrome build; its WebGL2 and module-worker support decides, not the APK.
minSdk 26 (Android 8.0), target/compile SDK 37 (Capacitor 9 defaults).

**iOS**: `npm i @capacitor/ios && npx cap add ios` worked in 1 s (Xcode 27.2 present; Capacitor 9 uses Swift Package
Manager, so no CocoaPods step). An `ios/` Xcode project was generated (932 KB). Not built: building would fetch
Capacitor's Swift package from GitHub and there is no signing by rule. In principle a WKWebView app runs the same
code (WebGL2 since iOS 15).

**Licence and cost** (checked 2026-12-20 from each package's `package.json`/LICENSE as installed from npm):
three.js MIT (https://github.com/mrdoob/three.js/blob/dev/LICENSE), Capacitor MIT
(https://github.com/ionic-team/capacitor/blob/main/LICENSE), Vite MIT. No royalties, no splash screen, no seat fees.

## Problems log (honest)

1. **Bench driver** (1 min): `browser.process()` does not exist on a Playwright `Browser` from `launch()`. Fix:
   `chromium.launchServer()` (has `process()`), then `chromium.connect()`. Needed for the process-tree RSS.
2. **522 ms hitch at dusk** (10 min to find with the per-frame dump): I set `sun.castShadow = false` at night. In
   three.js the number of shadow-casting lights is part of every shader's program key, so toggling it recompiles all
   materials on the main thread. Fix: keep `castShadow` on, only lower the intensity. A trap worth a line in the
   article: in three.js, changing light/shadow configuration at runtime costs a shader recompile.
3. **FIRST_FRAME measured too early** (5 min): first logged at the start of the first rAF callback, before
   `render()` compiled the shaders. Moved after the first `render()`.
4. **tsc failed on the node check script** (1 min): `node:fs` types missing. Fix: the check script is outside the
   tsconfig `include` (Node 26 runs TypeScript directly by type stripping).
5. **Capacitor 9 needs Java 21** (10 min): `invalid source release: 21` in `:capacitor-android:compileDebugJavaWithJavac`.
   The machine has JDK 17 (plus 16, 19, and Android Studio's JRE 11), no JDK 21, and nothing new was to be
   downloaded. Fix: `build_android.sh` appends a `subprojects { afterEvaluate { ... VERSION_17 } }` block to
   `android/build.gradle`. Capacitor's Java code compiles at level 17 without changes. With JDK 21 installed this
   workaround is not needed. (Older Capacitor 6 would also have worked with Java 17.)
6. Uncapped frame timing in a browser is not like a native engine's delta: rAF deltas alternate between about 0.5 and
   about 3 ms. I added the CPU time of the rAF callback and the average fps to the JSON to make it readable.

Attempts: the first frame rendered on the first run (attempt 1 failed in the bench driver before the page opened,
attempt 2 ran the whole 60 s bench and produced a valid JSON). Then 1 fix run (shadow hitch), 3 measured vsync-off
runs + 1 vsync-on run. Android: 2 attempts (Java 21 failure, then success).

## What I could not do or measure

- No phone or emulator runs (by rule): Android frame times, startup, memory and dig latency are not measured. The APK
  is ready for the coordinator: it runs the same 60 s bench, prints `FIRST_FRAME <ms>` and
  `BENCH_RESULT {json}` to the console (visible in logcat with the tag `Capacitor/Console`), then exits by itself
  (`App.exitApp()`). On Android, `startup_ms` is from the WebView page's navigation start, not process start; for
  process start use `adb shell am start -W` or logcat timestamps. `mem_mb` from the page is the JS heap only; use
  `dumpsys meminfo` for the process RSS (the WebView renderer and GPU run in separate processes).
- The APK could not be signed for release (no keys by rule); its size is the unsigned size.
- iOS was not built.
- Startup "process start to first frame" is not measurable from inside a page; the bench reports page navigation to
  first frame and browser launch to first frame.
- VSync off in Chrome works only through command-line flags; a normal user's browser is always vsync-locked.
- MSAA is off (`antialias: false`); the shadow map is PCF, not soft.

# Round 2 (SPEC_V2, 21 December 2026)

Only `threejs/` was touched. Everything below was checked on the Mac in Chrome 159 (ANGLE on Metal, M1 Max, 120 Hz screen); nothing was
run on a phone or an emulator, so no Android number exists yet. The Mac was busy with other sessions' builds during some runs (the
uncapped run was started behind a queue of heavy jobs), so the desktop numbers are a smoke test, not a benchmark.

## What changed against round 1

- **Sun**: `a = 2*pi*t/60`, direction to the sun `(-sin a, cos a, 0)` (round 1 used `+sin`, the sun went the other way). Day is
  `dot(sun, keeper up) > 0.001`. By day `sun.visible = true` (light plus its 2048^2 shadow pass), by night `sun.visible = false`: the light
  leaves the scene and three.js runs no shadow pass at all. Sky and ambient still fade with a smoothstep of the elevation; sun intensity
  fades from 0 at the horizon, so the switch does not pop.
- **The recompile trap of round 1** (522 ms hitch at dusk when `castShadow` was toggled): switching the light on and off also changes
  the shader program of every lit material. Now both configurations are rendered once while the world is being declared ready (sun on,
  off, on, then `gl.finish()`), so the dusk and dawn switches are program-cache hits. Desktop check: max frame time of the whole minute
  10.8 ms at 120 Hz, no hitch at dusk (night begins about 17.5 s). That warm-up cost is before `STUDY_WORLD_READY`, outside the timed
  minute; other engines compile shaders at load as well, but I did not check whether they do both light states.
- **Shadows**: one directional light, 2048 x 2048, box +-25 m around the keeper, `PCFShadowMap` (three.js' simplest filter), terrain and
  keeper cast and receive, flowers receive only, the lantern casts none. `noshadows` APK: `renderer.shadowMap.enabled = false` and no
  `castShadow`, selected at compile time (`STUDY_SHADOWS=0`, `define __SHADOWS__` in `vite.config.ts`); same light on/off logic.
- **Material**: `MeshLambertMaterial` everywhere (matte diffuse, per-vertex lighting), no tone mapping, no MSAA, no post effects.
- **Flowers**: now exactly the mesh of `godot/flowers.gd` at scale 1.0 (`src/flowers.ts` is a line-by-line port of `_make_mesh`):
  stem 6 sides x 5 segments x 2 = 60, two 6-triangle leaves = 12, an 8-sided bicone = 16, six petals x 12-triangle fans = 72.
  **Counted: 160 triangles. The spec number (160) is right; round 1 had 188.** Unshared vertices, flat normals, the same part colours
  (#3E7D3A stem and leaves, #F7D154 centre), the Godot tint list (#F2C14E #E86A92 #9B7BE0 #F5F1E8), the Godot placement
  (`Basis(side, up, fwd)`, surface radius by marching out from r = 40 m in 0.1 m steps), 2,000 instances, one draw call, sway
  `0.05 * y * sin(2 t + phase)` in the vertex shader, double sided. The Godot winding is clockwise, three.js wants counter-clockwise, so
  each triangle is written `a, c, b` with the Godot normal.
- **Triangles at the end of second 60**: terrain **97,612** (same as `godot-macos.json`; bevy and defold report 96,476, which is not mine
  to fix), flowers 320,000 (2,000 x 160), keeper 516 (cone 12 sides, two spheres; Godot's `triangles_total` counts terrain only).
  The JSON has them as `triangles`, `triangles_flowers`, `triangles_keeper`. Initial chunks: 209 padded blocks with a sign change
  (Godot says 190; not every one produces triangles).
- **Keeper and camera** nudged to the Godot port: head at y = 1.0, lantern at (0.35, 0.6, -0.15), camera looks at y = 1.0 above the feet.
- **Frame time**: `performance.now()` taken at the first line of the frame callback; frame time is the difference between two
  successive starts. The `requestAnimationFrame` timestamp is not used (it is snapped to the vsync). Minute 1 leaves out scene seconds
  0..2. Percentiles `p50 p95 p99 max` for all, day, night and the digging window (scene 20..36 s).
- **Dig timer**: digs at scene time `20 + 0.25 k` for k = 0..59, from the scene clock (not wall clock), carve centres on the line
  (0,50,0) to (0,20,12). Latency clock starts immediately before the carve (carving is inside it) and stops at the START of the first
  frame after the frame that drew all re-meshed chunks; `avg_frames` is the number of frame starts from the dig to that stop (2 is the
  minimum: the mesh comes from a worker, so it cannot be drawn in the frame of the dig).
- **World ready / clock**: nothing is drawn until every initial chunk has its mesh; then both light states are compiled, and the first
  real frame prints `STUDY_WORLD_READY` and starts the scene clock. `STUDY_T 6`, `STUDY_T 28`, `STUDY_T 50` in minute 1.
- **Loop**: after second 60 a result is printed and the scene clock returns to 0; it never quits. (`App.exitApp()` is gone.) On the
  second pass the carve changes nothing and the re-meshes still happen. Not checked: with the tunnel already in the planet the keeper
  stands in the crater at the top on pass 2 (its snap finds the crater floor); I did not run a second minute.
- **Output**: one `STUDY_RESULT <minute> <part>/<parts> <text>` group per minute, text cut in 700 character pieces (every line well below
  900), `STUDY_ERROR` lines for `error`, `unhandledrejection` and worker errors. Fields as SPEC_V2 plus `variant`, `work_ms`, `gpu_ms`,
  `gpu_timer`, `triangles_*`, `fps_avg`, `draw_calls_max`, `dpr`, `loop`, `renderer`.
- **Render target**: pixel ratio = `devicePixelRatio` (native pixels, scale 1.0), canvas = the whole window; `size` in the JSON and the
  `STUDY_WORLD_READY` line is `gl.drawingBufferWidth x Height`. `MainActivity` hides the system bars (immersive) and lets the page run
  into a camera cut-out; Capacitor's `SystemBars.insetsHandling` is `disable`, so the WebView takes no inset margins. Not tested on a
  device: if a phone still shows bars or margins, the size line will show it.

## Extra numbers: work_ms and gpu_ms (why)

On the moto e15 the page drew at exactly 30 fps, half of the 60 Hz screen, because a frame missed 16.7 ms: the compositor then waits for
the next vsync. That says "more than 16.7 ms" and nothing more. So every minute also reports:

- `work_ms`: main-thread time of one frame callback (`performance.now()` at the start to after the draw calls were issued and the
  bookkeeping finished). In the `rAF` builds this is CPU time to issue WebGL commands; the GPU works afterwards, so this does NOT
  include the GPU. Same four percentile groups.
- `gpu_ms`: GPU time of `renderer.render()` (shadow pass included) from `EXT_disjoint_timer_query_webgl2`, if the WebView exposes it. The
  JSON says whether it did: `gpu_timer.available` (true or false), number of `samples`, `disjoint` events (those samples are thrown
  away), `dropped` (queries not issued because 12 were still pending). `gpu_ms` is `null` when the extension is missing. It times only
  the draw work, not compositing or the swap, and the driver's clock on a Mali may be coarse. In Chrome on the Mac it is available
  (7,201 samples in a minute, 0 disjoint).
- Mac, 120 Hz, shadows build, 1 minute: frame p50 8.3 ms (the screen), `work_ms` p50 0.4 / p99 0.8, `gpu_ms` p50 1.01 by day vs 0.72 by
  night (the shadow pass and the sun cost about 0.3 ms, visible in the split), dig latency 16.7 ms = 2 frames, 6,960 frames.

## The uncapped variant (`threejs-webgl2-uncapped-*.apk`, JSON `variant: "uncapped"`)

What it does: no `requestAnimationFrame`. The frame loop is `MessageChannel` (`port2.postMessage` from the end of one frame to the
`onmessage` of the next), and every frame ends with `gl.readPixels(0, 0, 1, 1, ...)` on the default framebuffer, which does not return
until the GPU has finished that frame's commands. I used the 1-pixel `readPixels` and not `fenceSync`/`clientWaitSync`: WebGL2 only
allows a wait time of 0 for `clientWaitSync`, so a fence has to be polled across tasks, which is more code and adds a hop of
latency; `readPixels` blocks cleanly. Frame time = start-to-start with `performance.now()`, so it is the true cost of one frame
(CPU issue plus GPU plus the sync), not the screen's pace. Everything else (scene, dig schedule, output) is identical.
Mac check (Chrome, uncapped-noshadows, machine busy): 35,068 frames in a minute, frame p50 1.6 / p99 2.8 ms (about 600 fps), `work_ms`
p50 1.5, `gpu_ms` p50 0.55; the sync makes `work_ms` equal the frame time by construction.

Flaws, all of them:
- It measures one frame's latency (CPU issue, then GPU, one after the other), not the pipelined throughput a normal frame has: with
  `rAF` the CPU records the next frame while the GPU draws the last, so the real capped cost can be below this number (Mac: 1.6 ms
  uncapped against 0.55 ms of GPU time).
- It forces the GPU to finish every frame; on a tiled mobile GPU (Mali) that means one full tile pass per frame with nothing overlapped.
- The picture on the screen is still composited at the screen's pace; frames beyond the first per vsync are never shown. Whether the
  WebView composites the canvas at all while the main thread is this busy was not tested on a device.
- It runs the main thread and GPU at 100 percent, which on a phone heats it and lowers clocks sooner than a game waiting for vsync.
  The later minutes may be slower than the first for that reason; compare minutes.
- The 8 mesher workers share the CPU with the busy main thread, so dig latency in ms is not comparable to the capped build.
- `readPixels` on the default framebuffer relies on the WebView not having swapped it yet; in a task that renders and reads, this is
  what Chrome does, but I could not check it on Android WebView.
- The `MessageChannel` hop costs a few microseconds; Chrome does not clamp it like nested `setTimeout`. Not measured separately.

## Builds (`build_v2.sh`)

`./build_v2.sh [variant ...]` (default: all four) builds, per variant: `npm run build` with `STUDY_SHADOWS` / `STUDY_UNCAPPED`, `cap sync`,
`gradlew assembleRelease` through `heavy.sh` (R8 on, lint-vital off), copies to `out/v2/`, then `apksigner verify` and a check that
the manifest has no `debuggable`.
- Four release APKs (`*.apk` is in `.gitignore`, so they are on disk only): `out/v2/threejs-webgl2-shadows.apk` 1,257,917 bytes,
  `-noshadows.apk` 1,257,921, `threejs-webgl2-uncapped-shadows.apk` 1,258,013, `-uncapped-noshadows.apk` 1,258,013 (about 1.2 MB each; the shadow
  code is in three.js either way, so the switch changes the size by a few bytes). `apksigner verify` passes on all four, no
  `application-debuggable` in any manifest, and the bundled JS of each carries its own switches (`shadowMap.enabled` true or false,
  the `readPixels(0,0,1,1` call only in the two uncapped ones). Same application id in all four: installing one replaces another.
- **Signed with Android's ordinary public debug key** (`~/.android/debug.keystore`, alias `androiddebugkey`, public password
  `android`; certificate `CN=Android Debug`), nothing else. `build_v2.sh` appends a signing block to `android/app/build.gradle`.
- Not debuggable; `webContentsDebuggingEnabled: false` in `capacitor.config.json`.
- **console.log in release**: Capacitor writes the page's `console.log` to logcat only when its logging is on, and its default
  (`loggingBehavior: "debug"`) turns it off in a non-debuggable build. `capacitor.config.json` now has `"loggingBehavior": "production"`
  (checked in `CapConfig.java` and `Logger.shouldLog()`; the copied `assets/capacitor.config.json` inside the APK shows it). Tag:
  `Capacitor/Console`, each line is `File: ... - Line N - Msg: STUDY_...`. I could not read a real logcat (no device), so this is
  verified from the source and from the APK contents, not from a run.
- No native libraries in the APK (checked with `unzip -l`): the WebView renders, so one APK installs on arm64-v8a, armeabi-v7a, x86,
  x86_64. There is no separate `threejs-arm64.apk`. minSdk 26.
- WebGL2 only. WebGPU not used (as in round 1: `onBeforeCompile` for the sway does not exist in `WebGPURenderer`, and a 32-bit phone
  would not have it).

## Desktop check (`tools/run_v2.mjs`)

`node tools/run_v2.mjs <distDir> <outPrefix> [shots]` serves a Vite build (`STUDY_OUT=<dir> npx vite build`), opens it in headed Chrome at
1280x720, joins the minute-1 `STUDY_RESULT` parts and writes the JSON; nothing else runs during the timed minute. With `shots` it is a
separate run that takes screenshots at `STUDY_T 6`, `28`, `50`. Results: `out/v2/check/chrome-shadows.json`,
`chrome-uncapped-noshadows.json`, `chrome-shadows-t6.png`, `-t28.png`, `-t50.png`. The pictures show day (blue sky, green planet, the
keeper's lantern glow), night (dark blue sky, dark ground, lantern lit, the tunnel crater visible) and day again, as the spec's 60 %
day asks. The old `bench.sh` / `tools/bench.mjs` are for the round-1 JSON and were left as they are.

## Round 2 problems log

1. Two frame loops at once (found in the first Chrome run: 5,154 fps and 300,000 dropped GPU queries): the loading branch and the
   frame wrapper both re-armed `requestAnimationFrame`, so the number of chains doubled each frame. Fixed: only `tick()` schedules.
2. `build_v2.sh` stopped after the first APK: `grep -c` returns 1 when it counts 0 `.so` files, and `set -e` with `pipefail` took it as an
   error. Fixed with `|| true`. The first APK was built before that; the others in a second run.
3. Build times are mostly queue time: `heavy.sh` had 30 to 45 jobs waiting for 6 slots; one variant sat about 40 minutes before its first command ran. Gradle itself (no daemon, R8) took 7 min 55 s for the first release build (cold caches) and 1 min 17 s to 2 min 31 s for the next ones.

## Not done, not known

- No phone, no emulator, no adb: no Android frame time, no check that the immersive mode, the timer-query extension or the logging
  work in the moto e15's WebView (32-bit Chrome WebView version unknown).
- Second pass of the scene (minute 2 and later) was not run in Chrome.
- Memory: only the JS heap (`mem_js_heap_mb`); process memory has to come from the outside script.
- Draw calls: 120 at most with shadows, 59 without (the shadow pass draws the terrain chunks and the keeper a second time).
