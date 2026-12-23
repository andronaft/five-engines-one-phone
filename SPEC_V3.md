# Round 3: the same scene, the same apps, a steady screen

Written on 22 December 2026, before the runs. The scene, the ports and the APKs are those of [round 2](SPEC_V2.md), not rebuilt.

**Why again.** In round 2 the phone moved between 60 and 90 Hz by itself, and not equally for all engines: Defold always ended a run at 90 Hz,
Godot and Bevy mostly at 60. A frame waits for the screen, so a part of the difference between engines could come from the screen.

**What changes**

1. The screen is held at 90 Hz (`peak_refresh_rate` and `min_refresh_rate`), and the old setting is put back after every turn. A run whose
   screen is not at 90 Hz just before and just after the minute does not count and is repeated, at most twice.
2. Day and night are reported apart: the shadow pass runs only by day, and one median over both describes neither.
3. The average number of frames per second over the whole minute (frames / seconds) stands next to the medians. It is not bent by a mix of two speeds.
4. The order is shuffled again, with a new seed (20261222). Six main builds with and without shadows, five runs each; control builds, three runs each.

**What we say in advance**

- 90 Hz means steps of 11.1 ms. A build that sits on 11.1 ms may be faster than the screen; we call that "at least 90".
- Two builds whose ranges over the runs overlap, or whose values are less than one screen step (11.1 ms) apart and both paced by the screen, are a tie.
- If round 3 does not confirm a claim of round 2, the claim goes, also when it was the headline.

## Added on the way (22 December, after the first 8 runs with a result, all others still to come)

- **Godot with Vulkan does not hold 90 Hz, and the phone is not the cause.** All three of its runs so far started at 90 Hz and ended at 60. A trial
  run that does not count showed why: Godot turns on Android's frame pacing (Swappy) for Vulkan, even with vsync off in the project. About
  20 s after the start the app's rate was 20 and then 22.5 frames per second, and the screen went to 60 Hz and back. No other build did this.
  It is what a developer gets by default, so these runs **do count**, against rule 1, and the article must say so.
- **New builds `godot-vulkannopacing-shadows` and `-noshadows`:** the same project with
  `display/window/frame_pacing/android/enable_frame_pacing=false`, five runs each like the main builds. Rule 1 holds for them in full.
  If they are as fast as OpenGL, the claim "Vulkan is slower than OpenGL here" becomes "Godot's default frame pacing is slower here".
- Runs that gave no result because of the runner (a second installation, Play Protect's question) stay in the file as empty lines.
  Where one run has several good results, the first counts.

## The flowers, and the second start (22 December, evening; written before these runs)

A critical reading of the article found two things we had not controlled:

- **Defold and Bevy skip the flowers outside the camera's view, three.js, Godot and Flutter draw all 2,000.** Both ways are what the engine does by
  itself with the way we placed the flowers, but the work is not the same. New control builds `defold-allflowers-*` and `bevy-gles-allflowers-*` draw all
  2,000 in every frame, nothing else is changed. They run five times each, shuffled with new runs of the four normal builds, as round `v3b`, seed 20261223, at 90 Hz, by the rules above.
- **What we will write:** if a build with all flowers has a lower average number of frames, outside the range of its normal build, that number goes into the
  main table's place in the article (all engines then draw the same flowers), with the normal one named beside it. If not, we say the flowers do not explain the lead. Defold sits at the limit of the screen,
  so a cost can also hide there; then the slow frames (1 in 20, 1 in 100) are what we can compare.
- **Every run so far started right after a new installation.** So "start to whole planet" is a first start. Mode `start` of `tools/phone_v2.py` installs each main build
  (shadows), starts it, and starts it three more times without a new installation; all of it twice.

### Round 3c, the other way round (added when the first pictures of the all-flowers builds showed Defold at 58 frames a second instead of 91; before any 3c run)

The flowers clearly matter, so "all engines draw all 2,000" is only half an answer: nobody would ship that. In new builds three.js, Godot and Flutter skip the flowers out of view as well:

- `threejs-webgl2-culled-*` and `godot-gles-culled-*`: the flowers are split into 96 patches of ground (about 20 flowers each), and the engine skips the patches out of view. This is the ordinary
  way, because neither engine skips single instances of one instanced mesh.
- `flutter-vulkan-culled-*`: the engine's own switch, `cullInstances: true`, flower by flower.
- `godot-glesown-culled-noshadows`: Godot with Defold's light and the patches. A control, to see how much of the gap to Defold the shader and the flowers explain together.

Five runs each, shuffled, round `v3c`, seed 20261224, 90 Hz, same rules.

**The main table of the article** then compares the builds that skip the flowers out of view: Defold and Bevy as measured in rounds 3 and 3b, and the new builds of the other three. **Next to it** stands the
row with all 2,000 flowers drawn. If skipping makes a port slower, the article says so, and its better build is not swapped in quietly.

### Round 3d, frame pacing again and memory (added after the 3c pictures, whose counters showed Godot at 54 to 64 frames a second instead of 25 to 30; before any 3d run)

What we measured about Godot's frame pacing was measured on a scene that Godot could draw at 28 frames a second. With the flowers out of view skipped the scene is much lighter, so the finding must be tried again there:

- `godot-vulkan-culled-shadows` (frame pacing as it comes) and `godot-vulkannopacing-culled-shadows`, five runs each, shuffled together with new runs of `godot-gles-culled-shadows`. Round `v3d`, seed 20261225, 90 Hz, same rules
  (the build with frame pacing is excused from the 90 Hz check, as before).
- Memory of the five shadow builds that skip the flowers, three runs each, in one round.

**What we will write:** the Godot table shows both scenes. If frame pacing costs nothing on the lighter scene, the article says that the finding holds only for a scene the phone cannot draw fast enough.
