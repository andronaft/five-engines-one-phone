# One voxel scene, five engines, one weak phone

The same small 3D scene built in Godot, three.js, Bevy, Flutter (flutter_scene) and Defold, and measured on a cheap
32-bit Android phone. Made to check the engine choice for our own game.

**The article with all charts and tables: [zhukovskyi.space](https://zhukovskyi.space/blog/godot-defold-threejs-bevy-flutter-cheap-phone/)**

![Average frames per second of five engines on a moto e15](article/img/phone-fps.svg)

- **Read:** [the article](https://zhukovskyi.space/blog/godot-defold-threejs-bevy-flutter-cheap-phone/) (a copy is in [article/ARTICLE.md](article/ARTICLE.md)), and [article/APPENDIX.md](article/APPENDIX.md) for the full tables, the traps and the corrections. [article/ROUND1.md](article/ROUND1.md) has the old runs on a Mac and an emulator.
- **The scene and the rules:** [SPEC.md](SPEC.md), then [SPEC_V2.md](SPEC_V2.md), which overrides it for round 2, and [SPEC_V3.md](SPEC_V3.md), the rules of the runs at a steady 90 Hz. Shared noise and its test values: `common/`.
- **The score:** [SCORING_V2.md](SCORING_V2.md), written before the phone runs of round 2. `tools/score_v2.py` does the sums and takes your own weights.
- **The ports:** `godot/`, `threejs/`, `bevy/`, `flutter/`, `defold/`. Each has a `build_v2.sh` and a diary in `NOTES.md`.
- **Raw results:** `results/v3/`, `v3b/`, `v3c/` and `v3d/` have the frame times and memory of the article, `results/v2/` its sizes, pictures and ten-minute runs. One JSON line for every start on the phone, failed starts included. The rest of `results/` is round 1 and older: see [results/README.md](results/README.md).

## Do it yourself

Checked on 21 December 2026: a fresh clone of this repository in an empty folder built all APKs of all five engines with the
commands below. It was the same Mac (Apple silicon, macOS), so its tools and download caches were already there. Linux was not tried;
`build_v2.sh` uses the macOS forms of `sed` and `stat`.

You need the Android SDK (build-tools, platform-tools; an NDK for Bevy), `~/.android/debug.keystore` (Android Studio makes it), Python 3, and:

| Engine | Version | Where the script looks |
|---|---|---|
| Godot | 4.8 stable with its Android export templates | `godot` in the `PATH` |
| three.js | r187, Node and npm, JDK 17 | `JAVA_HOME` |
| Bevy | 0.20.1, Rust with the target `armv7-linux-androideabi`, `cargo-apk` | `ANDROID_NDK_ROOT` |
| Flutter | 3.47.8 | see the top of `flutter/build_v2.sh` |
| Defold | 1.14.2: the editor's own JDK 25 and `bob.jar` | `DEFOLD_HOME`, `DEFOLD_JAVA` |

```bash
for e in godot defold threejs flutter bevy; do (cd $e && ./build_v2.sh); done
```

That makes the normal builds. The builds of the article that skip the flowers out of view, or draw all of them where the normal build skips:

```bash
(cd threejs && ./build_v2.sh culled-shadows culled-noshadows)
(cd godot && ./build_v2.sh culled)          # also: nopacing, ownlight
(cd godot && ./build_v2.sh vulkan-culled && cp out/v3d/*.apk out/v2/)
(cd flutter && ./build_v2.sh culled)
(cd defold && ./build_v2.sh allflowers)
(cd bevy && ./build_v2.sh gles-allflowers-shadows gles-allflowers-noshadows)
```

Then, with one phone connected (`adb devices` shows its serial):

```bash
python3 tools/phone_v2.py <serial> shots               # pictures at 6, 28, 44 and 50 s: look at them first
python3 tools/phone_v2.py <serial> time --runs 5       # one-minute runs, shuffled; can be stopped and called again
python3 tools/phone_v2.py <serial> mem
python3 tools/phone_v2.py <serial> long                # ten minutes for each engine
python3 tools/v3c_table.py                             # the main tables, the Godot table and the memory of the article
python3 tools/v3b_table.py                             # first and later starts
python3 tools/article_tables.py                        # round 3 as first published here, the real game, ten minutes
python3 tools/score_v2.py phone=30 builtin=0           # your weights
```

The script installs the demo apps, which have package names of their own, and removes them at the end. It changes no phone settings. Results
are added to `results/v2/`; move ours away first if you want only yours.

Round 3 held the screen at 90 Hz: `tools/refresh_90.sh <serial> on` writes two phone settings and `off` puts the old values back. Run
`python3 tools/phone_v2.py <serial> time --round v3 --hz 90` between them. On a phone with "Play Protect" the script answers its question about the demo apps with "Do not send" (only on a phone set to Ukrainian),
and stops at any other question.

## Licence

[MIT](LICENSE) for everything of ours. A few files come from other projects and keep their own licences: [THIRD_PARTY.md](THIRD_PARTY.md).

## Who made this

Andrii Zhukovskyi ([zhukovskyi.space](https://zhukovskyi.space/)), who makes [apps and games](https://zhukovskyi.space/apps/) under the name Dre Dev.
