# One 3D scene, five engines, one cheap phone. How 2,000 flowers fooled us

Nobody who knows these engines well has reviewed the ports yet.

![Average frames per second of five engines on a moto e15, with and without shadows, with the flowers out of view skipped or drawn](img/phone-fps.svg)

The scene has 2,000 flowers, and most of them sit on the far side of the planet. three.js and Godot were drawing all of them. When we stopped that, three.js went from 40 to 83 frames a second and Godot from 28 to 58. The picture did not change.

We had almost published a bigger gap than that. Our Defold port already skipped flowers the camera could not see. The first three.js, Godot and Flutter ports did not. Defold looked more than twice as fast. With the same flowers drawn, it is still first, by less.

With shadows on, and with hidden flowers skipped, Defold has 89 frames a second and three.js has 83. The screen tops out at 90. Godot has 58, Bevy 37, Flutter 26.

Godot had a second problem. On Vulkan, Godot 4.8 turns on Android frame pacing by default. On this phone that gave 24 frames a second. With pacing off it gave 46, or 30 to 40 when the phone dropped the screen to 60 Hz. OpenGL gave 56.

We are staying with Godot. Speed is not the main reason.

This is one phone, one scene, and first ports. Another chip can change the order.

## Why we did this

We are making Lanternroot 3D. A small keeper walks around a round voxel planet, digs to its heart and grows flowers. The game was already in Godot when we ran this test. We were checking a choice we had already made.

A cube on an empty screen would not tell us much. The game needs meshes that change while you play, thousands of small plants, a sun that sets, and a cheap phone. The test scene has all of that, for 60 seconds:

- a planet of about 97,000 triangles, built on the phone;
- 60 digs, and every dig makes new meshes;
- 2,000 swaying flowers, all the same mesh;
- a day that turns to night and back, with one 2048 × 2048 shadow map by day and a lantern.

![The same two moments, second 44 (day) and second 28 (night), on the same phone in Defold, three.js, Bevy, Godot and Flutter](img/phone-same-moment.png)

The phone is a moto e15: Mali-G52, 1.8 GB of memory, 32-bit Android 14. We had no iPhone and no fast Android phone.

All ports end with the same 97,612 terrain triangles, draw the full screen and use the same clocks ([rules](../SPEC_V2.md)). All are release builds. Each ran five times, in shuffled order. We held the screen at 90 Hz, because this phone changes its refresh rate by itself.

## The flowers

2,000 copies of one flower are a normal case for instancing. You give the engine one mesh and a list of places, and it draws them with one command. That is what we did in three.js, Godot and Flutter. The engine treats that group as one object. If one flower is in view, it draws all 2,000, including the ones on the other side of the planet.

In Defold and Bevy each flower was its own object. Bevy checks each one and skips those the camera cannot see. Defold does the same when the render script passes the camera view, which its standard script and ours both do.

The pictures and the triangle counts looked the same. The difference was in the code. We then built every port both ways and ran them again:

| Frames per second, shadows on | Defold | three.js | Godot | Bevy | Flutter |
|---|---|---|---|---|---|
| All 2,000 flowers drawn | 65 (64–65) | 40 (40–41) | 28 | 23 (22–24) | 19 (19–20) |
| Flowers out of view skipped | **89** | **83** (82–83) | **58** (58–59) | **37** (36–38) | **26** (25–26) |

In three.js and Godot we cut the planet into 96 patches and gave each patch its own group of about 20 flowers. The engine can then skip a whole patch. That is 35 to 40 lines. In flutter_scene it is one switch, `cullInstances: true`.

If you use `InstancedMesh` or `MultiMesh` for grass, trees or stones all around the player, check this first. The real game already keeps its grass in patches. The test did not, and we missed it.

## The numbers

From here on, every port skips the flowers that are out of view.

| Shadows on | Defold 1.14 | three.js r187 | Godot 4.8 | Bevy 0.20 | Flutter 3.47, flutter_scene |
|---|---|---|---|---|---|
| Graphics API | OpenGL | WebGL 2 | OpenGL | OpenGL | OpenGL |
| **Frames per second, average** | **89** | **83** (82–83) | **58** (58–59) | **37** (36–38) | **26** (25–26) |
| Normal frame by day, ms | 11 | 12 | 18 | 37 (35–39) | 66 (66–77) |
| Normal frame by night, ms | 11 | 11 | 16 (15–16) | 19 | 22 |
| 1 frame in 20 is slower than, ms | 14 | 16 (16–18) | 21 | 41 (39–43) | 88 (88–89) |
| Worst frame, ms | 66 | 47 (37–71) | 683 (41–763) | 73 (57–93) | 829 (755–1011) |
| Dig to the next frame, ms | 40 (39–41) | 25 (24–28) | 68 (62–69) | 57 (56–59) | 56 (54–58) |
| First start after installing, to the whole planet, s | 6.9 | 6.1 | 14.4 | 6.4 | 11.0 |
| Later starts, s | 5.1 | 3.7 | 6.5 | 2.2 | 6.4 |
| Memory | 189 MB (177–191) | 351 MB (340–358) | 281 MB (280–296) | 325 MB (315–326) | 350 MB (347–360) |
| Release app, 64-bit | 7.8 MB | 1.3 MB | 25.9 MB | 22.8 MB | 23.4 MB |

*Medians of five runs. Lowest and highest run are in brackets when they differ. Frame time is measured inside the app, from the start of one frame to the start of the next. "Normal frame" is the median. Defold and Flutter chose OpenGL themselves. For Bevy and Godot we chose it. Memory counts all of the app's processes, from three separate runs. Start times: two first starts and six later starts of each engine's normal build. Defold and Bevy were measured about half a day before the other three. We repeated them that night and got 89 and 36 frames a second.*

Defold and three.js are both close to 90, so this table cannot show the real gap between them. With all flowers drawn, Defold was about 1.5 times as fast: 65 to 40 with shadows, 74 to 50 without.

three.js came second, ahead of Godot, Bevy and Flutter. It runs in a WebView.

Shadows are drawn only by day. A normal day frame goes from 33 to 66 ms in Flutter, and from 25 to 37 ms in Bevy. In Godot shadows cost 2 ms. In three.js they cost at least 1 ms. In Defold we see no difference. Without shadows, three.js and Defold are already at the screen limit, so a small cost can be hidden.

Godot and Flutter freeze once for more than half a second when the sun first goes down. Flutter does this only with shadows. It is probably a shader compiled at that moment. One Godot run was not a first start after installing: it had no freeze and was ready in 7 seconds, not 15. The start-time row is also unfair to these two. Our three.js port draws one day picture and one night picture before the clock starts, and our Bevy port waits for its shaders.

### Is it the engine, the shader, or our port?

Our Defold port has a hand-written shader: one sun, one lamp, nothing else. three.js has a simple matte material of its own. Godot, Bevy and Flutter use their full material with the shiny parts turned off, and that material can still do more than we need. So we gave Godot the same few lines as Defold, without shadows:

| Godot, no shadows, frames per second | Its own material | Our short shader |
|---|---|---|
| All 2,000 flowers drawn | 30 | 40 |
| Flowers out of view skipped | 61 (61–62) | **90** |

90 is the screen limit. These four Godot numbers are not the same test. 30 is the full material with every flower drawn. 90 is the short shader with hidden flowers skipped. Both are still Godot on this phone.

We did not try a short shader in Bevy or Flutter. They would probably gain from it too. Bevy has another problem here: on Android it is built for Vulkan, and on this chip we had to run it on OpenGL. Read the Bevy and Flutter numbers as our first ports, not as a verdict on the engines.

The ports still differ in small things we could not make equal, such as the exact area and softness of the shadows. The [appendix](APPENDIX.md) lists them.

## If you use Godot: look at frame pacing

Godot's default renderer for phones uses Vulkan. In our first two rounds it was much slower than OpenGL here, and we were ready to write that Vulkan is slow on this chip.

That was only half the story. Godot also turns on Swappy, Android's library for even frame pacing, and it does that for Vulkan even when vsync is off in the project. Swappy looks for a rate the game can hold. Godot's docs recommend frame pacing, because even frames look smoother. They also warn that the default often lowers the frame rate. We built the same scene again with that one setting off:

| Godot 4.8, shadows on | OpenGL | Vulkan, default | Vulkan, frame pacing off |
|---|---|---|---|
| **Frames per second, average** | **56** | **24** (24–29) | **46** (43–47) |
| Normal frame by day, ms | 18 | 35 (33–37) | 23 (22–23) |
| Normal frame by night, ms | 17 | 44 (33–44) | 18 (18–22) |
| 1 frame in 20 is slower than, ms | 22 | 45 (44–46) | 27 (26–28) |
| Worst frame, ms | 671 (666–675) | 89 (72–100) | 57 (53–67) |
| *Frames per second with all 2,000 flowers* | 28 | 17 (13–19) | 28 (26–28) |

*Five runs each, in a separate round right after the main one. The same OpenGL build had 58 in the main round and 56 here. We do not know why. Without pacing, the phone dropped to 60 Hz in 4 of 9 runs, against our setting. By our rules those 4 do not count. They still had 30 to 40 frames a second, more than with pacing on.*

OpenGL is the fastest of these three, and it has the one long freeze.

The real game has more on screen. Same code, only these settings changed:

| Lanternroot 3D | OpenGL | Vulkan, default | Vulkan, frame pacing off |
|---|---|---|---|
| Walking on the surface, median, ms | **16** (15–17) | 33 | 20 (20–23) |
| Walking, second part, median, ms | **17** (16–17) | 33 (33–35) | 25 (25–26) |
| Digging down, median, ms | **29** (28–30) | 50 (45–50) | 40 (36–42) |
| Whole route, median, ms | **26** (23–27) | 43 (42–44) | 34 (33–34) |
| Whole route, 1 frame in 20 is slower than, ms | **33** (33–42) | 67 (67–69) | 50 (46–54) |

*Three runs each, taken in turns, screen held at 90 Hz. Debug builds, with the 3D part drawn at 70% resolution, as the game does on weak phones.*

On the whole route, turning frame pacing off took the median from 43 ms to 34 ms. OpenGL took it to 26 ms. Walking on the surface moved more: 33 ms to 20 ms with pacing off, and 16 ms on OpenGL.

These two lines in `project.godot` are worth trying on your own phone, one at a time:

```
[display]
window/frame_pacing/android/enable_frame_pacing=false

[rendering]
renderer/rendering_method.mobile="gl_compatibility"
```

On a phone that already holds its frame rate, frame pacing may be the right default. Measure on yours. If you switch to OpenGL, look at every screen. The two renderers do not draw exactly the same picture.

## How we fooled ourselves, three times

Round 1 had a table, a chart and a score. Then we read the code next to the table:

- The ports did not do the same work. One had the sun on the wrong side, one had flowers 1.5 times larger, one had black bars and so fewer pixels. Defold had no shadows, and we had written that it could not have them.
- "Time to dig" stopped at five different moments, and debug and release builds stood side by side.
- We gave up on one engine too early. We wrote "Bevy draws nothing". It crashed on Vulkan, and it runs on OpenGL.
- We changed the scoring scale after seeing the results, and that put our own engine first, 84 to 82.

Round 2 had written rules, equal pictures and five runs each. It was still wrong:

- The phone changed its own screen between 60 and 90 Hz, and not equally for every engine. three.js, Bevy and Godot all showed 28 to 30 frames a second. They looked equal because of the screen.
- We blamed Vulkan for what a default setting did.
- Our test script broke the app it was testing. In 8 of 20 starts three.js showed only a white page, because the script had killed the app while it was on screen.

Round 3 held the screen at 90 Hz and found that Defold was twice as fast as anyone else. The article was already written, with that as its first line:

- The ports did not draw the same flowers. That is the flower section above.
- We explained a start time with the wrong reason. Godot with the short shader was ready in 7 seconds in two of three runs, not in 15, and we praised the shader. Those two runs were not first starts after installing. The third took 11 seconds. On real first starts the short shader still saves about 2 to 3 seconds.

Each round looked finished. Most of these mistakes showed up when someone read the code and the raw runs and tried to prove the table wrong.

What we would tell anyone who measures on a phone:

- Write the rules down before the runs, and keep the failed runs.
- Compare the pictures side by side. Then compare what is drawn outside the picture.
- Write down the screen refresh rate before and after every run.
- Say whether a start is the first one after installing.
- When one entry wins by a lot, first look for what it does not do.
- Give every engine the second chance you gave your favourite.

## What each engine was like

Defold was fastest and used the least memory, and it took more of our own code. Shadows took about 40 lines. Lua has no threads here, so a dig stops the game for about 30 ms. Defold chose OpenGL on this phone by itself. When we forced Vulkan by switching off its device check, the app closed at once. We did not look further. That says little about Defold.

three.js came second, in a 1.3 MB app, and it needs nearly twice the memory of Defold. Audio, saves and menus are the browser's tools plus your own code. Android draws it in the phone's WebView, so someone else updates part of your engine.

Godot sits in the middle. The first start is the slowest: 15 seconds to the planet, and part of that is our own GDScript. Later starts take about 6.5 seconds. Shadows, sound, menus, touch, translations and an editor are already there.

Bevy builds the world fastest. It computes and meshes the planet in about 0.2 seconds. three.js needs about 1.5, Defold and Flutter 4.5 to 5, Godot about 7. Those clocks are rough, because some of them include placing the flowers. The hard part was getting Bevy to run. By default it uses only Vulkan on Android, and on this chip it crashes two to three seconds after the world appears. We had to switch on OpenGL in its graphics layer, replace one shader function and add a dummy light. The crash is a known bug in wgpu. It is [fixed](https://github.com/gfx-rs/wgpu/issues/10263) in wgpu 31, but Bevy 0.20 uses version 30, and the [fix for that one](https://github.com/gfx-rs/wgpu/pull/11397) was still open on 22 December 2026. With the fix applied by hand, Bevy ran on Vulkan at 30 frames a second, against 37 on OpenGL.

Flutter fits an app that needs a 3D view in one corner. flutter_scene is young and says so. It drew everything we asked for, and it was the slowest here. Flutter itself picks OpenGL on this chip. When we forced Vulkan, in a profile build that still drew all the flowers, it was faster: 26 frames a second against 19.

Unity and Unreal are missing. Unity's free licence is activated by signing in, and Epic's download page asks for an account. We decided not to create accounts for this study. Unity still [supports 32-bit Android](https://docs.unity.com/en-us/engine/6000.3/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements), so it is the biggest gap here. Unreal [needs a 64-bit phone](https://dev.epicgames.com/documentation/en-us/unreal-engine/android-quick-start) and cannot run on this one.

## Why we stay with Godot

The game is more than this scene. Sound, menus in twelve languages, touch, saves and tests already work in the project.

The speed problems we hit have cheap fixes: OpenGL, a 3D view drawn at a lower resolution on weak phones, plants in patches, and a short shader if we need more.

We had already started in Godot. That is a real reason, and it is why you should not copy our choice.

We also made a score, and we are not using it to pick the engine. One sentence in its rules is enough to turn a clear lead for Godot into a tie with Defold. The [appendix](APPENDIX.md) has the score, with a script for your own weights.

If you start today: Defold or three.js for simple light on a weak phone, and three.js if the game must also open in a browser. Godot if you want the editor, sound and menus in one place. Flutter for a 3D view inside an app. Bevy again when a Bevy release includes that wgpu fix. Then build one scene from your own game and measure it on the phone you care about. Our ranking changed three times.

## Check us

The [repository](../README.md) has the five ports, the scripts and every run as one line of JSON, failed ones too. The [appendix](APPENDIX.md) has the remaining tables and the traps we hit in each engine, with the error text. The oldest runs, on a Mac and an emulator, are in [ROUND1.md](ROUND1.md).

Two things would help most: a faster port from someone who knows one of these engines well, and the same runs on another phone.

*An AI coding agent wrote the five ports, ran the tests on the phone and drafted this text. I chose the scene, the rules and what we published.*

*First published at [zhukovskyi.space](https://zhukovskyi.space/blog/godot-defold-threejs-bevy-flutter-cheap-phone/).*
