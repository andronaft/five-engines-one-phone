# Defold: Lantern Planet mini

Engine: **Defold 1.14.2 stable** (sha1 6e41e89fcf, released 2026-12-10/11), language **Lua** (LuaJIT 2.1, JIT on).
Built and measured on 2026-12-20, MacBook Pro M1 Max (64 GB), macOS 26 (Darwin 25.6), built-in 120 Hz
Liquid Retina XDR display. Everything below was measured on this machine unless it says otherwise.

> The sections below describe round 1 (20 December). **Round 2 (SPEC_V2.md) is at the end** and replaces them where they differ.

## Result (macOS, release build, `results/defold-macos.json`)

| metric | value |
|---|---|
| frames counted (2..60 s) | 6,954 |
| frame time p50 / p95 / p99 / max | 8.32 / 9.04 / 9.58 / 28.2 ms (**capped by the 120 Hz display, see below**) |
| process CPU per frame (os.clock) p50 / p95 / p99 | 1.13 / 1.27 / 1.81 ms |
| startup (process launch to frame 1 presented) | 711 ms |
| density grid (128^3) | 33 ms |
| world meshing at start | 206 ms wall (time-sliced over ~26 frames), 188 ms CPU |
| surface chunks / triangles | 190 chunks / 96,476 triangles (97,570 after the tunnel) |
| dig: re-mesh CPU avg / max | 2.6 / 5.4 ms (5.1 chunks per dig) |
| dig latency avg / max | 8.3 / 9.4 ms, 1 frame (new mesh is drawn in the same frame as the dig) |
| memory (process RSS, `ps`) peak / end | 149-177 MB / 131-150 MB over three runs; Lua heap 30 MB |
| draw calls (debug build profiler, t = 25 s) | 56 (sky 1, keeper 1, flowers 1 instanced, GUI, the rest terrain chunks after frustum culling) |
| meshing threads | no (Lua has no threads in Defold) |
| shadows | no (no built-in shadow mapping in Defold) |

Runs vary by a few percent: an earlier full release run gave p50 8.40, p99 9.51, CPU/frame 1.24 ms, startup 890 ms,
RSS peak 149 MB.

### What the desktop frame time does and does not say
- **The frame time is the display rate, not the engine's cost.** The stock macOS engine of 1.14.2 contains only
  the Metal adapter (`graphics.get_engine_adapters()` returns `metal`). With `display.vsync = 0`,
  `display.swap_interval = 0` and `display.update_frequency = 0` the frames still arrive every ~8.3 ms. I also
  tried `--config=display.update_frequency=1000`, `--config=display.fullscreen=1` and `vsync=1`: same 8.4-8.5 ms
  p50. With no flowers at all it is still 8.1 ms. The engine profiler shows ~8 ms of unattributed time in `Sim`
  per frame and ~1 ms of real work, so the loop waits for the 120 Hz display. **VSync could not be turned off
  on this machine.** Use `cpu_ms_per_frame` (1.1-1.2 ms p50) to compare engine cost.
- **The window renders at Retina 2x.** For the 1280x720 window, `render.get_window_width/height()` and the
  engine's HTTP API report a 2560x1440 drawable, although `display.high_dpi = 0`. Defold renders 4x the pixels of
  a 1280x720 backbuffer here; compare with care.
- Frame times come from `socket.gettime()` deltas between `update()` calls (the engine's own `dt` matches).

### Memory
- Release builds of Defold have **no `profiler` module** (`profiler` is nil; my first release run died on it).
  So for the release bench `bench.sh` samples the process RSS with `ps -o rss` once a second and writes it into
  the JSON (`mem_mb.source` says so). Debug builds use `profiler.get_memory_usage()` (resident memory): 146-158 MB.
- `collectgarbage("count")`: Lua heap 24-30 MB at the end (density grid as a Lua table of 2.1 M numbers is most of it).

### Draw calls
Release builds have no profiler. `bench.sh` first runs the debug build for 27 s with `BENCH_DEBUG=1`, which calls
`profiler.dump_frame()` at t = 25 s (keeper at the top, tunnel being dug) and reads `rmtp_DrawCalls` (56) from
the dump; that number goes into the JSON. The dump also shows `ModelRenderBatch` → `VSInstanced` count 1: the
2,000 flowers are one instanced draw.

## How it is built
- `main/noise.lua`: port of `common/noise.md`. `main/world.lua`: density grid, surface nets, digging (pure Lua,
  runs in stock LuaJIT too: `tools/bench_world.lua`). `main/main.script`: world, flowers, keeper, camera, sun, the
  bench. `render/bench.render_script`: custom pipeline (sky, terrain, keeper, flowers, GUI).
- **Chunk meshes**: one game object per non-empty chunk (spawned by a factory) with a `mesh` component.
  Vertices go into a `buffer.create()` buffer (position, normal, colour as float32 streams, flat shaded, nothing
  shared), then `resource.create_buffer("/chunk_N.bufferc", {buffer = buf})` + `go.set(url, "vertices", res)`
  the first time and `resource.set_buffer(path, buf)` on every re-mesh (a different vertex count works).
  `buffer.set_metadata(buf, "AABB", …)` turns on frustum culling for the mesh (meshes are not culled otherwise).
  Material vertex space is local, so no CPU transform of 290k vertices per frame (world space would batch
  chunks, but transforms them on the CPU every frame).
- **Meshing on the main thread**: Defold has no Lua threads. Start-up meshing is time-sliced: up to 8 ms of
  meshing per frame until all 512 chunks are done (206 ms wall, ~26 frames). A dig (sphere carve + re-mesh of
  the ~5 touched chunks + buffer upload) runs synchronously in the frame it is called: 2.6 ms avg, 5.4 ms max on
  the M1 Max, inside the 8.3 ms frame, so it costs no extra frame. On a slow phone this will be 5-10x more and
  will show as frame spikes (Android numbers pending).
- **Flowers**: `assets/flower.gltf` (160 triangles: stem, centre, 6 petals) is written by `tools/gen_flower.py`
  (procedural, no downloaded model; Defold model components need a mesh file, they cannot take a runtime buffer).
  2,000 game objects with a `model` component, `flower.material` declares `mtx_world` and a `tint` attribute with
  `step_function: VERTEX_STEP_FUNCTION_INSTANCE`; Defold then draws them instanced. Per-flower tint and sway
  phase go in with `go.set(model_url, "tint", vector4(r, g, b, phase))`. Sway in `materials/flower.vp`:
  `p.x += 0.05 * p.y * sin(time * 2 + phase)`. Flower i uses `hash(i,3,0,7)·2π` as its phase (the spec leaves
  the phase open).
- **Lighting**: own shaders (`materials/light.glsl`): sun (Lambert), ambient, lantern point light (range 6 m,
  quadratic falloff), linear distance fog 35-170 m to the horizon colour. Constants come from one render-script
  constant buffer. Defold 1.14 also has light components and a lit glTF material set; I did not use them.
- **Sky**: a full-screen triangle (mesh, `sky` predicate) drawn first, gradient by the angle of the view ray to
  the local up, day/night lerp by the sun height over the keeper.
- **HUD**: a GUI scene with a text node (fps, frame ms, memory, refreshed every 0.25 s) and a "Dig" box node.
- **Noise port check**: `main/noise.lua` matches all 6 values in `common/vectors.txt` to < 4e-10 (needs 1e-6),
  printed at start-up (`NOISE_TEST OK`) and in `tools/test_noise.lua` (stock LuaJIT). I also compared 3,000
  random `hash()` inputs (coordinates ±3000, seeds 0-9) with `noise_ref.py`: 0 mismatches.
- **Density shortcut**: noise is evaluated only where |r - 50| ≤ 5 (315,102 of 2,097,152 points). |2.5·fbm| ≤ 2.5,
  so outside that shell the sign cannot change and no crossed edge reaches outside it; every mesh vertex is the
  same as with the full formula. Points outside keep 50 - r.
- Triangle winding checked offline: all 96,476 face normals point away from the planet centre.

## Developer metrics
| | |
|---|---|
| Toolchain download | bob.jar 232 MB (72 s) + editor DMG 269 MB (70 s) only for its bundled JDK 25 (bob.jar needs Java 25: class file version 69; our Java 17 fails) |
| Toolchain on disk | bob.jar 222 MB + Defold.app 284 MB (of which JDK 59 MB) = ~506 MB; ~10 min wall to download, unpack, find the JDK and run `bob --version` |
| Android SDK/NDK | **not needed**: bob.jar carries aapt2, zipalign, bundletool, android.jar and the prebuilt engines |
| Lines written | Lua 774 code lines (890 total) in main/ and render/; GLSL 165 (202); tools/scripts 208 (240); plus 605 lines of Defold text files (game.project, .go, .collection, .gui, .material, .mesh…) |
| macOS build, cold (`rm -rf build`, build + bundle, release) | 6.9 s |
| macOS build, incremental (one-line Lua change) | 4.9 s (most of it is JVM start + bundling) |
| Android APK build (build + bundle, debug key) | 19 s (debug), 13-15 s (release) |
| Android APK, arm64-v8a only | debug 8.6 MB (8,631,677 B), release 7.7 MB (7,746,941 B) |
| Android APK, arm64-v8a + armeabi-v7a | debug 16.0 MB (16,049,691 B), release 14.2 MB (14,247,451 B) |
| **armeabi-v7a (32-bit)** | **yes**: bob bundles a 32-bit ARM engine (ELF 32-bit ARM EABI5, 5.5 MB). Note: that engine is not inside bob.jar (only arm64 is); bob got it during the bundle, apparently from Defold's engine archive (d.defold.com). Not run on a phone yet. |
| iOS | **yes, without signing**: `bob --platform arm64-ios bundle` with no identity logs "Code signing disabled" and writes an unsigned .ipa of 1.8 MB in 5 s. Not installable without signing. On iOS LuaJIT runs without JIT. |
| macOS .app size | 3.8 MB |

### Licence and cost
Defold License 1.0 (Apache 2.0 with changes), free, no royalties, no fees, **no splash screen**; the licence text
must ship somewhere (credits, log or a text file). You may not sell the engine/editor itself.
Source: https://defold.com/license/ (read 2026-12-20).

## Problems hit (honest log)
| when | problem | time lost | fix |
|---|---|---|---|
| 11:33 | bob.jar 1.14.2 needs Java 25 (class version 69); the Java 17 we were told to use fails with `UnsupportedClassVersionError` | 5 min | downloaded the editor DMG and used its bundled JDK 25 (Temurin 25.0.4.1) |
| 11:35 | 1.14 is newer than anything I knew; mesh/instancing file syntax unknown | 15 min | read the API stubs in `ref-doc.zip`, the builtin materials inside bob.jar, the protobuf classes (javap) and two manual pages |
| 11:47 | density grid took **1,349 ms** in the engine vs 48 ms in stock LuaJIT | 10 min | Defold replaces LuaJIT's built-in `bit` library with its own C module, so `bit.*` calls are plain C calls the JIT cannot compile: 2M `bit.bxor` = 40 ms in the engine vs 0.8 ms in stock LuaJIT, 2M `hash()` = 470 ms vs 3.8 ms. Fix: cache the lattice hashes (the planet touches a few thousand corners): 33 ms. Anyone porting hash-based noise to Defold Lua will hit this. |
| 11:49 | frame time stuck at 8.4 ms with vsync off | 15 min | not fixable from the project: Metal presentation follows the 120 Hz display (see above). Added `cpu_ms_per_frame` |
| 11:55 | wanted to look at the picture: `screencapture` and the engine's own `/recording/start` (ScreenCaptureKit) both fail: "The user declined TCCs for application, window, display capture"; the desktop-control permission request got no answer | 10 min | **not solved: I have not seen a rendered frame.** The bench runs, the counters are right, normals point outwards, but colours, fog, sky and sway are unchecked by eye. `tools/record.sh` records a clip once Screen Recording is allowed for the terminal. |
| 12:01 | release build never finished the bench (ran 4 min at 100% CPU) | 6 min | `profiler` is nil in release builds and `print` is silent there, so the error was invisible. Wrapped `update()` in `pcall` that writes the first error next to the result file; RSS from `ps` for release |
| 12:11 | `bob` bundle for Android created `defold/debug.keystore` and `debug.keystore.pass.txt` (a generated debug key) in the project folder | 0 | both git-ignored (`defold/.gitignore`); no release key was read or made |

Attempts: first frame on the **first** build and run (11:44, ~13 min after starting; 6 s build). Full 60 s bench
completed on the **first** run (debug build, 11:46). Release bench: second attempt (profiler nil). In total about
14 macOS build/run cycles (most of them experiments: bit speed, vsync, draw calls). Wall time from first download
to this file: about 50 minutes (11:31-12:20).

## What I could not do or measure
- **No look at the image** (see the log). Needs Screen Recording permission for the terminal, or a person.
- **VSync off on macOS**: not possible with the stock engine here; desktop frame times are the 120 Hz cap.
- **Off-main-thread meshing**: not possible in Lua in Defold. It would need a native extension (C++) with
  `dmJobThread`, which also needs Defold's cloud build server; I did not use the build server.
- **Shadows**: Defold has no shadow mapping out of the box. Possible by hand (depth render target + shader), not done.
- **Draw calls in release**: no profiler in release; the number comes from a debug run of the same scene.
- **Android/iOS runs**: not run (no emulator or phone by the rules). APKs are in `out/`.
- GPU time: not measured (no GPU timer in Lua).

## How to run
- Desktop bench: `./bench.sh` (builds debug + release with bob, does the 27 s draw-call run, then the 60 s
  release bench; writes `../results/defold-macos.json`). `SKIP_BUILD=1`, `DRAWCALLS=0`, `BENCH_SECONDS=n` for shortcuts.
- Android: `./build_android.sh [debug|release]` → `out/lantern-defold-arm64-<variant>.apk` and
  `out/lantern-defold-arm64-armv7-<variant>.apk`. **Use the debug APK for the phone bench**: it prints
  `FIRST_FRAME_SINCE_INIT`, `WORLD_MESHED`, `RESULT_JSON {...}` to logcat (tag `defold`) and has the profiler for
  memory. The JSON is also written to the app's save file (`sys.get_save_file("lantern_defold", "defold-android.json")`,
  i.e. the app's internal files dir). On Android `startup_ms` is -1 (no launch timestamp env); read
  `FIRST_FRAME_SINCE_INIT` or measure with `adb shell am start -W`.
- Toolchain location: `~/dev-tools/defold-1.14.2/` (bob.jar, Defold.app for the JDK, ref-doc). Override with
  `DEFOLD_HOME` / `DEFOLD_JAVA`.


## Round 2 (21 December 2026, SPEC_V2.md)

Built and checked on the same Mac; **not run on a phone by me**. Everything offline with bob.jar: no native extension, no
build server.

### Builds: `./build_v2.sh` (default `android vulkan`, also `macos`, `web`)
Release variant, `android:debuggable=false`, signed with the debug key bob generated, package `com.dredev.enginestudy.defold`,
immersive full screen, sensor landscape.

| APK in `out/v2/` | ABI | bytes |
|---|---|---|
| `defold-shadows.apk` | armeabi-v7a | 6,694,273 |
| `defold-noshadows.apk` | armeabi-v7a | 6,694,273 |
| `defold-vulkan-shadows.apk` | armeabi-v7a | 6,677,889 |
| `defold-vulkan-noshadows.apk` | armeabi-v7a | 6,677,889 |
| `defold-arm64.apk` (shadows) | arm64-v8a | 7,763,325 |

The variants differ in `materials/variant.glsl` (`#define SHADOWS`), `[study] shadows` in game.project and, without shadows,
the sampler entry in three materials. The script changes them in a staging copy under `build/v2/`.

### Where the results are
A release engine prints nothing to stdout, and probably nothing to logcat. Three ways out, all without `run-as`:
1. `/sdcard/Android/data/com.dredev.enginestudy.defold/files/study.log`: the plain `STUDY_` lines, written and flushed by the
   Lua code; new at each launch.
2. `/sdcard/Android/data/com.dredev.enginestudy.defold/files/log.txt`: the engine's own log, with the same lines after
   `DEBUG:SCRIPT: `. `project.write_log_file = 2` ("Always") turns it on in release builds.
3. logcat, tag `STUDY`: `io.popen` starts one shell at launch that reads lines from a pipe and calls `/system/bin/log`.
Checked on macOS release: 1 and 2 have all lines (stdout stays empty). On Android nothing is checked: the paths in 1 and 2 come
from the engine's use of `getExternalFilesDir`, and way 3 needs Android to let the app run `sh` and `log`. The time of the logcat
line is later than the event by the start of the `log` process; the line after `STUDY_WORLD_READY` gives the exact device clock
(`STUDY_INFO world_ready_epoch=<seconds>`).

### The 42 missing triangles, and the dark facets: two separate causes
Compared with the three.js mesher run in node, triangle by triangle, for the start, after 33 digs and after 60 digs.
- **The 42**: not float precision, a chunk border or a stale chunk. The first and last dig centres are grid points, so 7 density points
  become exactly 0. Neighbouring cells then put their vertex on the same point, and 42 triangles have zero area. The Lua mesher
  skipped triangles with zero area; the other ports keep them. They draw nothing. Now they are kept: 97,612.
- **The dark facets**: a real difference that the count did not show. For the quads whose solid side is the upper end of the edge,
  Lua turned the corner list round (4, 3, 2, 1), which splits the quad along the **other diagonal**: 48,556 of 97,136 triangles
  (after 33 digs) were not in the reference. Now corner 1 stays first (1, 4, 3, 2).
- After both fixes, all 97,136 and 97,612 triangles match the reference (largest position difference 0.00005 m, normals 0.0005).

Triangles: terrain 96,476 at the start, **97,612 at the end** (192 chunks); flowers 2,000 x 160 = 320,000. The field `triangles` is terrain
only.

### Shadows: yes
- By day the render script draws terrain chunks and keeper (material `depth`) into a 2048 x 2048 **depth texture** (a render target with
  only a depth attachment, `flags = render.TEXTURE_BIT`), orthographic +-25 m round the keeper, 60 m towards the sun, depth 1..120 m.
  Terrain chunks outside the box are culled. Terrain, keeper and flowers sample it; flowers do not cast. RGBA8 packing was not needed.
- One hard comparison in the shader. Defold's Lua API has no compare sampler, so hardware PCF is not available: edges show 2.4 cm texels.
- Night (`dot(sun, up) <= 0.001`): no shadow pass, no sun light, and the shaders branch round the texture lookup.
- Seen in the web build (WebGL2, the engine's OpenGL code path, Chrome): long shadows of keeper and lantern ball at 14, 16.5, 42 and
  44 s, none in `noshadows`. At **6 and 50 s the sun is almost overhead** (dot 0.98 and 0.99), so in any engine the keeper's shadow is only a rim
  under the cone; use 44 s to check shadows by eye. The lower part of the cone shows a small jagged self-shadow edge at 50 s.
- Work: about 15 minutes including the depth pass, materials and pictures. It took about 40 lines of render script and GLSL by hand.

### Other changes
- Lantern on the keeper's right (0.35, 0.6), head at 1.0 m, as in Godot. The local +X axis points left here, that was the mistake.
- Flowers: exactly the mesh of `godot/flowers.gd` at scale 1.0 (flat normals, 480 vertices, 160 triangles), with Godot's positions,
  orientation, tints and phases; two-sided lighting.
- Colours are linearised once (Lua), one sRGB conversion per pixel. No tone mapping, MSAA or post effects.
- Dig latency: from before the carve to the start of the next frame. The new mesh is drawn in the frame of the dig, so 1 frame.
- Minutes repeat for ever on Android; the time spent on building the report is in no frame. `STUDY_MINUTES=n` ends a desktop run.
- Start-up meshing uses 100 ms slices (8 ms in round 1), so `STUDY_WORLD_READY` is not held back by v-sync (round 1: about 26 frames on the Mac).
  `world_build_ms` = density + keeper + flowers + meshing, wall time.
- **Clock**: Defold's Lua has no monotonic clock. Frame times use `socket.gettime` (wall clock, a time correction during the run would
  show as a jump); `engine_dt_s` is the engine's own sum of the same frames, as a check. They agreed: 58.00 / 58.00 s.
- `size` comes from `render.get_window_width/height`. LuaJIT ran **without JIT** on the phone in round 1; the field `jit` reports it.

### Graphics adapter on Android
- The stock 1.14.2 Android engine contains **both** Vulkan and OpenGL ES, for armv7 too, and chooses at start with Google's VkQuality library and
  its device database. On the moto e15 it chose OpenGL ES in round 1 (`opengles 3.2`).
- An app manifest that leaves one adapter out needs Defold's cloud build server, which gets project files. **Not done, nothing was sent.**
- The `vulkan` APKs use a project setting instead: `android.vkquality_database` points to an unreadable 4-byte file. By the engine's
  own message ("VkQuality initialization failed (%d), allowing Vulkan") it then allows Vulkan. **Not tested**: only a phone shows it. Read the field
  `api` (`gles3` or `vulkan`) and look at a picture at 44 s, because the shadow map's direction on Vulkan is not checked either.
- The `gles` APKs are not forced to OpenGL ES; they keep the engine's own choice.

### Check on this Mac (Metal, release, capped by the 120 Hz display, 2560x1440; not a comparison of the variants)
| variant, minute | frames | p50 / p95 / p99 / max ms | dig latency avg / max ms | triangles |
|---|---|---|---|---|
| shadows, 1 | 6,958 | 8.43 / 8.61 / 9.43 / 30.82 | 8.29 / 9.09 | 97,612 |
| shadows, 2 | 7,200 | 8.37 / 9.08 / 9.60 / 14.20 | 8.18 / 9.77 | 97,612 |
| noshadows, 1 | 6,943 | 8.39 / 8.96 / 9.52 / 37.84 | 9.45 / 26.19 | 97,612 |

The Metal picture itself was not seen (screen capture is not possible here); the pictures are from the web build:
`./build_v2.sh web && node tools/shots.mjs shadows 64 14,44` -> `out/v2/shots/`. Desktop bench: `./bench.sh shadows 2` (writes to `out/v2/`).

### Trap found on the way
The desktop engine loads `build/default/` from the **current folder** when it exists, before its own bundle. My first run of the new app started
the old round-1 game that way. `bench.sh` now starts the app from `out/v2/`.
