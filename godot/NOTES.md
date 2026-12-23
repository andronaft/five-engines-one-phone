# Godot 4.8 entry: notes

Engine: Godot 4.8.stable.official (6b1d9928d), GDScript only, Mobile renderer (`rendering_method="mobile"`).
On macOS it runs on Metal ("Metal 4.0 - Forward Mobile"). Built from SPEC.md in a fresh project; no code from
lanternroot-3d. Machine: MacBook Pro M1 Max (10 cores, 64 GB), macOS 26. Date: 2026-12-20.

Files: `noise.gd` (port of noise_ref.py), `world.gd` (density grid, surface nets, digging), `flowers.gd`
(MultiMesh + sway shader), `main.gd` (scene, keeper, camera, sun/sky, HUD, bench), `bench.sh`, `build_android.sh`,
`check_vectors.gd` (prints the test vectors), `export_presets.cfg` (Android, macOS, iOS).

## How to run
- Desktop bench: `./bench.sh` (exports a macOS **release** build, runs it 60 s, samples RSS, writes
  `../results/godot-macos.json`). `SKIP_EXPORT=1 ./bench.sh` reuses the last export.
- Android: `./build_android.sh` -> `out/*.apk`. The bench is the app: it starts, runs 60 s and quits. It writes
  `godot-android.json` into the app's user dir (`adb shell run-as com.dredev.enginestudy.godot cat files/godot-android.json`)
  and prints the same JSON on one logcat line starting with `BENCH_JSON`. Memory on Android = VmRSS from /proc.
- Noise check: `godot --headless --path godot --script res://check_vectors.gd`.

## Noise verification
All six vectors match `common/vectors.txt` exactly to 9 decimals (printed on every start, lines `VECTOR ...`):
hash(0,0,0,1)=0.694157004, hash(1,2,3,1)=0.543899357, hash(-5,7,-11,7)=0.110685527,
fbm(10.5,20.25,-3.75)=-0.176155150, density(0,50,0)=1.932211717, density(12,-30,25)=8.849573033.
The grid builder uses a cached lattice (see problems); a spot check of 2,000 grid points against the direct port
gives max |difference| = 1.9e-6, which is float32 storage rounding (`DENSITY_CHECK` line).

## Results, desktop (release build, 1280x720, `../results/godot-macos.json`, last run)
| metric | value |
|---|---|
| frames counted (2..60 s) | 6,457 |
| frame ms p50 / p95 / p99 / max | 8.26 / 13.95 / 25.89 / 93.1 |
| GPU ms p50 / p95 / p99 (engine measured) | 1.15 / 3.97 / 6.71 |
| main-thread CPU ms p50 / p95 / p99 | 0.27 / 2.22 / 8.35 |
| startup (launch to first frame drawn, wall clock) | 1,595 ms warm; **9.4 s on the very first launch** (shader pipeline compile) |
| density grid (128^3, 10 threads) | 240-410 ms |
| world_mesh_ms (512 chunk jobs, 10 worker threads) | 119 ms (190 chunks with surface) |
| triangles (world) | 97,612; flower mesh 160 triangles |
| dig latency avg / max / avg frames | 18.4 ms / 35.8 ms / 1.23 frames (60 of 60 measured) |
| memory (process RSS, ps) peak / end | 260 MB / 209 MB |
| draw calls avg / max | 77 / 147 (Godot's counter, includes the shadow pass) |
| threads for meshing | yes, WorkerThreadPool, one task per chunk |
| shadows | yes, directional orthogonal shadow, 60 m (keeper and terrain cast; flowers do not) |
| flowers | one MultiMeshInstance3D = one draw call (flowers do not cast shadows) |

Caveats that matter for the article:
- **VSync off is not effective in a macOS window.** The project sets `vsync_mode=0` and Godot reports it as
  disabled, but frames are capped at the 120 Hz display (p50 8.26 ms) with both Metal and Vulkan/MoltenVK.
  So frame_ms p50 says "keeps 120 Hz", not the real cost. For the real cost use `gpu_ms` and
  `main_thread_cpu_ms` (both in the JSON): the frame needs about 1.2 ms GPU and 0.3 ms main-thread CPU.
- **The machine was very loaded** during every run (load average 100-250 on 10 cores: an Android emulator at
  ~550% CPU, Xcode, other engine builds). The p95/p99 spikes are in the second half of the run (t > 30 s: p95
  ~18-22 ms) while GPU and main-thread CPU stay low, so they look like scheduling stalls from other processes,
  not engine work; I could not prove that. Re-run `bench.sh` on a quiet machine before publishing p95/p99.
  Run-to-run spread I saw: p95 12.3-19.9 ms, p99 24.7-30.8 ms, dig latency avg 16.7-22.5 ms.
- chunks_meshed = 190, not "about 300" as SPEC guesses: that is the number of chunks owning at least one crossed
  edge on this planet (radius 47.5..52.5 shell). Same definition should give the same number in every engine.
- Keeper path interpretation: it walks the great circle so that it reaches the top exactly at t = 20 s
  (starts 60 m before it), stands still 20-35 s (no ground snap while standing, so it hovers over the first dig
  at its feet), then walks on. The sun goes below the horizon at about t = 16 s and comes back at about 44 s.

## Developer metrics
- **Toolchain install size**: Godot.app 127 MB + export templates 2.0 GB (all platforms; the ones used here:
  android_debug/release APK templates ~120 MB each, macos.zip 119 MB, ios.zip 196 MB). Android SDK (shared, 17 GB
  in this machine, already present) with build-tools 36.1.0 and JDK 17. **Install time: not measured** — Godot
  (brew cask) and the templates were installed on 2026-12-19 by an earlier session.
  Nothing was installed for this entry.
- **Lines of code written**: GDScript 1,046 (main 430, world 393, flowers 154, noise 63, check 6) + shell 80
  (bench.sh 50, build_android.sh 30) + config 203 (project.godot, main.tscn, export_presets.cfg). No generated files.
- **Build times** (no compile step in GDScript; "build" = export; machine loaded):
  - desktop (macOS release .app): cold (no `.godot/` cache) 4.7 s, incremental (one-line change) 4.7 s.
  - Android debug APK (both ABIs): cold 21.5 s, incremental 15.7 s. Most of it is packing/signing the 120 MB template.
  - Run from the editor binary (`godot --path godot`): no build at all; a one-line change is live on next launch.
- **APK size** (no Gradle; Godot's prebuilt templates):
  | APK | size |
  |---|---|
  | debug, armeabi-v7a + arm64-v8a (installable, debug keystore) | 53.0 MB |
  | debug, arm64-v8a only | 26.2 MB |
  | release template, armeabi-v7a + arm64-v8a, **unsigned** | 49.0 MB |
  | release template, arm64-v8a only, **unsigned** | 24.7 MB |
  Release *signed* export fails: "Could not find release keystore" (no keystore created, per the rules). The
  unsigned release APKs are only for the size; they cannot be installed. The game data itself is tiny (~50 KB);
  the size is the engine (`libgodot_android.so` 65 MB uncompressed for arm64).
- **armeabi-v7a**: yes, Godot ships 32-bit ARM templates; the debug APK contains both ABIs. Not run on a device
  (moto e15 test is for the coordinator).
- **iOS**: yes, it exports an Xcode project (`application/export_project_only`, 11 s, 359 MB folder). It refuses
  to export without an App Store Team ID even in project-only mode; I set a placeholder ID only for that one
  export and removed it again. Not built, not signed, not uploaded.
- **Licence and cost**: MIT licence, no royalties, no seat fees, no forced splash screen (the boot splash can be
  turned off). Source: https://godotengine.org/license/ (checked from knowledge on 2026-12-20, not fetched this session).

## Problems log (honest; times are wall clock of my work)
Total wall time for this entry: 11:31 to 12:04 (~33 min), on a heavily loaded machine.
Launch attempts: first frame on launch 3 (launches 1-2 failed to parse); the full 60 s bench produced valid JSON
on that same launch 3. Then 7 more full runs while fixing and measuring.
1. `class_name Noise` clashes with Godot's built-in `Noise` class ("hides a native class"). Renamed to PlanetNoise. 1 min.
2. Running the game without an editor import first: "Could not find type PlanetWorld" — the global class cache
   is only written by the editor. Fix: `godot --headless --path . --import` once. 2 min.
3. `"%.2e"` is not supported by GDScript string formatting (runtime error, not parse error). Used `%.9f`. 1 min.
4. Density grid took **4.8 s** with a straight port (16 hash calls per point, 2.1 M points, 10 threads). The noise
   lattice is tiny (13^3 and 23^3 corners), so I hash the corners once and only interpolate per point:
   **0.24-0.41 s** (12-20x), same values. 5 min. GDScript cost is the main price of this engine here.
5. Startup was misleading: printing FIRST_FRAME in the first `_process` happened before the first frame was
   drawn; the real first frame came 2.1 s later (Metal pipeline compilation). Moved the mark to
   `RenderingServer.frame_post_draw`. The first launch of the exported app takes 9.4 s to the first frame;
   later launches 1.1-1.9 s (pipeline cache). 5 min.
6. VSync off has no effect in a macOS window (see above). Tried the Vulkan/MoltenVK driver: same 120 Hz cap,
   plus 28.6 s to first frame on a cold cache, and its log line said "Forward+" although the project asks for
   Mobile (not investigated). Did not try exclusive fullscreen (would take over the user's screen and is not 1280x720).
   Added engine-measured GPU and CPU times instead. 10 min.
7. The bench CSV in `out/` was imported by Godot as translation files and packed into the APK. Added `out/.gdignore`. 2 min.
8. `Performance.MEMORY_STATIC` is 0 in release builds. Memory now: RSS by `ps` from bench.sh on macOS,
   `/proc/self/status` VmRSS on Android. 3 min.
9. Release APK needs a release keystore (not created, by rule): only unsigned release APKs for size. 1 min.
10. iOS project export needs a Team ID even when no signing happens (placeholder used once, reverted). 2 min.
11. Missing project icon gives an export ERROR line (non-fatal); added a 1-line hand-written SVG icon.

## What I could not do or measure
- Real uncapped desktop frame time (vsync cannot be turned off in a macOS window).
- A quiet-machine bench: all runs had load average 100-250.
- Toolchain install time (installed before this session).
- Signed release APK; any run on Android (no emulator or phone, by rule) — Android numbers are for the coordinator.
- iOS build or run (needs signing).
- Android SDK note: nothing was installed or updated; the existing SDK (build-tools 36.1.0, JDK 17) was enough.

## Round 2 (SPEC_V2, 21 December 2026)

What changed (only `godot/`): `main.gd`, `world.gd`, `flowers.gd`, `project.godot`, `export_presets.cfg`, new `build_v2.sh`.
`bench.sh` and `build_android.sh` are the round-1 tools: `bench.sh` expects the old JSON and no longer works with the new output.

### Rules applied
- Sun: `a = 2*pi*t/60`, direction to the sun `(-sin a, cos a, 0)`, day = `dot(sun, keeper up) > 0.001`. By day `sun.visible = true`
  (energy 0.8, shadow pass on in the shadow build); by night `sun.visible = false`, so neither the light nor its shadow pass runs.
  Sky colours, fog and ambient energy still follow a smoothed version of the same angle (`smoothstep(-0.1, 0.15, dot)`), that is
  sky only and costs nothing.
- Shadows: `DirectionalLight3D`, orthogonal, one cascade, 2048 atlas and hard filter (`project.godot`), `directional_shadow_max_distance`
  50 m. The 50 m is measured from the camera (6 m behind the keeper), not a +-25 m box around the keeper: that is the nearest
  setting Godot has. Terrain and keeper cast and receive, flowers receive only (`cast_shadow` off), the lantern casts none.
- The shadow switch is a custom feature tag on the export preset (`shadows` / `noshadows`), read with `OS.has_feature` in `_ready`.
  It is chosen when the APK is exported, not when the GDScript is compiled (GDScript has no compile-time switch).
  `--noshadows` does the same on the desktop. Checked: `assets/project.binary` differs between the two APKs and holds the tag.
- Material: Lambert (`diffuse_mode`), specular disabled, roughness 1, metallic 0, for terrain, keeper and lantern. Flower shader:
  `diffuse_lambert, specular_disabled`. Linear tonemap, no MSAA, no post effects. The lantern keeps its emission (a small sphere that
  glows; SPEC gives it a colour and a light, nothing about emission).
- Flowers: scale 1.0 (was 1.5), 160 triangles each (60 stem + 12 leaves + 16 centre + 72 petals), 2,000 in one `MultiMeshInstance3D`.
- Triangles at the end of every minute: **417,612** = 97,612 world (after the 60 digs; identical at the end of minute 1 and minute 2)
  + 320,000 flowers (2,000 x 160). The keeper (cone, head, lantern) is not counted. The JSON has `triangles`, `triangles_world`,
  `triangles_flowers` so another port can compare the parts.
- Dig latency: the timer is taken right before `world.dig()` (the carve is inside it). It stops at the start of `_process` of the first
  frame after the frame in which `apply_results()` put the last re-meshed chunk of that dig into the scene. Frames = number of
  `_process` starts in between (`frame_idx`). Not measured from the GPU: the mesh is "on screen" one frame after it was applied.
- Frame time: difference of `Time.get_ticks_usec()` between two successive `_process` calls (monotonic), seconds 0..2 of minute 1
  left out. Day / night frames by the sun rule above, digging window = scene seconds 20..36. VSync is requested off
  (`vsync_mode=0`); on a phone the display may still limit the rate, that is not measured here.
- World ready: `STUDY_WORLD_READY` is printed in `frame_post_draw` of the first frame after the last of the 512 chunk jobs was applied
  (`world_mesh_ms >= 0`); the bench clock (`t = 0`) starts there. `world_build_ms` in the JSON = `mesh_all()` to the last chunk applied
  (the density grid, `density_ms`, is separate and was not part of it in round 1 either).
- Output: `STUDY_WORLD_READY`, `STUDY_T 6/28/50` (minute 1 only), `STUDY_RESULT <minute> <i>/<n> <json part>`: the JSON is cut
  into 600-character parts, every line is about 620 characters, the longest seen was 619 (round 1 printed one 1,500-character line
  that logcat cut). Also `STUDY_SIZE` (render target, window, render scale). After 60 s the scene starts again (clock 0, keeper and
  sun from the start, digs repeated at the same places: the carve changes nothing the second time, the re-mesh still runs) and never
  quits on its own; `--minutes=N` makes a desktop run quit after N minutes.
- **No `STUDY_ERROR`**: GDScript cannot catch a script error, so an unhandled error prints Godot's own `SCRIPT ERROR` line to logcat
  instead. Not done, honestly.
- `api` in the JSON comes from `RenderingServer.get_current_rendering_driver_name()`: `vulkan`, or `gles3` for the Compatibility
  renderer. `build` says `release` only in a release template (the Mac run below used the editor binary: `debug`).

### Builds (`./build_v2.sh`, through heavy.sh, 5 exports in about 70 s of work)
Release template `android_release.apk` (no Gradle), signed with `~/.android/debug.keystore` (androiddebugkey) through the
`GODOT_ANDROID_KEYSTORE_RELEASE_*` variables; `apksigner verify` shows "CN=Android Debug"; the manifest is not debuggable. The renderer
is chosen by writing `rendering_method.mobile` in `project.godot` before each export; the script restores the file at the end (and on exit).
| APK | renderer | ABI | bytes |
|---|---|---|---|
| `out/v2/godot-vulkan-shadows.apk` | Mobile (Vulkan) | armeabi-v7a | 27,493,038 (26.22 MiB) |
| `out/v2/godot-vulkan-noshadows.apk` | Mobile (Vulkan) | armeabi-v7a | 27,493,038 |
| `out/v2/godot-gles-shadows.apk` | Compatibility (OpenGL ES 3) | armeabi-v7a | 27,493,038 |
| `out/v2/godot-gles-noshadows.apk` | Compatibility (OpenGL ES 3) | armeabi-v7a | 27,493,038 |
| `out/v2/godot-arm64.apk` | Mobile (Vulkan), shadows | arm64-v8a | 25,911,978 (24.71 MiB) |
The four 32-bit APKs have the same size to the byte because both renderers live in the same `libgodot_android.so`; only
`project.binary` differs (checked). Not run on any device (no phone or emulator, by rule). The Compatibility build had no recipe
in the repo in round 1 (`out/godot-study-gl-debug.apk` was made by hand); now it is the last two lines of `build_v2.sh`.

### Why OpenGL and Vulkan drew different pictures (found by comparing screenshots on this Mac)
Method: `godot --path . --rendering-method mobile` and `gl_compatibility`, scene clock frozen at 6 s and 28 s (`--fixed-t=`), a
screenshot after 40 drawn frames, and the same pixels read back with a script. (Taking the picture in the first frame shows the
previous frame, which cost me one false lead.) Four separate causes, none of them in our scene data:
1. **Shadow-casting light is brighter in Compatibility.** With the shadow off both renderers drew the same grass pixel
   (#6ca250 and #6ca250); with the shadow on, Vulkan stayed #6ca250 and OpenGL gave #90de70 (about twice the light). This is a known
   engine behaviour, godotengine/godot issue 90259 (still open): Compatibility draws unshadowed lights in one linear pass but a
   shadowed light in its own pass blended in sRGB space. It is not linear in the energy (sun energy 0 / 0.4 / 0.8 gave linear
   grass-green 0.07 / 0.47 / 0.73), so one factor can not fix every colour. Workaround in the code: in the OpenGL shadow build the sun
   energy is 0.28 instead of 0.8 (`GL_SHADOW_ENERGY`, picked by pixel match on grass at 6 s from the values 0.15, 0.25, 0.35). The JSON
   reports `sun_energy`. Remaining difference, measured: grass (200,600) Vulkan #6ca250 / OpenGL #68a556; the golden flower petals are
   more orange in OpenGL (the sRGB-space addition shifts saturated colours); other sun angles than 6 s I did not compare except night.
2. **Flower stems and centres black in OpenGL.** The round-1 flower shader read the vertex `COLOR` attribute; in the Compatibility
   renderer it came out as black for stems and centres (petals were fine, their colour came from the per-instance data). I did not
   trace why inside the engine. The shader now takes no vertex colour at all: UV.y marks the centre, UV.x the petals, the four tints
   are constants in the shader (instance data only carries the tint index and the sway phase), and the hex colours are converted from
   sRGB by hand. Stems are still dark in both renderers: they are vertical and the sun is overhead, so only the 0.3 ambient lights them.
3. **Vertex colours of the terrain were read as linear numbers.** `vertex_color_is_srgb` was off, so the hex colours of SPEC (sRGB) were
   used as if linear: the grass came out pale and washed out in both renderers (round-1 pixel #b5d693 in Vulkan, #9bea7a in OpenGL).
   Now `vertex_color_is_srgb = true`; grass is #6ca250 in both.
4. **Sky gradient.** Vulkan takes the sky shader's `COLOR` as linear, OpenGL as display values, and my first fix (mixing in linear
   space with `source_color` uniforms) mixed in a different space in each. Now the gradient is mixed in sRGB from raw colours, and a
   `to_linear` uniform (true on Vulkan, false on OpenGL) decides whether the shader converts at the end. By day the two skies are
   equal to one 8-bit level along a whole column. At night the Vulkan sky (dark, linear 8-bit buffer) is banded and about 5 levels
   lighter than OpenGL (#0d1235 vs #080f33 at the top); I left that, it is the engine's own buffer.
Pictures kept in `out/shots/` (ignored by git): `v6-vk.png`, `v6-gl.png`, `v28-vk.png`, `v28-gl.png`. Terrain at night (sun off, so no
shadowed light): #1f381f vs #1e381f.

### Mac bench (Metal, editor binary, 1280x720, `--minutes=2`, 21 December 2026, load average 300-500 on this machine)
Only to check the output format and that minute 2 starts: both minutes printed in 3 parts of 619/619/147 characters; `STUDY_T`
lines came once; triangles 417,612 in both minutes; dig n = 60 in both. Numbers (not for the article: debug binary, machine very
loaded, no vsync limit so 330 fps): minute 1 frames 15,893, all p50/p95/p99/max 3.03 / 6.67 / 8.51 / 36.4 ms, dig latency avg 11.5 ms,
max 50.1 ms, avg 3.25 frames, world_build_ms 207.5, density_ms 322.6; minute 2 frames 16,822, p50 2.83 ms, dig latency avg 9.9 ms.
Raw: `out/v2/mac-bench.log`, `out/v2/mac-bench.json`.

### What I could not do or check
- Run any APK; the Android size of the render target and the real vsync behaviour are unknown until the phone run.
- `STUDY_ERROR` (see above); a release-template Mac run (the editor binary is a debug build).
- Match OpenGL+shadows exactly to Vulkan (engine issue 90259); the Vulkan noshadows and OpenGL noshadows pictures are identical on grass and sky.
