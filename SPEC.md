# The same demo in every engine: "Lantern Planet mini"

A slice of our game Lanternroot. It is small enough to build in a day in any engine and heavy in the ways
that matter for it: a voxel world that is re-meshed while you dig, many instanced plants, lights, a sky
and a character that walks on a round planet. Every engine builds **exactly this**, with the same numbers.

## The scene (all units metres, right-handed, Y up at the start)
1. **Planet**: a voxel density grid of 128^3 points with 1 m spacing, centred on the origin (grid index i = coordinate i - 64).
   Density at p = (50 - |p|) + 2.5 * fbm(p * 0.08). fbm = 2 octaves of 3D value noise, range -1..1;
   octave 2 has double frequency and half amplitude. Use the hash in `common/noise.md` so every engine makes
   the same planet. Solid where density > 0.
   Chunks of 16^3 points: 8x8x8 = 512 chunks. Every chunk that contains the surface gets a mesh at start
   (about 300 chunks).
2. **Meshing**: surface nets (one vertex per cell the surface crosses, quads across crossed edges, two
   triangles each), flat shaded: each triangle has its own normal, vertices are not shared. Vertex colour by
   radius: |p| > 49 grass #6FAE4E, 45..49 soil #8A5A3C, below that stone #6E7684.
   Meshing runs off the main thread if the engine allows it. Write down whether it did.
3. **Digging**: the bench digs a tunnel. Every 0.25 s from t = 20 s to t = 35 s (60 digs), carve a sphere of
   radius 2.0 m: set density to min(density, |q - c| - 2.0) for points q within 3 m. Centres run in a straight
   line from (0, 50, 0) to (0, 20, 12) (60 even steps). After each dig, re-mesh every chunk the sphere touched.
   Measure **dig latency**: the time from the dig call until the new mesh is on screen, in frames and in ms.
4. **Keeper**: a cone (radius 0.35, height 0.9, 12 sides), a sphere head (radius 0.22) and a small sphere
   lantern (radius 0.08). They are coloured #A32E52, #F2D2B6 and #FFD27A. The lantern carries a point light:
   range 6 m, colour #FFD6A0.
   The keeper walks on the surface along the great circle through (0, 50, 0) and (50, 0, 0) at 3 m/s.
   Its up vector is the normalised position. It snaps to the ground by marching the density along -up in
   0.1 m steps (no physics engine). From t = 20 to 35 s it stands still at the top and the tunnel is dug
   in front of it.
5. **Camera**: third person, 6 m behind and 2.5 m above the keeper (in the keeper's local frame), looking at
   the keeper's head. Field of view 60 degrees vertical.
6. **Light and sky**: a directional sun that turns round the Z axis once every 60 s, starting overhead.
   The sun casts shadows if the engine does that on mobile at all; write down whether it did.
   Ambient light. Distance fog. A sky gradient from the horizon colour #BFE3EE to the zenith colour #4A9BE0.
   At night (sun below the horizon) the sky colours lerp to #232F63 and #0A0F2E.
7. **Flora**: 2,000 flowers by GPU instancing, in one draw call where the engine allows it.
   Each flower is one shared mesh: a stem plus 6 petals, about 150-250 triangles.
   Place them on the surface at seeded random directions (common/noise.md, seed 7). The surface radius
   comes from a ray from the origin. Each flower gets its own tint from a 4-colour list.
   A wind sway in the vertex shader: offset = 0.05 * height * sin(time * 2 + instance phase).
8. **HUD**: one text line at the top left showing fps, frame ms and memory, refreshed 4 times a second.
   One button at the bottom right ("Dig") that does nothing in the bench.

## The bench (identical everywhere)
- Window or surface: 1280x720 on desktop, the full screen on Android. VSync OFF on desktop if the engine
  allows it (write down if not). MSAA off.
- It runs 60 s from the first frame, then quits by itself. Frames 0..2 s are warm-up and are not counted.
- Per frame, record the frame time (ms, from the engine's own delta or a monotonic clock).
- Write `results/<engine>-<platform>.json`:
  `{engine, version, language, platform, device, renderer, frames, frame_ms: {p50, p95, p99, max},
   startup_ms (process start to first frame, if measurable), world_mesh_ms (time to mesh all surface chunks
   at start), chunks_meshed, triangles_total, dig_latency: {avg_ms, max_ms, avg_frames}, mem_mb: {peak, end}
   (process RSS or the engine's own monitor; say which), draw_calls (if the engine reports them),
   threads_for_meshing (bool), shadows (bool), notes}`
- Startup: print `FIRST_FRAME <ms since process start>` on the first rendered frame if possible.

## Developer metrics (write them into `<engine>/NOTES.md`)
- Toolchain install size on disk (MB) and the time it took to install.
- Lines of code you wrote (`cloc` or `wc -l`, without generated files).
- Cold build time and incremental build time (a one-line change), desktop and Android.
- Android APK size (release if possible, else debug; arm64-v8a only and with armeabi-v7a if the engine
  supports 32-bit ARM). Can the engine target **armeabi-v7a** (our weak phone, moto e15, is 32-bit)?
- iOS: can it export? (Do not sign or upload anything.)
- Every problem you hit, how long it took, and what the fix was. Be honest: this goes into a published
  article. Record what you could NOT do or measure.
- Licence and cost (royalties, splash screen, seat fees), with a link to the source and the date.

## Rules
- Everything procedural: no downloaded models, textures or sounds.
- Heavy commands through `tools/queue.sh <command>`.
- Do not use any emulator or phone; Android runs happen later, in one go, by the coordinator.
- Do not create accounts, sign in anywhere, or publish anything.
