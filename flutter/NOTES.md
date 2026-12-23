# Flutter (flutter_scene on Flutter GPU): notes

Stack: Flutter 3.47.8 stable (Dart 3.13.7), Impeller, the Flutter GPU API (`flutter_gpu`, in the SDK),
and **flutter_scene 0.25.1** (pub.dev, MIT), the 3D engine built on Flutter GPU.
Machine: Apple M1 Max, 64 GB, macOS 26.6.2, built-in 120 Hz display. Date: 2026-12-20.
Result file: `../results/flutter-macos.json` (run `./bench.sh`, or `./bench.sh --no-build`).

## What was built, against SPEC.md

| Spec item | Status |
|---|---|
| 128^3 density grid, shared noise, 512 chunks | Done. Noise port checked against `common/vectors.txt`: all 6 vectors match to 1e-9 (`dart tool/verify_noise.dart`). |
| Surface nets, flat shaded, colour by radius | Done (`lib/voxel.dart`). 190 chunks have surface (the spec says "about 300"; 190 is what 16^3 chunks of this planet give), 96,476 triangles at start. All triangles face outward (`dart tool/mesh_stats.dart`). |
| Meshing off the main thread | **Yes.** 4 long-lived worker isolates, each holding its own copy of the grid (isolates share no memory). A dig is broadcast to all workers, then mesh requests go out; results come back as `TransferableTypedData` (no copy). The main isolate only uploads (`MeshGeometry.fromArrays` with the worker's normals, colours and bounds). |
| Digging, 60 digs, re-mesh touched chunks, latency | Done. 8 chunks re-meshed per dig. |
| Keeper (cone, head, lantern + point light 6 m) | Done (built-in `CylinderGeometry`/`SphereGeometry`, `PointLightComponent`). |
| Ground snap by marching density along -up, 0.1 m steps | Done, on the main isolate's grid copy (trilinear). |
| Third-person camera, 60° vertical FOV | Done. |
| Sun turning round Z every 60 s, shadows | Done, **shadows on**: flutter_scene cascaded shadow maps (2 cascades, 60 m). |
| Ambient, distance fog, sky gradient with night colours | Done: `EnvironmentMap.constantDiffuse` ambient, `scene.fog` (exponential), custom `.fmat` sky that blends around the keeper's up vector. |
| 2,000 instanced flowers, one draw call, wind in the vertex shader | Done: one `InstancedMesh`, a custom `.fmat` material with a `vertex {}` block and per-instance attributes (`phase`, `tint`). 172 triangles per flower. **One draw per pass** (colour pass + each shadow cascade). |
| HUD (fps, ms, memory, 4 Hz) and a Dig button | Done with ordinary Flutter widgets over the 3D view. |
| MSAA off | `scene.antiAliasingMode = AntiAliasingMode.none`. |
| VSync off | **Not possible.** Flutter has no switch for it: frames are driven by the display's vsync. On this 120 Hz screen every frame is ~8.33 ms. The real cost per frame is in `extra.frame_work_ms_build_plus_raster` (p50 4.0 ms, p99 5.6 ms). |

How I read two loose bits of the spec (other engines should do the same so the numbers compare):
- Keeper path: arc length s = 3·(t−20) before 20 s (so it **arrives** at the top at t = 20), 0 from 20 to 35 s, 3·(t−35) after.
  This keeps it continuous. The tunnel goes almost straight down, so the keeper falls into the shaft while digging,
  and the camera (6 m behind, 2.5 m up) ends up inside rock, where back-face culling lets you see through the planet
  (see `shots/flutter_t30.png`). That follows from the spec, not from the engine.
- "Night" = the sun below the keeper's horizon (dot(sun, keeper up) < 0), blended over ±0.1.

## Bench results (macOS, release, window 1280x720 points, 3D view rendered at pixel ratio 1 = 1280x720 px)

Two runs back to back, same numbers within noise (load average 27-37 from other sessions' builds):

| Metric | Run 1 | Run 2 |
|---|---|---|
| frame_ms p50 / p95 / p99 / max | 8.33 / 8.44 / 8.50 / 12.7 | 8.33 / 8.44 / 8.49 / 26.5 |
| frame work (build+raster) p50 / p99 | — | 4.04 / 5.56 ms |
| startup (launch → first frame with the world) | 683 ms | 692 ms |
| first Flutter frame (loading text) | — | 256 ms |
| grid build (isolate) | — | 262 ms |
| world mesh, 512 chunks on 4 isolates incl. upload | — | 35 ms |
| dig latency avg / max / frames | 4.8 / 13.7 ms / 1.07 | 4.8 / 14.5 ms / 1.07 |
| RSS peak / end | 223.5 / 208.5 MB | 220.0 / 209.8 MB |
| draw calls (t = 10 s, all passes) | 113 | 113 (max 286 while the sun is low and cascades hold more chunks) |

- Frame time comes from `SceneView`'s `onTick` delta (wall clock between ticks). `FrameTiming`
  (`SchedulerBinding.addTimingsCallback`) is also recorded: build, raster, total span and vsync interval
  percentiles are in `extra`.
- Dig latency = from the dig call to `rasterFinish` of the frame that applied the last of the 8 re-meshed chunks
  (matched by `FrameTiming.frameNumber`). Meshing a chunk takes well under a frame, so the new mesh is on screen
  in the next frame almost always.
- Memory = `ProcessInfo.maxRss` / `currentRss` (whole process: Dart heap, 5 copies of the 8 MB grid, Metal buffers).
- `triangles_total` (441,612) = terrain at the end (97,612) + 2,000 × 172 flower triangles; the keeper is not counted.

## Developer metrics

| | |
|---|---|
| Toolchain on disk | Flutter SDK 3.4 GB (already installed before this study; install time not measured by me). Packages added: flutter_scene + scene3d + scene_core + scene + scene_text ≈ 36 MB in the pub cache. Per project: `.dart_tool` 250-550 MB (compiled shader bundles, hook outputs), `build/` 800 MB after macOS + Android + iOS builds. |
| Setup time | `flutter create` 4 s, `flutter pub add` a few seconds, **`dart run flutter_scene:init` 4 min 43 s** (it runs the package's build hook, which compiles all of flutter_scene's shaders with `impellerc`; machine load average ~200 at that time from other builds). |
| Lines of code written | 1,381: Dart 1,280 (`lib/` 1,222 + `tool/` 58), `.fmat` shaders 51, scripts 50. Plus ~25 lines of Swift (window size, App Nap opt-out, occlusion log) and 1-line edits to `Info.plist` ×2, `AndroidManifest.xml`, entitlements. |
| macOS release build, cold | 83 s first build; **51 s** after `flutter clean` (load avg ~30). |
| macOS release build, one-line change | 38 s (the build hook and Xcode re-run every time). |
| Android release APK, cold | 539 s Gradle for the two split APKs, then 177 s more for the fat APK (load average ~200: other sessions were compiling Rust and running an emulator, so this is pessimistic). |
| Android, one-line change | 163 s (both ABIs, load avg ~85). |
| iOS simulator build | **Builds**: `flutter build ios --simulator --debug --no-codesign`, 146 s. Not run. |

### APK sizes (release, signed with the debug key because no signing is configured; `build_android.sh` → `out/`)

| APK | bytes | MiB |
|---|---|---|
| arm64-v8a | 23,416,351 | 22.3 |
| armeabi-v7a | 20,884,855 | 19.9 |
| arm64 + armeabi-v7a (one APK) | 37,187,073 | 35.5 |

What fills it (arm64): `libflutter.so` 11.8 MB, flutter_scene shader bundles ~29 MB uncompressed (`material.physical` 11.3 MB,
`base` 5.1 MB, `canvas` 3.9 MB, `parallax` 2.4 MB, …), our Dart AOT code `libapp.so` 4.5 MB, plus a 0.8 MB default
environment PNG that flutter_scene ships. The shader bundles, not our code, dominate. macOS .app: 55.5 MB.

### Platforms
- **armeabi-v7a: yes.** Flutter builds `android-arm` release, the APK above. Whether Impeller + Flutter GPU run well on
  the moto e15 is untested (no device runs in this task).
- **Flutter GPU on Android:** turned on with `<meta-data android:name="io.flutter.embedding.android.EnableFlutterGPU" android:value="true"/>`.
  flutter_scene builds one shader set for Android (`opengl_es_vulkan`) holding both Vulkan (SPIR-V) and GLES variants,
  so both Impeller backends are targeted. Impeller picks Vulkan where the device supports it and falls back to OpenGL ES.
  Known GLES gaps from the sources: no render-to-mip-level (`GpuContext` says "false on the GLES backend") and no
  integer vertex attributes on GLES (we use only float attributes). **Not run on any Android device or emulator**,
  so "works on Vulkan / works on GLES" is not verified; the coordinator's Android run will say. To force GLES for that test:
  `<meta-data android:name="io.flutter.embedding.android.ImpellerBackend" android:value="opengles"/>`.
- **iOS:** builds for the simulator without signing. `FLTEnableFlutterGPU` is set in `ios/Runner/Info.plist`.
- macOS: `FLTEnableFlutterGPU` in `macos/Runner/Info.plist` (or `flutter run --enable-flutter-gpu`). Impeller is the default.

## What Flutter 3D needed (the experimental parts)
- Flutter GPU is **off by default** on every platform: an Info.plist key (Apple) or manifest entry (Android), or the
  `--enable-flutter-gpu` flag for `flutter run`. Without it there is no GPU context.
- Shaders are compiled at build time by `impellerc` through Dart **build hooks** (`hook/build.dart`, written by
  `dart run flutter_scene:init`). Our own shaders are `.fmat` files (`assets/flower.fmat`, `assets/sky.fmat`), a GLSL
  dialect with `vertex {}`, `fragment {}`, `sky {}` blocks, compiled by the same hook. No `flutter_gpu_shaders` package
  was needed in the end (flutter_scene wraps it).
- Instancing: `flutter_gpu`'s `RenderPass.draw(..., instanceCount:)` with per-instance vertex buffers exists in this SDK,
  and flutter_scene's `InstancedMesh` uses it. Per-instance shader data (`instance_attributes`) works in the vertex stage.
- Runtime meshes from our own buffers: `MeshGeometry.fromArrays` (structure-of-arrays, no interleave on the main thread).
  The lower-level `uploadUnskinnedAttributes` is marked `@internal`.

## Problems log (honest; times are wall clock)
1. **`dart run flutter_scene:init --help` hung** (11:33, ~3 min lost). It is not a help flag problem: `dart run` first runs
   every package's build hook, which compiled the whole engine's shaders (two `impellerc` processes for minutes) before
   the script even started. Then `init` itself took 4 min 43 s. Fix: wait. Lesson: the first `dart run`/build of a
   flutter_scene project is slow, silent, and looks like a hang.
2. **Release app showed one frame and then nothing** (11:50-12:00, ~10 min, 3 attempts). Launching the binary directly
   (`.../Contents/MacOS/lantern_flutter`) leaves the window in the background; macOS treats it as not visible and Flutter
   stops producing frames, with no error. Fix: launch with `open -n -W --env ... --stdout ...` (bench.sh does this).
3. **Frame time collapsed after ~30 s** (12:05-12:42, ~35 min, 8 bench runs). p99 went from 8.5 ms to 100-200 ms with
   multi-second stalls. I first suspected digs, shadows, the per-frame camera object and the sun direction; disabling
   each in turn (env switches `NODIG`, `NOSHADOW`, `SUNSTILL`, kept in the code for diagnostics) changed nothing, and the
   stalls always began at t ≈ 30 s. Cause: **App Nap / background QoS**. The bench window is visible but not the
   frontmost app (I was driving it from a terminal), and macOS throttles such an app after ~30 s. Fix: the app calls
   `ProcessInfo.beginActivity([.userInitiated, .latencyCritical])` at launch (`macos/Runner/AppDelegate.swift`). With
   it, p99 = 8.5 ms. **Other engines benchmarked the same way on this Mac can hit the same thing.**
4. The machine was shared with other sessions (Rust builds, an emulator, load average up to ~200). Build times above are
   inflated by that; bench.sh now writes `loadavg_before/after` into the JSON. Final bench runs were at load ~27-37.
5. `screencapture` is not allowed for this process, so screenshots are taken inside the app
   (`SHOT_DIR=... open ...`, `RepaintBoundary.toImage`) → `shots/flutter_t{5,22,30,50}.png`. Not used in bench runs.
6. Small: `uploadUnskinnedAttributes` is internal (analyzer warning) → used the public `MeshGeometry.fromArrays`.

Build/run attempts: first frame on screen after **4** macOS builds/launches (attempts 1-3 hit problem 2);
a clean full bench after **~14** macOS release builds and ~12 runs, most of them spent on problem 3.
Total wall time for this engine: about **76 minutes** (11:31-12:47).

## What I could not do or measure
- No run on Android or iOS (no emulator or phone in this task): no Android frame times, no proof that Flutter GPU draws on
  Vulkan or GLES, no measurement on the 32-bit moto e15.
- VSync cannot be turned off, so desktop numbers are "frames hit 120 Hz" plus the per-frame work time, not an
  uncapped fps.
- GPU time per frame: flutter_scene reports `null` GPU timings ("until the engine exposes timestamp queries");
  `rasterDuration` is the raster-thread CPU time, not GPU time.
- Toolchain install time: the Flutter SDK was installed before this study.
- Rule followed: nothing was installed into the Android SDK; everything needed (build-tools 36.x, platform 36,
  NDK 28.2.13676358) was already in `~/Library/Android/sdk`.

## Licence and cost (checked 2026-12-20)
- Flutter: BSD 3-Clause, free, no royalties, no splash screen, no seat fees.
  https://github.com/flutter/flutter/blob/master/LICENSE
- flutter_scene / scene3d / scene_core: MIT, free. https://github.com/bdero/flutter_scene/blob/master/LICENSE
  (it bundles Draco and Basis Universal under Apache 2.0, see its THIRD_PARTY_NOTICES.md).
- Flutter GPU is part of the Flutter engine (same BSD licence). It is still marked experimental and off by default.

## Round 2 (SPEC_V2, 21 December 2026)

Scripts: `build_v2.sh` (APKs into `out/v2/`, git-ignored), `bench.sh` (macOS, writes `results_v2/flutter-macos.json`,
`SHOT_DIR=... ./bench.sh --no-build` for pictures; pictures of this round: `shots/v2/flutter_t{6,28,50}.png`).

### What changed
- **Flowers**: `lib/flora.dart` is now a line-by-line port of `godot/flowers.gd` `_make_mesh()` at scale 1.0: 160 triangles
  (60 stem + 12 leaves + 16 centre + 72 petals), Godot's per-triangle normals and its four tints; placed on the surface
  (no sink). Terrain at the end of second 60 is 97,612 triangles, so **triangles = 97,612 + 2,000 x 160 = 417,612**
  (keeper not counted).
- **Material**: terrain and keeper are `PhysicallyBasedMaterial` with roughness 1, metallic 0, `specular = 0`. The flower
  `.fmat` has roughness 1, metallic 0 but **no specular switch**: setting `material.specular = 0.0` in the `.fmat` fragment
  made the macOS app segfault at the first frame (no log, exit 139; found by bisecting, removing that one line fixed it).
  The lantern keeps an emissive of its own colour.
- **Sun and shadows**: `a = 2*pi*t/60`, direction to the sun `(-sin a, cos a, 0)`, day = `dot(sun, keeper up) > 0.001`. By day
  the sun `DirectionalLight` is in the scene with one cascade, 2048^2 map, 50 m shadow distance, `bilinearPcf` (4 taps),
  softness 0; at night `scene.directionalLight = null` (no light, no shadow pass). Terrain and keeper cast and receive,
  flowers receive only (`shadowCastingMode = off`), the lantern casts none. The no-shadow APK sets `castsShadow: false`
  from `--dart-define=SHADOWS=false`. Sky and fog colours still ease over +-0.1 around the horizon (only looks).
- **Frame time**: wall-clock difference between successive `onTick` starts read from a monotonic `Stopwatch` (not the
  engine's delta). `build_ms` and `raster_ms` (FrameTiming) are extra fields. Percentiles for all / day / night / dig
  (scene 20..36 s). Seconds 0..2 of minute 1 are left out.
- **Dig latency (repaired)**. The old number was wrong because it looked up `FrameTiming` by
  `PlatformDispatcher.frameData.frameNumber`, which is not the `FrameTiming.frameNumber` counter, so it picked a different
  frame (that is why the UI part could be negative). Now: the clock starts right before `carve()`, and stops at the start
  of the first frame after the frame whose tick applied the last re-meshed chunk (that frame drew the mesh); frames =
  frame starts in between. In addition `dig_latency_raster` = from the same start to `rasterFinish` of the frame that
  drew the mesh. The frame is found without frame numbers: the tick instant (`Timeline.now`) lies inside that frame's
  FrameTiming build phase (same monotonic clock). Proof on macOS: 7,185 of 7,186 ticks fall inside exactly one
  FrameTiming build interval (the one that did not is the minute's first). Caveat: `rasterFinish` is when the raster
  thread finished recording/submitting, not when the GPU finished, so it is a lower bound of "on screen".
  The first, rule-following value is the one to compare across engines.
- **Whole screen**: probable cause of the ~10 % black bars is the display cutout (notch) and system bars: a landscape
  window letterboxes the cutout side by default. Fixes: `windowLayoutInDisplayCutoutMode = shortEdges` in
  `res/values-v28` and `res/values-night-v28` (both themes), `SystemUiMode.immersiveSticky` at start, no `Scaffold` padding
  (the HUD and the button sit in a `SafeArea` so they are not under the notch). **Not verified on a device** (no phone):
  the app logs `size` (render target = layout size x devicePixelRatio, render scale 1.0) and `screen` (physical size) in
  every result, so the coordinator can compare them.
- **Loop**: after 60 s scene time returns to 0, the keeper restarts, the 60 digs run again at the same places (carving
  changes nothing, the re-mesh is still done). Never quits on Android; on macOS it quits after `STUDY_MINUTES` (default 1).
- **Log lines**: `STUDY_WORLD_READY` (first tick with the world), `STUDY_T 6/28/50`, `STUDY_RESULT <minute> <part>/<parts> <json>`
  (600 characters of JSON per line). `STUDY_ERROR` is not emitted: Flutter has no cheap global hook in this app; an uncaught
  Dart error shows in logcat as a normal Flutter error.

### Which graphics API Impeller really uses
- The app **cannot know it**: Flutter GPU only exposes capabilities. `api` in the result is an inference
  (`GpuContext.doesSupportFramebufferRenderMipmap`: documented true on Metal and Vulkan, false on GLES) and is `metal` on
  macOS. The authoritative line is Impeller's own, in logcat (tag `flutter`): `Using the Impeller rendering backend (Vulkan).`,
  `(Vulkan with ...)` or `(OpenGLES).` (`android_context_vk_impeller.cc`, `android_context_gl_impeller.cc`). On macOS it printed
  `Using the Impeller rendering backend (MetalSDF).`.
- **The manifest key**: `io.flutter.embedding.android.ImpellerBackend`, values `vulkan` or `opengles`
  (`FlutterEngineFlags.java`, `--impeller-backend=`; engine switch in `shell/common/switches.cc`).
  **It only works in debug and profile builds.** `flutter_main.cc` `SelectedRenderingAPI` reads it inside
  `#ifndef FLUTTER_RELEASE` ("Debug/Profile only functionality"); a release build always uses autoselect: Vulkan, falling back
  to OpenGLES when Vulkan cannot be created (emulators, Huawei, MediaTek before API 32, a list of Exynos boards).
  So: `flutter-vulkan-*.apk` are **release** (autoselect; Vulkan on a phone that can, which is not forced), and
  `flutter-opengles-*.apk` are **profile** builds (AOT, same Dart code, but `debuggable="true"` in the manifest, a VM
  service snapshot and a bigger APK) because that is the only way to force OpenGLES. They are not "release". Their result
  says `"build":"profile"`. A release GLES number would need a phone where Vulkan fails. Whether the profile overhead
  is visible in frame time is unmeasured.

### APKs (armeabi-v7a unless noted, signed with Android's debug key; verified with apksigner, minSdk 24)
| file | build | bytes |
|---|---|---|
| out/v2/flutter-vulkan-shadows.apk | release | 20,885,219 |
| out/v2/flutter-vulkan-noshadows.apk | release | 20,885,219 (same size, different content) |
| out/v2/flutter-opengles-shadows.apk | profile | 29,313,315 |
| out/v2/flutter-opengles-noshadows.apk | profile | 36,900,554 |
| out/v2/flutter-arm64.apk | release, arm64-v8a | 23,416,715 |

### macOS bench (release, 1280x720 at pixel ratio 1, 58 s measured, `results_v2/flutter-macos.json`)
Load average was **~540** (other sessions' builds) during the run, so tails are inflated; vsync cannot be turned off, so
p50 = 8.33 ms is the 120 Hz display. all p50/p95/p99/max = 8.33 / 8.88 / 10.97 / 21.85 ms; day 8.33 / 8.81 / 10.92 / 21.85;
night 8.34 / 8.99 / 11.10 / 17.52; dig window 8.34 / 8.99 / 11.25 / 17.52. FrameTiming build p50 2.30 ms, raster p50 0.73 ms.
Dig latency (rule): avg 18.08 ms, max 33.49 ms, 2.18 frame starts (60 digs); to rasterFinish: avg 13.20 ms, max 26.57 ms.
Triangles 417,612. draws 92 (max 197). RSS peak 214 MB. world build 401 ms. An earlier run on the same code at lower
load: dig 19.3 ms avg, night max 58 ms (the first dusk, when the light leaves the scene, once cost a long frame). Pictures
at 6, 28 (night, keeper at the top, tunnel being dug) and 50 s look right: bars none, HUD top left, button bottom right.

### Open problems
- No Android run: black bars, API in use, 32-bit behaviour and Impeller GLES on the phone are unverified.
- Removing and re-adding the sun light may compile a shader variant at the first dusk/dawn (one long frame seen once on macOS).
- The `flutter_gpu` import gives an analyzer info (`depend_on_referenced_packages`); it is an SDK package, nothing installed.
- On the second pass the keeper walks over the already dug top; the "standing" spot keeps the pre-dig radius, so the pass
  is not identical to the first one near seconds 17..20.

### Round 2b: why release falls back to OpenGLES, and the forced-Vulkan builds
Phone result (coordinator): Mali-G52, Android 14, the release "vulkan" build logs `Using the Impeller rendering backend
(OpenGLES)`, so those release builds measure OpenGLES. Renamed (copies, not rebuilt): `flutter-release-shadows.apk`,
`flutter-release-noshadows.apk` (20,885,219 bytes each) = the former `flutter-vulkan-*.apk`, which stay in place for now.
New: `out/v2/flutter-profilevulkan-shadows.apk` and `-noshadows.apk` (profile, armeabi-v7a, manifest `ImpellerBackend=vulkan`,
36,900,554 bytes each, debug key). Not run by me.

Where release can say no (paths under `~/sdk/flutter-3.47.8/engine/src/flutter/`; release autoselect, in this order):
1. `shell/platform/android/flutter_main.cc:283-301`: API level < 29 (`kMinimumAndroidApiLevelForImpeller`, line 34) or Vivante GPU
   goes to Skia GL (not our case, Impeller is running). The `vulkan` request is skipped in release (`#ifndef FLUTTER_RELEASE`).
2. `shell/platform/android/android_context_dynamic_impeller.cc`, `GetActualRenderingAPIForImpeller` (returns no Vulkan, so GLES):
   emulator (line 90), Huawei (96-100), **MediaTek with `ro.vendor.build.version.sdk` < 32** (83, 108-113: on Android 14 the
   vendor level can still be older, e.g. 30 or 31, and the Mali-G52 is common on MediaTek), a board name in `kBadSocs`
   (Exynos 78xx/79xx/8890/8895/96xx/98xx, rk30sdk; line 116), and `ContextVK` failing to create (line 140).
3. `impeller/renderer/backend/vulkan/context_vk.cc` fails when the device lacks what Impeller needs (needs Vulkan 1.1, line 223;
   "insufficient capabilities", line 187).
4. `shell/platform/android/android_context_vk_impeller.cc:66-70` + `impeller/renderer/backend/vulkan/driver_info_vk.cc:377-428`
   `IsKnownBadDriver()`: Pixel 10 old driver, **Adreno <= 650**, Huawei, Samsung Xclipse below Vulkan 1.3, **PowerVR below CXT**.
   **Mali is not on this block list in 3.47.8**, so a Mali-G52 is not blocked by GPU name.
So the block list is not what stops this phone; the likely causes are the MediaTek vendor-level rule (2), a `kBadSocs` board,
or a Vulkan device that fails `ContextVK::Create`. **I cannot tell which one without the phone's properties**:
`getprop ro.vendor.build.version.sdk`, `ro.vendor.mediatek.platform`, `ro.product.board`, and logcat `Known bad Vulkan driver`
(INFO) or the Impeller validation lines. Note the "Using the Impeller rendering backend (Vulkan)." line is printed in
`android_context_vk_impeller.cc:62` BEFORE `IsKnownBadDriver()` (line 66) is checked, so that line alone is not proof.
Forcing Vulkan (profile): `SelectedRenderingAPI` returns `kImpellerVulkan`, `CreateAndroidContext` then builds
`AndroidContextVKImpeller` directly and **skips the checks in 2** (emulator, MediaTek, board list). Only 3 and 4 still apply:
Mali is not in 4, so a refusal on this phone could only come from 3 (the device) and would be seen in logcat as a
Vulkan validation message, not from a block list.
