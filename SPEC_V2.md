# Round 2 rules: the same work in every engine (21 December 2026)

Two critics compared the first round line by line and found that the ports did not do the same work (different sun
direction, different shadow rules, different materials, different dig timers). `SPEC.md` stays the scene; this file
overrides it where they differ. Anything an engine cannot do is written into its `NOTES.md` under "Round 2" and into the
`notes` field of its result. No number is ever filled in by guess.

## Scene
1. **Sun**: `a = 2*pi*t/60`, direction TO the sun = `(-sin a, cos a, 0)`. **Day** = `dot(sun, keeper up) > 0.001`. By day
   the sun light and its shadow pass are on; by night the sun light AND its shadow pass are off (no hidden cost).
   This gives about 60 % day in seconds 2..60 (night about 17.5 to 40.7 s).
2. **Shadows**: one orthographic directional map, 2048 x 2048, one cascade, box of +-25 m around the keeper (or the
   engine's nearest setting, 50 m shadow distance). Terrain and keeper cast and receive; flowers receive only.
   The lantern casts none. Simplest filter the engine has (hard or one PCF step).
3. **Material**: matte diffuse only (Lambert, or PBR with roughness 1, metallic 0 and specular off where possible).
   Same colours as SPEC. No tone mapping, no MSAA, no post effects.
4. **Flowers**: scale 1.0 (height as modelled), exactly 160 triangles each: the mesh of the Godot port
   (`godot/flowers.gd`) without its 1.5 scale. 2,000 of them, one instanced draw.
5. **Triangles** at the end of second 60 must be equal in every port. Find and fix any difference.
6. **Resolution**: the full screen, no black bars, render scale 1.0. Log the real size of the render target.
7. After second 60 the scene **starts again and never quits by itself** on Android: scene time returns to 0, the digs are
   repeated at the same places (the carve changes nothing the second time, the re-mesh is still done). The keeper starts again.

## What is measured, and how
- **Frame time**: wall-clock difference between the starts of two successive frames, monotonic clock. Not the engine's
  smoothed or vsync-snapped delta. Seconds 0..2 of the first minute are left out. V-sync: ask for off; write down whether
  the screen still limited the frame rate.
- **Dig latency**: starts immediately BEFORE the carve (carving is part of the cost); stops at the START of the first frame
  after the frame that drew the new mesh. Report ms and the number of frame starts in between. Same rule everywhere.
- **Percentiles**: p50, p95, p99, max over all frames; the same four for the day frames, the night frames, and the digging
  window (scene seconds 20..36).
- **World ready**: print `STUDY_WORLD_READY` in the first frame in which the whole planet has its meshes and is drawn. The bench
  clock starts there. The outside script takes logcat time minus launch time, so it is the same clock for every engine.
- Nothing from outside runs during a timing run: no screenshots, no meminfo. Pictures and memory come from separate runs.

## Output (Android log; every line shorter than 900 characters)
- `STUDY_WORLD_READY` once.
- `STUDY_T 6`, `STUDY_T 28`, `STUDY_T 50` in the first minute, when the scene clock passes those seconds (screenshots wait for them).
- At the end of every minute: `STUDY_RESULT <minute> <part>/<parts> <json text>`; the parts joined give one JSON object:
  `{engine, version, variant, build ("release"), api (what really draws: "vulkan", "gles3", "webgl2"...), minute, frames, seconds,
  size: [w, h], all: {p50,p95,p99,max}, day: {...}, night: {...}, dig: {...}, dig_latency: {avg_ms, max_ms, avg_frames, n},
  triangles, world_build_ms, shadows (bool), notes}`.
- On an unhandled error: `STUDY_ERROR <text>` with the complete text.

## Builds
- **Release** build of the engine (release template, `--release`, assembleRelease, bob `--variant release`), 32-bit
  (armeabi-v7a), signed with Android's ordinary debug key so it can be installed. Not debuggable. No other keys.
- Two APKs per renderer: `out/v2/<engine>[-<api>]-shadows.apk` and `out/v2/<engine>[-<api>]-noshadows.apk`. Compile-time
  switch, everything else identical. Every script needed to build them is `build_v2.sh`.
- Also the release size for arm64-v8a alone: `out/v2/<engine>-arm64.apk` (one is enough).
- Second renderer, the same chance for everybody: Godot Vulkan Mobile and OpenGL; Bevy Vulkan and GLES; Flutter Impeller Vulkan and
  Impeller OpenGLES; three.js WebGL2 only (WebGPU if the WebView has it); Defold's Vulkan and OpenGLES adapters if both exist for armv7.
