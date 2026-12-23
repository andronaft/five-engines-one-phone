# Bevy entry: "Lantern Planet mini"

Engine: **Bevy 0.20.1** (latest on crates.io on 2026-12-20), Rust 1.100.0 stable (already installed; Bevy 0.20.1
needs 1.97.1, so no `rustup update`). Renderer: wgpu 30 (Metal on macOS, Vulkan/GLES on Android). Built on an
M1 Max MacBook Pro (64 GB), macOS 26.6.2.

Files: `src/lib.rs` (app, bench, scene), `src/mesher.rs` (density grid, surface nets), `src/noise.rs` (port of
common/noise.md), `src/flower.wesl` and `src/sky.wesl` (shaders), `bench.sh`, `build_android.sh`,
APKs in `out/` (git-ignored).

## Result (desktop, `../results/bevy-macos.json`)

| metric | value |
|---|---|
| frames counted (2-60 s) | 3207 |
| frame ms p50 / p95 / p99 / max | 16.67 / 24.43 / 34.44 / 5485.6 |
| startup (main() to first frame submitted) | 3228 ms (518-598 ms in two offscreen runs, see below) |
| density grid (2.1 M points, parallel) | 11.5 ms |
| world mesh (193 chunk tasks, 190 non-empty) | 13.6 ms |
| terrain triangles at start / end | 96,476 / 97,612 |
| flowers | 2,000 x 192 triangles = 384,000 |
| dig latency avg / max / frames | 37.1 ms / 131.7 ms / 1.98 |
| memory RSS peak / end | 273.7 MB / 228.3 MB |
| meshing off the main thread | yes (AsyncComputeTaskPool) |
| sun shadows | yes (cascaded, 2 cascades to 60 m) |

**Big caveat: the screen of the Mac was locked for every run** (checked with `CGSessionCopyCurrentDictionary`,
`CGSSessionScreenIsLocked = 1`; nobody had touched the machine for 40 min). macOS throttles presentation of a
window nobody can see: the frame time sits at 16.67 ms (60 Hz) even with `PresentMode::AutoNoVsync`, with
multi-second stalls (the 5.5 s max frame, the 3.2 s startup). **These frame times are not a valid vsync-off number.**
Re-run `./bench.sh` with the screen unlocked and the window in front; it records the lock state in `notes`.
Grid, meshing, triangle counts and memory are unaffected by this.

`chunks_meshed` is 190, not the "about 300" in SPEC.md: 193 of the 512 chunks have both solid and air points, 3 of
them produce no faces. A sphere of radius ~50 m only touches ~190 16 m cubes, so 300 looks like a rough estimate
in the spec; other engines should land on the same 190-193 if they use the same rule.

## How each SPEC item was done

- **Noise**: `src/noise.rs`, i32 wrapping arithmetic. Verified two ways: a unit test (`cargo test --release --lib`)
  compares all six values to 1e-6 *and* the printed text byte-for-byte with `common/vectors.txt`;
  `lantern_bevy --noise-check | diff - ../common/vectors.txt` (run by bench.sh) prints nothing. Both pass.
- **Grid**: 128^3 f32, filled in 128 x-slabs on Bevy's `ComputeTaskPool` (11.5 ms).
- **Meshing**: surface nets, one vertex per crossed cell (mean of the edge crossings), quads across crossed
  edges owned by the chunk, 2 triangles each, flat shaded (non-indexed, own normal per triangle), vertex colour
  by radius. Each task gets an 18^3 copy of the points it needs, so the main thread can keep editing the grid.
  Tasks run on `AsyncComputeTaskPool`, are polled with `check_ready` every frame and become `Mesh` assets with
  `RenderAssetUsages::RENDER_WORLD` (no CPU copy kept). **Threads for meshing: yes.**
- **Digging**: 60 digs at 20 + 0.25 k s, centre lerped (0,50,0) to (0,20,12) over k/59. Every chunk whose
  point range [c0-1, c0+16] overlaps the changed points is re-meshed. Latency is
  measured from the dig call to the end of the render-world `Render` system set of the frame whose extract
  carried the last re-meshed chunk (a `RenderApplied` value extracted into the render world; the render thread
  stamps the time into a shared `Arc<Mutex>`). That is "commands submitted to the GPU", not scan-out. Bevy
  renders frame N while the main world runs N+1 (pipelined rendering), hence ~2 frames.
- **Keeper**: cone/head/lantern with a point light (range 6 m, #FFD6A0, no point shadows). Walks the great
  circle in the XY plane at 3 m/s, arranged so it is at the top at t = 20 s. Ground snap marches the density
  along -up in 0.1 m steps from r = 58. *Interpretation*: from 20 to 35 s it keeps the spot it snapped to at
  20 s. The tunnel starts exactly under that spot, so snapping every frame dropped the keeper (and the camera
  6 m behind it, inside the rock) into the shaft. Other engines should do the same or say what they did.
- **Camera**: 6 m behind, 2.5 m above in the keeper's frame, looks at the head, up = keeper up, 60 degrees
  vertical FOV, MSAA off.
- **Sun/sky**: directional light turning round Z once per 60 s from overhead, illuminance and ambient fade with
  the sun's elevation over the keeper's horizon; distance fog (linear 35-140 m, colour = horizon); sky = an
  inside-out sphere around the camera with a small custom material (`sky.wesl`) lerping horizon -> zenith along
  the keeper's up, both colours lerping to the night pair. Tonemapping off so the sky hex colours come out as
  given.
- **Flowers**: one shared mesh (stem 80 + 6 petals 96 + heart 16 = 192 triangles), one
  `ExtendedMaterial<StandardMaterial, FlowerExt>`, 2,000 entities, each with a `MeshTag` = tint | index << 2.
  The vertex stage (`flower.wesl`) reads the tag with `mesh_functions::get_tag`, tints the white petal
  vertices from a 4-colour palette and adds `0.05 * height * sin(time * 2 + phase)`. This is **Bevy's automatic
  instancing** (same mesh + material + pipeline -> one bin, drawn as one indirect draw whose instance count is
  the number of visible flowers; GPU preprocessing does the culling). No custom instancing pipeline was needed.
  Bevy reports no draw-call counter, so I counted its `Opaque3d` binned phase in the render world: at most
  **4 multi-draw batch sets, 0 plain batchable bins, 0 unbatchable entities** (terrain, flowers, keeper parts,
  sky). Each set is one `multi_draw_indirect` call; inside it there is one indirect draw per distinct mesh
  (each terrain chunk is its own mesh; all 2,000 flowers are one). wgpu on Metal executes a multi-draw as a loop
  of indirect draws, so at the Metal level it is ~1 draw per terrain chunk + 1 for all flowers + 3 keeper + 1 sky,
  plus the shadow passes. `draw_calls` is `null` in the JSON because the engine does not report it.
  Flowers do not cast shadows (the shadow pass would use Bevy's default prepass vertex shader, without sway).
- **HUD**: Bevy UI text, top left, fps / frame ms / RSS MB, 4 times a second; a "Dig" node bottom right.
- **Memory**: process RSS. macOS: `task_info(MACH_TASK_BASIC_INFO).resident_size`; Android: `/proc/self/statm`.
- **Startup**: `FIRST_FRAME` = time from the first line of Rust `main()` to the end of the first render-world
  `Render` set. Process exec and dyld before `main()` are not included.

## Developer metrics

| metric | value |
|---|---|
| Rust toolchain | already installed before this study (stable, ~/.rustup 599 MB with macOS targets) |
| Android Rust targets (aarch64 + armv7) | +275 MB in ~/.rustup, 8.8 s to install |
| Bevy and dependencies download (`cargo fetch`) | +107 MB in ~/.cargo/registry, 39 s |
| cargo-apk 0.10.0 (`cargo install`) | +31 MB registry, 3.6 MB binary, 20 s |
| `target/` after desktop + 2 Android ABIs | 11 GB (release 2.5 GB, aarch64-android 5.7 GB, armv7 1.9 GB) |
| Lines written (wc -l) | 1,554: lib.rs 1,076, mesher.rs 248, noise.rs 76, flower.wesl 37, sky.wesl 21, scripts 45, Cargo.toml 50 |
| Desktop cold build, `--release` | 486 s (8 min 6 s) for Bevy + all dependencies; our crate ~9 s on top |
| Desktop incremental (one-line change) | 9.0 s |
| Android arm64 cold (opt 3, codegen-units 16, no LTO) | 325 s |
| Android arm64 incremental (one-line change) | 15 s (10.5 s compile + packaging) |
| Android arm64 rebuild with fat LTO, codegen-units 1, strip | 381 s |
| Android armv7 cold (fat LTO, strip) | 338 s |
| APK arm64-v8a | 172 MB without strip/LTO; **68.0 MB** with fat LTO + strip (one ABI per APK) |
| APK armeabi-v7a | **44.5 MB** (fat LTO + strip) |
| Desktop binary (release, not stripped) | 136 MB |

All build times are wall clock on the M1 Max through `_tools/heavy.sh` (which may wait for a free slot; it did
not wait noticeably here). The APK stores the `.so` uncompressed (cargo-apk default); gzipped it is 22.8 MB
(arm64) and 21.5 MB (armv7), which is roughly what a store download would be.

- **armeabi-v7a (32-bit ARM, moto e15)**: **yes, it builds** (`armv7-linux-androideabi`, NDK 28.2, min SDK 26).
  Not run on a device (not allowed in this phase).
- **Android runtime**: not run. The APK writes `bevy-android.json` into the app's internal data dir and also
  prints the whole JSON as one `BENCH_JSON ...` line to logcat (tag RustStdoutStderr / bevy). Present mode on
  Android is AutoVsync (spec only asks for vsync off on desktop).
- **iOS**: not attempted. It would need `rustup target add aarch64-apple-ios` plus an Xcode project wrapper;
  the coordinator asked not to install further SDK pieces, so I stopped there. Bevy documents iOS as supported
  (examples/mobile in the Bevy repo); unverified here.
- **Licence and cost**: MIT OR Apache-2.0 (crate metadata of bevy 0.20.1, `cargo info bevy`, checked 2026-12-20;
  source https://github.com/bevyengine/bevy). No royalties, no splash screen, no seat fees, no account.

## Android build: what worked

`build_android.sh` = cargo-apk 0.10.0 with NativeActivity (`bevy` feature `android-native-activity` on the
android target only), NDK 28.2.13676358, build-tools 36.1.0 and platform android-35, all already in
~/Library/Android/sdk. Nothing was installed into the Android SDK. No Gradle, no Java code.

cargo-apk refuses to build a `--release` APK without a configured release keystore. I did not create or
configure one. Instead the `dev` profile in Cargo.toml is made release-equivalent (opt-level 3, no debug
assertions, fat LTO, codegen-units 1, strip), and cargo-apk signs dev builds with the standard debug key
(~/.android/debug.keystore, which already existed). So the APKs are optimised builds signed with a debug key.

## Problems log (honest)

Wall clock from start to this note: 11:31 to 12:25, about **55 minutes** (of which ~25 min waiting for builds).

| # | problem | time lost | fix |
|---|---|---|---|
| 1 | My first build started before lib.rs existed, failed at the last crate. | 0 (deps were built anyway) | The 486 s it took is the cold dependency build. |
| 2 | Edition 2024 reserves `gen`; I used it as a field/variable name in ~20 places. | 1 min | renamed. |
| 3 | Bevy 0.20 shaders are WESL. A plain `.wgsl` file is loaded as-is and cannot `import` Bevy's mesh functions, so the "custom vertex shader in WGSL" is written in WESL (a WGSL superset: `import bevy_pbr::render::{...}`, `@if(...)`). Learned by reading the bevy_pbr sources, since my knowledge of Bevy predates 0.20. | 10 min reading | `flower.wesl`, `sky.wesl`. |
| 4 | Shaders embedded with `embedded_asset!` were "Path not found": the material plugins request their shaders while they build, before my registration ran. | 5 min | register the embedded shaders before adding `MaterialPlugin`s. |
| 5 | Screen locked: `screencapture` failed, window screenshots came out black, frame times capped at 60 Hz with multi-second stalls. | 15 min | added in-engine screenshots (`SHOTS=3,22 SHOT_DIR=...`) and an `OFFSCREEN=1` mode that renders into a 1280x720 image to check the picture. The bench itself still runs in the window and its frame times are invalid until re-run unlocked. |
| 6 | `sysinfo` 0.39 returned 0 bytes RSS for its own process on macOS 26 (its `proc_pidinfo` path; a C test of the same call worked). | 8 min | read RSS directly (mach `task_info`, `/proc/self/statm`), dropped the dependency. |
| 7 | Keeper fell into the tunnel shaft and the camera ended up inside the planet at 20-35 s. | 5 min | keeper keeps its 20 s spot while standing (see Keeper above). |
| 8 | Sky gradient had a visible kink (sqrt). | 1 min | smoothstep. |
| 9 | cargo-apk `--release` needs a release keystore. | 2 min | release-equivalent dev profile, debug key (see above). |
| 10 | First APK was 172 MB: a 189 MB unstripped `.so` (Bevy default features, no LTO), stored uncompressed. | 13 min of rebuilds | fat LTO + strip: 68 MB / 44.5 MB. Trimming Bevy features (audio, gltf, picking, animation...) would shrink it more; not done, to keep "default Bevy" comparable. |

Attempts: first frame on the **3rd build / 1st run** (flowers and sky missing until fix 4). A complete 60 s bench
JSON on the **2nd run**; the JSON in results/ is from the **5th run** (`bench.sh`), after fixes 4-8. About 10
desktop builds and 4 Android builds in total.

## Could not do / not measured

- Valid vsync-off desktop frame times (screen locked; see top). Re-run `./bench.sh` unlocked.
- Android frame times, memory, startup: no device or emulator allowed in this phase. APKs are ready in `out/`.
- iOS build (would need another Rust target installed).
- An engine-reported draw-call number (Bevy has none; see Flowers for what was counted instead).
- GPU time per frame (Bevy's `RenderDiagnosticsPlugin` could give pass timings; not wired up).

---

# Round 2 (SPEC_V2, 21 December 2026)

Build: `./build_v2.sh` -> `out/v2/bevy-{vulkan,gles}-{shadows,noshadows}.apk` (armeabi-v7a) and `out/v2/bevy-arm64.apk`
(Vulkan, shadows). Nothing below was run on a phone by this agent; the coordinator runs the phone.

**Correction of round 1:** "Vulkan/GLES on Android" above is wrong. Bevy 0.20.1 compiles only wgpu's Vulkan backend for
Android, so the round 1 APK had no OpenGL ES to fall back to.

## The crash on the moto e15

Facts:
- The first panic line of run 1 points at `wgpu-hal-30.0.2/src/vulkan/descriptor.rs:208:55`. That line is
  `Err(vk::Result::ERROR_FRAGMENTED_POOL) => unreachable!()` in `DescriptorAllocator::alloc`: the driver answered
  `VK_ERROR_FRAGMENTED_POOL` to `vkAllocateDescriptorSets`, and wgpu 30's new allocator takes that answer for impossible.
- It is a known wgpu 30 bug on Mali: gfx-rs/wgpu issue #10263 (same line, a Bevy 0.20 development version, Mali-G76, not there with
  wgpu 29). Measured there: the pool fails after exactly 129 allocations although only 3-4 of its 64 sets are in use;
  the driver gives nothing back on `vkFreeDescriptorSets`, only on `vkResetDescriptorPool`.
- Fixed on wgpu's trunk by PR #10264. The copy for version 30, PR #11397, was still open on 2026-12-21, and it reports the
  panic with Bevy 0.20.1 on a Pixel 7 (Mali-G710) about 125 frames after the first. Bevy 0.20 needs wgpu 30;
  no 30.x release has the fix.
- Bevy's `prepare_mesh_view_bind_groups` makes 3 bind groups per view in every frame (`mesh_view_bindings.rs:1022-1032`).

Guess (not proven): the Mali-G52 driver of the moto does the same, and those per-frame bind groups use the pool up. The times
fit (panic 8.9 s after launch in run 1, window gone after 10.6-10.7 s in runs 2 and 3). Which bind group hit it on the moto is
unknown, because only the first line of the panic was kept.

Workaround: **none among Bevy's settings.** Features, limits, present mode, GPU preprocessing, indirect drawing, bindless and
`WgpuSettingsPriority` do not change those per-frame bind groups (0.20.1 has the priorities Functionality, WebGPU and WebGL2,
no "Compatibility"). The Vulkan APKs are therefore stock Bevy and **will probably panic again**, now with the complete
text in the log. A real fix is wgpu-hal with PR #10264 through `[patch.crates-io]`, or wgpu 30.0.3 if it comes; not done,
because it is a patched dependency and not a setting. wgpu's GL backend has no descriptor pools, so the GLES APKs cannot
meet this bug.

## The window that closed 5-10 s after launch

Most likely the same panic: android-activity catches the unwinding of `android_main` and finishes the activity, so the window
closes while the process stays alive (it matches the memory readings taken after the window was gone). bevy_winit
handles suspend and resume itself (it drops the surface and makes a new one). Added anyway: the bench clock stops during a suspend,
`STUDY_LIFECYCLE` lines for every change, `config_changes` wide enough that Android does not restart the activity,
updates go on without focus, the screen stays on. Not tested on Android.

## The GLES build

- `Backends::GL`, no optional wgpu features, WebGL2-level limits (textures to 8192, uniform bindings to 64 KiB). Bevy then
  takes its own fallbacks: CPU instead of GPU preprocessing, CPU light clustering, uniform instead of storage
  buffers (so the 2,000 flowers are several instanced draws, not one).
- wgpu's own `gles` feature would add a crate to Cargo.lock (`wgpu-core-deps-emscripten`, never compiled for Android). To add
  none, wgpu-hal's GL code is switched on through `wgpu-core-deps-windows-linux-android/gles`, which is in the lock already, and
  build_v2.sh passes `--cfg gles`, the only other thing the feature does.
- **V-sync cannot be switched off**: `gles/adapter.rs` in wgpu-hal 30.0.2 offers only Fifo outside Windows. Frame times of
  this build cannot go below the screen's refresh interval. The Vulkan build asks for Mailbox, then Immediate, then Fifo, and
  the result's `notes` say what it got.
- **One extra empty shadow pass by day**: wgpu's GL code guesses a texture's kind from its layer count; a shadow map with one
  layer becomes `GL_TEXTURE_2D`, but Bevy's shader reads an array texture. A spot light without brightness, 0.2 m range, makes a
  second layer. It draws nothing but clears 2048 x 2048. The same wrong guess for the unused point-light shadow cube is harmless;
  its error message (every frame) is switched off in the log filter.
- **One Bevy function is replaced**: Bevy's PBR shader always contains the lookup into the point-light shadow cube array. In
  GLSL that call needs `GL_EXT_texture_shadow_lod`; without the extension the shader does not compile, and Bevy quits with
  nothing drawn (seen on the Mac, see below; whether the moto's driver has the extension is unknown). No point light here
  casts a shadow, so the app replaces `sample_shadow_cubemap_hardware` by `return 1.0;` when Bevy loads the shader
  (`no_point_shadow_lookup` in lib.rs). A stock Bevy game on GLES would need the same trick on such a driver.
- Bevy's shaders also need cube array textures: OpenGL ES 3.2, or 3.1 with `GL_EXT_texture_cube_map_array`. On ES 3.0 the same
  shader fails with `CUBE_ARRAY_TEXTURES is required` (seen on the Mac with an ES 3.0 driver).

## The SPEC_V2 rules in this port

- **Sun** `(-sin a, cos a, 0)`; at night the light is hidden, so Bevy extracts no light and runs no shadow pass. With the
  keeper's 3 m/s on a 50 m radius the day rule gives night from about 16.8 to 41.4 s (calculated; SPEC_V2 says "about 17.5 to 40.7").
- **Shadows**: 2048 x 2048, one cascade, 50 m, `Hardware2x2`. Bevy fits the box to the part of the camera's view nearer than 50 m;
  it has no setting for a fixed box around the keeper. Flowers receive only; the lantern casts none.
- **Material**: roughness 1, metallic 0, reflectance 0. Bevy's diffuse term is Burley, not Lambert; there is no setting for that.
- **Flowers**: the mesh of `godot/flowers.gd` at scale 1.0, 160 triangles, 2,000 of them.
- **Triangles** at second 60: 97,612 terrain + 320,000 flowers = **417,612** (the keeper's 410 are listed apart).
- **Dig latency**: from just before the carve to the start of the first frame after the frame that drew the new mesh. Bevy draws
  frame N while the app already runs N+1 (pipelined rendering), so about 3 frame starts are normal.
- **Percentiles**: nearest rank, like Godot; all, day, night, dig window. Frame time = distance between frame starts on a monotonic clock.
- The scene repeats every 60 s and never quits on Android. In minutes 2, 3, ... the keeper comes to the shaft that is already
  there at about second 20 (same rule as the Godot port).
- **Errors**: the panic hook writes the complete text as `STUDY_ERROR` lines (at most 700 characters of text each), and so does
  every ERROR event of Bevy and wgpu (validation errors, lost device); a repeated message is muted after 4 times. Lines go straight to
  `__android_log_write`, tag `STUDY`, so they are out before a crash. Bevy quits by itself after a wgpu validation error.
- The black bars at the camera cutout in round 1 should be gone (`res/values*/styles.xml`: fullscreen theme, `shortEdges`). Not
  tested on a phone; check `STUDY_SIZE`.

## Checked on the Mac

The Mac was heavily loaded by other builds (load average 200 to 800), and the picture went to a 1280 x 720 image, not a window.
**The frame times of these runs are not results.** Pictures at 6, 28 and 50 s (and 14 and 44 s for the shadow) were looked at.

| run | outcome |
|---|---|
| Metal, shadows, 2 minutes | no errors, 417,612 triangles after both minutes, 60 digs in each, 228 re-meshed chunks a minute |
| OpenGL ES, shadows, 1 minute | no errors, same pictures as Metal including the keeper's shadow, 417,612 triangles; opaque pass at most 58 instanced batches (Metal: 4 multi-draw sets) |
| Metal, no shadows, 1 minute | no errors, no shadow at 44 s, 417,612 triangles |
| unit tests | 5 of 5 pass (noise vectors, 160 triangles, percentiles, log parts, memory) |

macOS has no usable OpenGL for wgpu. The ES run used ANGLE from the Android emulator's folder with the SwiftShader software
renderer (feature `angle`). wgpu treats ANGLE like WebGL and refuses one of Bevy's 12-byte uniform buffers there, so that
run used **a throw-away copy of wgpu-hal with its ANGLE check off**. The repository and the APKs use the untouched crate. It shows that the
shaders and the scene work on an ES 3.1 driver; it says nothing about the Mali driver or its speed.

Peak memory (RSS) in the Metal runs was 286, 476 and 1,125 MB. The spread is not explained (within the 1,125 MB run it did not
grow from minute 1 to minute 2); compare with the phone's own numbers.

## APKs (21 December 2026)

| file in `out/v2/` | bytes | native library, unpacked |
|---|---|---|
| bevy-vulkan-shadows.apk | 21,455,274 | 44,419,080 |
| bevy-vulkan-noshadows.apk | 21,455,274 | 44,419,112 |
| bevy-gles-shadows.apk | 21,684,650 | 44,811,192 |
| bevy-gles-noshadows.apk | 21,684,650 | 44,806,696 |
| bevy-arm64.apk (Vulkan, shadows) | 22,798,760 | 67,982,616 |

Release profile, fat LTO, one codegen unit, stripped, not debuggable, min SDK 26, signed with Android's public debug key (checked with
aapt2 and apksigner). They are half the size of the round 1 APKs because the release build compresses the library inside the
APK; the library itself is as big as before. Equal sizes of two files are padding; the files differ. First armv7 build of a backend: 920 s
(GLES) and 732 s (Vulkan) on the busy Mac, with waiting for a build slot; after a change in our own code 34 to 51 s.

## After the first phone run (moto e15, Mali-G52 MC2, by the coordinator)

- **GLES draws the right scene**, shadows included. **Both stock Vulkan builds panic** 2-3 s after `STUDY_WORLD_READY`, at
  `wgpu-hal-30.0.2/src/vulkan/descriptor.rs:208:55` ("entered unreachable code"), thread "Compute Task Pool". So the guess above
  about this driver is confirmed as far as the error code goes: it does answer `VK_ERROR_FRAGMENTED_POOL`. Which bind group ran
  into it is still unknown.
- **Harmless line at every start**: `STUDY_ERROR bevy_gilrs: Failed to start Gilrs. Gilrs does not support current platform.` Bevy's
  default features contain the gamepad library gilrs, which has no Android support; Bevy logs that as an error and goes on.

### The extra "vulkanpatched" build (NOT stock Bevy)

`./build_v2.sh vulkanpatched-shadows vulkanpatched-noshadows` -> `out/v2/bevy-vulkanpatched-{shadows,noshadows}.apk`. Same sources,
settings and package id, but wgpu-hal 30.0.2 comes from `patched/wgpu-hal`, where one file has the change of the open upstream
PR #11397 (see `patched/NOTICE`): on `VK_ERROR_FRAGMENTED_POOL` a pool without live sets is reset; any other is set aside until its last set
is freed, and another or a new pool is used. Only taking a new pool would not be enough: used-up pools would never come back.
The build has its own `Cargo.toml` and `Cargo.lock` in `patched/`, so the stock builds cannot pick it up; it is not in the default list.
The result says `"variant":"vulkanpatched-..."` and its notes begin with "NOT STOCK". 21,459,370 bytes each, checked with aapt2 and apksigner like the others. Its numbers must not be shown as Bevy's own.

### Why the HUD shows 33 ms without shadows and 22 ms with them at night

HUD (mean of the last 0.25 s) in the pictures of `results/v2/shots`:

| scene second | 6 | 28 (night) | 44 | 50 |
|---|---|---|---|---|
| gles-shadows | 38.86 | 22.08 | 36.54 | 38.51 |
| gles-noshadows | 25.03 | 33.21 | 32.95 | 33.02 |

From the code: **nothing in the port or in Bevy locks the no-shadows build to 30 fps.** Both builds ask for the same present mode
and get Fifo, use Bevy's default frame latency, update continuously, and have no frame limiter, sleep or frame-rate request to Android. The
switch changes only `shadow_maps_enabled` of the sun, the extra spot light of the GLES shadow build, and text in the result; at
night both lights are hidden, so the two builds do the same work there. wgpu's EGL code never calls `eglSwapInterval`, so EGL's
default of 1 holds: every frame waits for a screen refresh.

Guess: frame times then stick to multiples of the refresh interval. 33.3 ms is 2 refreshes at 60 Hz (or 3 at 90 Hz); 22.2 ms is 2 refreshes at
90 Hz and no multiple at 60 Hz. The flat 33 ms, day and night, fits a screen that ran at 60 Hz in that run and at 90 Hz in the other.
Android can change the rate by itself, for example some time after the last touch. To check: read the active refresh rate
(`dumpsys display` or `dumpsys SurfaceFlinger`) before and after each run, or fix it for all engines.

## Open

- Does the patched Vulkan build run through on the moto? Not known before the phone run.
- Suspend and resume on the phone.
