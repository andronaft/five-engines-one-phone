# Desk research: Unity 6 and Unreal Engine 5 (plus quick status of the engines we built)

As of 2026-12-20. Method: web search plus official docs fetched the same day. Every figure has a source URL.
"unconfirmed" means no primary source was reachable or it was only a forum anecdote.
Unity and Unreal were NOT installed or tested by us: research only. Epic's own pages (unrealengine.com/license, /faq, /eula, dev portal blog) returned HTTP 403 to our fetcher, so Unreal licence numbers rest on search-result excerpts of Epic's pages and on dev.epicgames.com docs.

Versions: Unity 6.0 LTS (supported to Oct 2026) and Unity 6.3 LTS (latest LTS, supported to Dec 2027) - https://unity.com/releases/unity-6/support . Newer non-LTS 6.4 to 6.7 exist in the docs. Unreal Engine 5.8 (released 2026-06-23, described as the last planned major UE5 release; UE6 early access targeted end of 2027) - https://www.unrealengine.com/news/unreal-engine-5-8-is-now-available , https://www.unrealengine.com/en-US/news/state-of-unreal-2026-top-news-from-the-show

## 1. Unity 6

| Item | Finding | Source / reliability |
|---|---|---|
| Licence, small studio | Unity Personal: free for individuals and small businesses under USD 200K revenue or funds raised in the prior 12 months. Pro required above that: from USD 2,310/seat/year (or 210/month); Enterprise required above USD 25M. Pro/Enterprise get a 5% price rise from 2026-01-12 (search-result excerpt, so the 2,310 figure may already include or precede it: unconfirmed which). Runtime fee: page does not mention one (the 2024 runtime fee was cancelled; not re-verified here). | https://unity.com/products/pricing-updates (official) |
| Royalties | None stated on the pricing page. | same, official |
| Splash screen | Unity 6 lets Personal users disable or customise the "Made with Unity" splash. Before Unity 6 Personal could not remove it. One forum user claims it still cannot be disabled in an MR project on Personal: unconfirmed edge case. | https://support.unity.com/hc/en-us/articles/212165803 ; https://discussions.unity.com/t/unity-request-to-disable-splash-screen-for-mr-app-but-its-impossible-for-personal-license/1531728 |
| Account / sign-in | Yes. Personal activates by signing in to Unity Hub; signing out returns the licence. Needs internet roughly every 30 days; manual/offline activation of Personal seats is no longer supported (offline only Enterprise/Industry). | https://docs.unity3d.com/Manual/LicenseActivationMethods.html ; https://docs.unity3d.com/6000.2/Documentation/Manual/ManualActivationHub.html ; search excerpts, medium reliability |
| Editor size on macOS | No official figure found. One forum user: about 8.49 GB for Editor 6.2, needs about 30 GB free during install. Android/iOS modules sizes: unconfirmed. | https://discussions.unity.com/t/unity-hub-feature-request-optimise-installation-of-editor/1690858 (anecdote) |
| Android toolchain | Unity Hub installs by default: Android SDK API 35, NDK r27c, OpenJDK 17 (6.0 and 6.3 docs). | https://docs.unity.com/en-us/engine/6000.3/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements |
| Empty APK size (Android) | Published figures are all community. Unity 6000.3.7f1, IL2CPP ARM64-only, built-in pipeline, one cube scene: 14.32 MiB APK (single blog experiment). Unity 6000.0.38f1 empty ARM64 project: 31.8 MB APK (libil2cpp.so 55.4 MB unpacked, forum post, asks if normal). Another report: 33.4 MB (2022.3) to 37.1 MB (Unity 6) empty. Range about 14 to 37 MB. Reliability: low to medium, no official number. | https://dev.to/hanostudio/what-actually-makes-a-unity-build-so-large-3jh4 ; https://discussions.unity.com/t/libil2cpp-so-is-too-big/1603857 ; https://discussions.unity.com/t/android-the-package-size-increased-by-10-when-using-unity-6/1539185 |
| Android 32-bit armeabi-v7a | Still listed as supported: "ARMv7 with NEON (32-bit) or ARM64" in the 6.0, 6.3 and 6.6 requirements pages. (Google Play still requires 64-bit alongside it; and a forum thread notes armv7 libs do not support 16 KB pages: https://discussions.unity.com/t/some-libraries-of-armv7-armeabi-v7a-libc-shared-so-libswappywrapper-so-not-supporting-16-kb-page-size/1682103 , anecdotal.) x86_64 Android removed from 6.5. | requirements pages (official), see 6.3 URL above; 6.6: https://docs.unity.com/en-us/engine/6000.6/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements |
| Min Android API | 6.0 LTS: Android 6.0 (API 23). 6.3 LTS: Android 7.1 (API 25). 6.6: Android 8.0 (API 26). Target API 35 and 36 in 6.3. | 6.0: https://docs.unity.com/en-us/engine/6000.0/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements ; 6.3 and 6.6 URLs above; https://docs.unity.com/en-us/engine/6000.3/manual/platform-specific/android/introducing/requirements-and-compatibility |
| Min GPU API | 6.0 and 6.3: OpenGL ES 3.0+ or Vulkan. 6.6: OpenGL ES 3.1+ or Vulkan. HDRP not supported on Android; Built-in, URP, custom SRP are. | same pages |
| Min RAM | "1 GB or more" in 6.0, 6.3 and 6.6 player requirements. This is the engine floor, not a recommendation for 3D games: unconfirmed anything higher. | same pages |
| iOS minimum | 6.0 LTS: iOS/iPadOS 13+. 6.3 LTS and 6.6: iOS/iPadOS 15+, A8 or newer, Metal, Xcode 16+. | system-requirements pages above |
| macOS editor | 6.3: macOS Ventura 13+, Apple silicon M1+ (Intel deprecated); 8 GB RAM recommended. 6.0: macOS Big Sur 11+. | system-requirements pages above |
| Scripting and iteration | C# (Mono for editor; IL2CPP for mobile builds). Domain reload on entering Play mode is the main iteration cost; can be disabled via Enter Play Mode Options (default off from 6.6 docs, on in 6.0 docs). Domain reload still happens after script edits. No compile-time figures published: unconfirmed. IL2CPP builds are slow: Unity issue tracker reports 25-50% longer than 2022.3 (https://issuetracker.unity3d.com/issues/building-the-player-takes-25-50-percent-more-time-in-unity-6-compared-to-2022-dot-3-when-the-il2cpp-scripting-backend-is-selected ). | https://docs.unity3d.com/Manual/DomainReloading.html ; https://docs.unity3d.com/6/Documentation/Manual/configurable-enter-play-mode.html |
| Voxel / procedural meshes | `Mesh.AllocateWritableMeshData` gives a `MeshDataArray` of writable `MeshData` usable from any thread, so chunk meshing can run in Burst-compiled C# jobs, then `Mesh.ApplyAndDisposeWritableMeshData` uploads (little validation, you own correctness). Read side: `AcquireReadOnlyMeshData` with no copy. One call for many meshes is more efficient. Official docs, strong fit for voxel chunking. | https://docs.unity.com/en-us/engine/6000.3/script-reference/unityengine/mesh/allocatewritablemeshdata |

## 2. Unreal Engine 5 (5.8)

| Item | Finding | Source / reliability |
|---|---|---|
| Licence, small studio | Free to use. 5% royalty on lifetime gross revenue of a product above USD 1,000,000; nothing owed on the first 1M. Epic Games Store revenue is royalty-free. Seat-based subscription exists only for non-game companies above 1M revenue and does not apply to game developers. Reported: EULA update 23 dated 2026-12-10 moves royalty terms into the main agreement and widens revenue counted (e.g. hosted environments); update 22 changed rules for claiming the 1M exclusion. We could not read the change log directly (403): treat details as unconfirmed, re-read the EULA before publishing. Royalties reported quarterly in the Epic Developer Portal. | Excerpts of https://www.unrealengine.com/license , https://www.unrealengine.com/en-US/eula-change-log/unreal , https://www.unrealengine.com/en-US/news/unreal-engines-improved-royalty-reporting-system , https://www.pcgamer.com/unreal-engine-games-no-longer-owe-royalties-on-their-first-dollar1m-in-revenue . Medium reliability (secondary excerpts of primary pages). |
| Splash screen | No mandatory splash screen found for Unreal; the EULA does contain attribution/notice terms: unconfirmed (EULA not readable). | unconfirmed |
| Account / sign-in | Yes in practice: installation is via the Epic Games Launcher with an Epic account; Epic's own download page says to "create or log in to your Epic Games account". Offline use after install: unconfirmed. | https://www.unrealengine.com/download |
| Editor size on macOS | No official figure. Forums: "35.6 GB" reported size but 220 GB size on disk (UE 5.4.4, inflated by small files); users advise budgeting 100+ GB on disk plus Xcode. Unconfirmed officially. | https://forums.unrealengine.com/t/install-size-vs-size-on-disk-unusable-after-multiple-install-attempts/2168809 (anecdote) |
| macOS requirements | UE 5.8: macOS Sonoma 14.5 minimum (Sequoia 15 recommended), Xcode 26.0 minimum (26.4 not compatible). Apple silicon M1 or M2 minimum depending on features, M3 recommended; Nanite/VSM need M2+ (beta). | https://dev.epicgames.com/documentation/en-us/unreal-engine/macos-development-requirements-for-unreal-engine (official) |
| Android toolchain | Android Studio Koala 2024.1.2 Patch 1, SDK target 35 (minimum 34), NDK r27c, Build-tools 35.0.1, OpenJDK 21.0.3. | https://dev.epicgames.com/documentation/en-us/unreal-engine/android-development-requirements-for-unreal-engine (official; page title says 5.9 but body says 5.8) |
| Empty APK size (Android) | No official figure. Community: UE5 minimal level APK over 400 MB (one 426 MB report); UE4-era blank projects 38 MB (ETC1, 2015) to 126-140 MB. Epic documents size-reduction steps (APK compression on by default). Reliability: low, forum anecdotes, mostly old versions. | https://forums.unrealengine.com/t/why-an-empty-project-weights-about-200mb/474322 ; https://forums.unrealengine.com/t/huge-apk-file-size-for-just-a-widget-in-an-empty-world/1164440 ; https://dev.epicgames.com/documentation/en-us/unreal-engine/reducing-android-binary-size-in-unreal-engine-projects |
| Android 32-bit armeabi-v7a | Not supported: requirement is "a 64-bit Arm-based CPU"; 32-bit is not mentioned. A forum thread asks whether 32-bit was removed in 5.5.3 (user report). | https://dev.epicgames.com/documentation/en-us/unreal-engine/android-quick-start (official, implied) |
| Min Android API | Android 8 (SDK 26 minimum install). | same, official |
| Min GPU API | OpenGL ES 3.2, or Vulkan 1.1 (needs Android 10+ and compatible drivers). Listed GPUs: Mali (T8xx, G5x to G9xx), Adreno 5xx-8xx, PowerVR Rogue GM9446+ / IMG B-series, Xclipse. So a weak 32-bit phone is out of scope. | same, official |
| Min RAM | Not stated in the docs we reached: unconfirmed. | unconfirmed |
| iOS minimum | UE 5.8 quick start: target iOS/iPadOS 17 or later, iPhone 11 or later listed as compatible; A8 devices unsupported; base SDK 26 recommended. iOS 15/16 selectable with a workaround (disable Metal shader stripping). UE 5.6 listed iOS 15. | https://dev.epicgames.com/documentation/unreal-engine/ios-ipados-tvos-quick-start-guide-for-unreal-engine (via search excerpt, medium reliability) |
| Scripting and iteration | C++ plus Blueprints (visual). Live Coding patches C++ in the running editor and PIE, "significantly faster" than Hot Reload; not available on consoles and mobile devices; no compile times published; Blueprint may not pick up C++ changes (forum reports). Platform support (Mac vs Windows) not stated on the page: unconfirmed for macOS. | https://dev.epicgames.com/documentation/en-us/unreal-engine/using-live-coding-to-recompile-unreal-engine-applications-at-runtime |
| Voxel / procedural meshes | `UProceduralMeshComponent` (older, simple) and `UDynamicMeshComponent` (newer, Geometry Script integration, recommended in UE5). Forum reports: DMC slower than PMC in one terrain case; mobile physics/collision problems with both (old thread); high detail mode may stop DMC loading on mobile (Python API note); paid Fab plugin "Realtime Mesh Component" claims faster (vendor claim). No official Android benchmark found. | https://forums.unrealengine.com/t/dynamicmeshcomponent-is-slower-then-proceduralmeshcomponent/1603522 ; https://forums.unrealengine.com/t/use-udynamicmeshcomponent-instead-of-uproceduralmeshcomponent/518124 ; https://dev.epicgames.com/documentation/en-us/unreal-engine/python-api/class/DynamicMeshComponent . Low to medium reliability. |

## 3. Godot 4.x (what we built, with 4.8 stable as installed on the test Mac; the research agent found 4.7.x listed as the stable docs line)

| Item | Finding | Source / reliability |
|---|---|---|
| Licence | MIT, free, no royalties, no account (general knowledge: not re-fetched). | unconfirmed in this session |
| Android 32-bit | Still possible: export option `architectures/armeabi-v7a` ("arm32 binaries included"); build docs for 4.6 and 4.8 still show `arch=arm32`. Default APK includes both ARMv7 and ARMv8 libs, "increases its size significantly". Google Play requires arm64 if armv7 is chosen. | https://docs.godotengine.org/en/stable/classes/class_editorexportplatformandroid.html ; https://developer.android.com/games/engines/godot/godot-export ; https://docs.godotengine.org/en/4.6/engine_details/development/compiling/compiling_for_android.html |
| Min Android API | 24 (Android 7.0): 4.6.x/4.7.x Android editor listings and the 4.7 Gradle template minSdk 24. Default for exported games: inferred, not read from docs. | https://www.apkmirror.com/apk/godot-foundation/godot-engine-4-2/variant-%7B%22minapi_slug%22%3A%22minapi-24%22%7D/ ; https://forum.godotengine.org/t/how-to-target-latest-android-sdk/142631 (community) |
| Export template / APK size | No official template size. Community: about 19 MB standard Godot 4 export, about 13 MB with modules stripped; another thread 114 MB APK for a tiny project (4.5.1, both ABIs). 4.6 Windows templates reported 1.6 GB download. Low reliability. | https://forum.godotengine.org/t/game-size-too-big-compared-to-apk/39416 ; https://forum.godotengine.org/t/where-to-download-template-files-for-4-6-0-mono-since-servers-are-offline-again/135406 |
| Toolchain | OpenJDK 17+, SDK build-tools 36.1.0, platform android-36, NDK 29.0.14206865 (docs for 4.8). | https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html |

## 4. Defold

| Item | Finding | Source / reliability |
|---|---|---|
| Licence | Free; own licence derived from Apache 2.0, source-available. Defold Foundation states it will never introduce subscriptions, royalties or licence fees; games distribute without restriction, licence/copyright notice must be included. | https://defold.com/license ; https://defold.com/open |
| Account | None stated: unconfirmed. | unconfirmed |
| Android size / 32-bit | No figures found: unconfirmed (measure from our demo). | unconfirmed |

## 5. Bevy

| Item | Finding | Source / reliability |
|---|---|---|
| Version | 0.19 is current (setup page); 0.18.1 `bevy_android` crate on docs.rs. | https://bevy.org/learn/quick-start/getting-started/setup/ ; https://docs.rs/crate/bevy_android/latest |
| Android | Supported via `android-activity`; default GameActivity (requires API 31+ per example README); NativeActivity needed for older API. A mirror of the 0.19 mobile example lists both aarch64 and armv7 targets and says cargo-apk is deprecated. 32-bit armv7 as an officially tested target: unconfirmed. | https://git.adamlamers.com/PublicArchive/bevy/src/branch/main/examples/mobile/android_basic (third-party mirror, low reliability); https://docs.rs/bevy_android ; issue https://github.com/bevyengine/bevy/issues/13331 |
| iOS | Supported through an Xcode project in the mobile example; no App Store shipped-game evidence found. Pre-1.0, breaking changes each release (general knowledge). | mirror above |

## 6. flutter_scene (Flutter)

| Item | Finding | Source / reliability |
|---|---|---|
| Status | Pre-1.0, "evolving quickly", minor releases may break. Latest on pub.dev 0.25.1. pub.dev wording no longer says "preview"; Flutter's own GPU article says Flutter GPU and Flutter Scene are in preview (older statement). | https://pub.dev/packages/flutter_scene ; https://flutter.dev/blog/getting-started-with-flutter-gpu |
| Impeller | Requires Flutter 3.47.6+ stable; Impeller is the default renderer on every native platform as of 3.47; web uses a built-in WebGL2 backend. | https://pub.dev/packages/flutter_scene |
| Platforms | iOS, Android, web, desktop listed; 32-bit Android not mentioned: unconfirmed (Impeller on armv7: unconfirmed). | same |

## 7. three.js on mobile via Capacitor / WebView

| Item | Finding | Source / reliability |
|---|---|---|
| Capacitor minimums | v9: iOS 16, Android 8.0 (API 26). v8: iOS 15, Android 7.0 (API 24). v7: iOS 14, Android 6.0 (API 23). | https://capacitorjs.com/docs/main/reference/support-policy (official) |
| Runtime | App runs in the system WebView (updatable Chromium on Android, WKWebView on iOS); WebGL capability depends on the device's WebView version. 32-bit works as the APK is just a WebView host, but the WebView itself on a weak phone is the performance risk. three.js-in-Capacitor performance data: none found, use our own demo numbers. | unconfirmed for performance |

## Caveats

- Unity minimums are version dependent and rising: API 23 (6.0) to 25 (6.3) to 26 (6.6), GLES 3.0 to 3.1. For the weak armeabi-v7a phone choose 6.3 LTS and check its Android version; 6.3 still lists ARMv7.
- Unity docs say 1 GB RAM minimum; that is not a recommendation. No official RAM guidance for either engine for real 3D games.
- Unreal 5.8 cannot target 32-bit ARM at all, and needs Android 8 and a modern GPU; the weak phone is excluded by design.
- Empty-APK numbers for Unity and Unreal are community anecdotes with different settings (APK vs AAB, stripping, ABIs); not comparable to our measured demo numbers. Do not present them as official.
- Unreal licence details could not be read from Epic directly (403); a EULA update dated 2026-12-10 was reported in search excerpts. Re-check before publishing.
- Unity pricing: the 5% rise from 2026-01-12 and the 2,310 figure ordering is unconfirmed; the Havok-bundle note in search excerpts was inconsistent between pages (irrelevant to us).
- Editor install sizes for Unity, Unreal, Godot are forum figures or absent: measure only if we ever install them (we will not).
- Unity Personal needs online sign-in about every 30 days; Unreal needs an Epic account: relevant for "account/sign-in" comparison.
- Godot size numbers: community only; Godot template ABI mix (arm32+arm64) inflates APK vs arm64-only.
