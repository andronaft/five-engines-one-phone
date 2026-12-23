// Lantern Planet mini on flutter_scene (Flutter GPU / Impeller). See ../SPEC.md and ../SPEC_V2.md (V2 overrides).
import 'dart:async';
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show ImageByteFormat;
import 'dart:ui' show FrameTiming, FramePhase, FontFeature;

import 'package:flutter/foundation.dart' show kProfileMode, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'flora.dart';
import 'mesher_pool.dart';
import 'voxel.dart';

/// Compile-time switch (--dart-define=SHADOWS=false): the sun's shadow pass exists or not.
const bool kShadows = bool.fromEnvironment('SHADOWS', defaultValue: true);

/// Round 3c (--dart-define=CULLED=true): skip each flower that is out of view.
const bool kCulled = bool.fromEnvironment('CULLED');

/// Free text put into the result (--dart-define=VARIANT=vulkan-shadows).
const String kVariant = String.fromEnvironment('VARIANT', defaultValue: 'dev');

/// What the manifest asked of Impeller (--dart-define=BACKEND_REQUESTED=opengles); informational only.
const String kBackendRequested =
    String.fromEnvironment('BACKEND_REQUESTED', defaultValue: '');

const double kMinuteSeconds = 60;
const double kWarmup = 2; // seconds 0..2 of the first minute are left out
const int kPartChars = 600; // STUDY_RESULT text per log line (the line stays under 900 chars)

final int _launchEpochMs =
    int.tryParse(Platform.environment['LAUNCH_EPOCH_MS'] ?? '') ?? 0;
final int _dartMainEpochMs = DateTime.now().millisecondsSinceEpoch;

/// Monotonic clock for frame starts.
final Stopwatch _clock = Stopwatch()..start();

// stdout goes nowhere in an Android app; print() reaches logcat.
void _log(String line) {
  // ignore: avoid_print
  Platform.isAndroid ? print(line) : stdout.writeln(line);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _dartMainEpochMs; // touch so it is captured at startup
  if (Platform.isAndroid) {
    // Fill the whole screen: no system bars (the cutout mode is in res/values-v28/styles.xml).
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: LanternApp(),
  ));
}

double _lin(int c) {
  final s = c / 255.0;
  return s <= 0.04045
      ? s / 12.92
      : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

vm.Vector3 hexLin(int rgb) =>
    vm.Vector3(_lin(rgb >> 16 & 255), _lin(rgb >> 8 & 255), _lin(rgb & 255));

double _pct(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final i = ((sorted.length - 1) * p).round();
  return sorted[i];
}

double _r2(num v) => (v * 100).roundToDouble() / 100;

Map<String, double> _pcts(List<double> l) {
  final s = List<double>.of(l)..sort();
  return {
    'p50': _r2(_pct(s, .5)),
    'p95': _r2(_pct(s, .95)),
    'p99': _r2(_pct(s, .99)),
    'max': _r2(s.isEmpty ? 0 : s.last),
  };
}

double _avg(List<num> l) =>
    l.isEmpty ? 0 : l.fold<double>(0, (a, b) => a + b) / l.length;
double _max(List<num> l) =>
    l.isEmpty ? 0 : l.map((e) => e.toDouble()).reduce(math.max);

class LanternApp extends StatefulWidget {
  const LanternApp({super.key});
  @override
  State<LanternApp> createState() => _LanternAppState();
}

/// One dig. `*Us` is the monotonic Stopwatch (frame starts); `*Tl` is Timeline.now, the clock FrameTiming
/// uses (only needed to find the FrameTiming of a frame).
class _DigRecord {
  _DigRecord(this.startUs, this.startTl, this.startTick, this.pending);
  final int startUs;
  final int startTl;
  final int startTick;
  int pending; // chunks still to be applied
  int applyTick = -1; // the frame whose start applied the last chunk, so that frame drew the new mesh
  int applyTl = 0; // Timeline.now at the start of that frame
  double latencyMs = -1; // from before the carve to the start of frame applyTick + 1
  int latencyFrames = -1; // frame starts in between: (applyTick + 1) - startTick
}

/// Everything measured in one 60 s pass of the scene.
class _Minute {
  _Minute(this.number, this.startTl);
  final int number;
  final int startTl;
  int endTl = 0;
  final all = <double>[], day = <double>[], night = <double>[], dig = <double>[];
  final tickTl = <int>[];
  final digs = <_DigRecord>[];
  double seconds = 0;
}

class _LanternAppState extends State<LanternApp> {
  final Scene scene = Scene();
  final hud = ValueNotifier<String>('loading…');
  bool ready = false;

  // world
  late Float32List grid; // main-isolate copy, used by the keeper's ground snap
  late MesherPool pool;
  final chunkNodes = <int, Node>{};
  final chunkTris = <int, int>{};
  late PhysicallyBasedMaterial terrainMat;
  final applyQueue = <(ChunkMesh, _DigRecord?)>[];

  // actors
  late Node keeper;
  late DirectionalLight sun;
  bool sunOn = false;
  late PreprocessedSky sky;
  late FmatMaterial flowerMat;
  vm.Vector3 keeperPos = vm.Vector3(0, 50, 0);
  vm.Vector3 keeperUp = vm.Vector3(0, 1, 0);
  vm.Vector3 keeperFwd = vm.Vector3(1, 0, 0);
  bool day = true;

  // bench
  double t = 0; // scene seconds, 0..60, restarts after every minute
  bool started = false; // measuring
  bool everStarted = false;
  int tick = 0; // frame starts since the world was ready
  int prevUs = 0;
  late _Minute minute;
  final timings = <FrameTiming>[];
  int digsDone = 0;
  final pendingDigs = <_DigRecord>[]; // applied, waiting for the next frame start
  int startupMs = -1;
  int firstFlutterFrameMs = -1;
  double gridMs = 0, worldMeshMs = 0, floraMs = 0;
  int flowerTris = 0;
  int maxDraws = 0;
  int drawsSample = 0;
  int rssPeak = 0;
  List<int> renderSize = [0, 0];
  List<int> screenSize = [0, 0];
  double renderRatio = 1;
  String api = 'unknown';
  int minutesToRun = 0; // 0 = never quits (Android)
  final shotKey = GlobalKey();
  final shotDir = Platform.environment['SHOT_DIR'];
  final shotTimes = [6.0, 28.0, 50.0];
  final studyT = [6, 28, 50];
  double hudAcc = 0;
  int hudFrames = 0;

  // Optional screenshots for the write-up (SHOT_DIR set): never during a timed bench run.
  Future<void> _shot(double at) async {
    final b = shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null) return;
    final img = await b.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shotDir/flutter_t${at.toInt()}.png')
        .writeAsBytesSync(png!.buffer.asUint8List());
  }

  @override
  void initState() {
    super.initState();
    minutesToRun = int.tryParse(Platform.environment['STUDY_MINUTES'] ?? '') ??
        (Platform.isAndroid ? 0 : 1);
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      firstFlutterFrameMs = _sinceLaunch();
      _log('FIRST_FLUTTER_FRAME $firstFlutterFrameMs');
    });
    _init();
  }

  int _sinceLaunch() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _launchEpochMs > 0 ? now - _launchEpochMs : now - _dartMainEpochMs;
  }

  void _onTimings(List<FrameTiming> list) {
    if (!everStarted) return;
    timings.addAll(list);
  }

  /// Which graphics API Impeller really uses. The app cannot ask for its name: Flutter GPU only reports
  /// capabilities. On Android Impeller has two backends and the context says that render-to-mip-level is
  /// "True on Metal and Vulkan; currently false on the GLES backend" (flutter_gpu context.dart), so this is an
  /// inference. The authoritative line is Impeller's own in logcat: "Using the Impeller rendering backend (Vulkan)."
  /// or "(OpenGLES)".
  String _detectApi() {
    if (Platform.isMacOS || Platform.isIOS) return 'metal';
    try {
      return gpu.gpuContext.doesSupportFramebufferRenderMipmap
          ? 'vulkan'
          : 'gles';
    } catch (e) {
      return 'unknown';
    }
  }

  Future<void> _init() async {
    await Scene.initializeStaticResources();
    api = _detectApi();
    scene.antiAliasingMode = AntiAliasingMode.none; // MSAA off per spec
    scene.environment =
        EnvironmentMap.constantDiffuse(vm.Vector3(0.30, 0.34, 0.40)); // ambient
    // One orthographic cascade, 2048^2, 50 m shadow distance, the simplest filter (4 bilinear PCF taps).
    sun = DirectionalLight(
      direction: vm.Vector3(0, -1, 0),
      color: vm.Vector3(1.0, 0.96, 0.9),
      intensity: 3.0,
      castsShadow: kShadows,
      shadowCascadeCount: 1,
      shadowMapResolution: 2048,
      shadowMaxDistance: 50,
      shadowFilter: DirectionalShadowFilter.bilinearPcf,
      shadowSoftness: 0.0,
    );
    scene.directionalLight = sun;
    sunOn = true;
    scene.fog.enabled = true;
    scene.fog.mode = FogMode.exponential;
    scene.fog.density = 0.012;
    scene.fog.color = hexLin(0xBFE3EE);

    sky = await loadFmatSky('assets/sky.fmat');
    scene.skybox = Skybox(sky);
    flowerMat = await loadFmatMaterial('assets/flower.fmat');
    await flowerMat.whenLoaded;

    // Matte: PBR with roughness 1, metallic 0, specular 0.
    terrainMat = PhysicallyBasedMaterial()
      ..metallicFactor = 0
      ..roughnessFactor = 1;
    terrainMat.specular = 0;

    // 1. Density grid, built in a background isolate.
    var sw = Stopwatch()..start();
    grid = await buildGridInBackground();
    gridMs = sw.elapsedMicroseconds / 1000;

    // 2. Mesh every chunk in worker isolates; keep the ones with surface.
    final workers = math.max(1, math.min(4, Platform.numberOfProcessors - 2));
    pool = await MesherPool.start(grid, workers);
    sw = Stopwatch()..start();
    final meshes =
        await Future.wait([for (var c = 0; c < kChunkCount; c++) pool.mesh(c)]);
    for (final m in meshes) {
      _applyChunk(m);
    }
    worldMeshMs = sw.elapsedMicroseconds / 1000;

    // 3. Flowers: placements in a background isolate, one instanced mesh.
    sw = Stopwatch()..start();
    final placements = await Isolate.run(placeFlowers);
    _buildFlowers(placements);
    floraMs = sw.elapsedMicroseconds / 1000;

    _buildKeeper();
    _log('WORLD grid_ms=${gridMs.toStringAsFixed(1)} mesh_ms=${worldMeshMs.toStringAsFixed(1)} '
        'chunks=${chunkNodes.length} tris=${_terrainTris()} workers=$workers '
        'flora_ms=${floraMs.toStringAsFixed(1)}');
    setState(() => ready = true);
  }

  int _terrainTris() => chunkTris.values.fold(0, (a, b) => a + b);

  MeshGeometry _geometry(ChunkMesh m) {
    final b = m.bounds;
    // Normals, colours and bounds come from the worker; this only uploads the streams.
    return MeshGeometry.fromArrays(
      positions: m.positions,
      normals: m.normals,
      colors: m.colors,
      bounds: vm.Aabb3.minMax(
          vm.Vector3(b[0], b[1], b[2]), vm.Vector3(b[3], b[4], b[5])),
      retainCpuData: false,
    );
  }

  void _applyChunk(ChunkMesh m) {
    final node = chunkNodes[m.chunk];
    if (m.vertexCount == 0) {
      if (node != null) {
        scene.remove(node);
        chunkNodes.remove(m.chunk);
        chunkTris.remove(m.chunk);
      }
      return;
    }
    final mesh = Mesh(_geometry(m), terrainMat);
    if (node == null) {
      final n = Node(name: 'chunk${m.chunk}', mesh: mesh);
      chunkNodes[m.chunk] = n; // terrain casts and receives shadows (the default)
      scene.add(n);
    } else {
      node.mesh = mesh;
    }
    chunkTris[m.chunk] = m.triangleCount;
  }

  void _buildFlowers(Float32List p) {
    final arrays = buildFlowerArrays();
    flowerTris = arrays.triangles;
    final geo = MeshGeometry.fromArrays(
        positions: arrays.positions,
        normals: arrays.normals,
        colors: arrays.colors);
    final inst = InstancedMesh(
        geometry: geo, material: flowerMat, cullInstances: kCulled);
    // The four tints of godot/flowers.gd.
    final tints = [
      hexLin(0xF2C14E),
      hexLin(0xE86A92),
      hexLin(0x9B7BE0),
      hexLin(0xF5F1E8),
    ];
    final m = vm.Matrix4.identity();
    for (var i = 0; i < kFlowers; i++) {
      final o = i * 8;
      final up = vm.Vector3(p[o + 3], p[o + 4], p[o + 5]);
      final q = vm.Quaternion.fromTwoVectors(vm.Vector3(0, 1, 0), up);
      final twist = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), p[o + 7]);
      m.setFromTranslationRotationScale(
          vm.Vector3(p[o], p[o + 1], p[o + 2]), q * twist, vm.Vector3.all(1));
      final idx = inst.addInstance(m);
      inst.setInstanceAttribute(idx, 'phase', p[o + 7]);
      inst.setInstanceAttribute(idx, 'tint', tints[p[o + 6].toInt()]);
    }
    // Flowers receive shadows but cast none.
    final fnode = Node(name: 'flowers')..addComponent(InstancedMeshComponent(inst));
    fnode.shadowCastingMode = ShadowCastingMode.off;
    scene.add(fnode);
  }

  void _buildKeeper() {
    PhysicallyBasedMaterial mat(int rgb, {bool glow = false}) {
      final c = hexLin(rgb);
      final m = PhysicallyBasedMaterial()
        ..baseColorFactor = vm.Vector4(c.x, c.y, c.z, 1)
        ..metallicFactor = 0
        ..roughnessFactor = 1;
      m.specular = 0;
      if (glow) m.emissiveFactor = vm.Vector4(c.x, c.y, c.z, 1);
      return m;
    }

    keeper = Node(name: 'keeper');
    keeper.add(Node(
      name: 'cloak',
      localTransform: vm.Matrix4.translation(vm.Vector3(0, 0.45, 0)),
      mesh: Mesh(
          CylinderGeometry(
              bottomRadius: 0.35, topRadius: 0, height: 0.9, radialSegments: 12),
          mat(0xA32E52)),
    ));
    keeper.add(Node(
      name: 'head',
      localTransform: vm.Matrix4.translation(vm.Vector3(0, 1.02, 0)),
      mesh: Mesh(SphereGeometry(radius: 0.22, segments: 16, rings: 10),
          mat(0xF2D2B6)),
    ));
    final lantern = Node(
      name: 'lantern',
      localTransform: vm.Matrix4.translation(vm.Vector3(0.32, 0.62, -0.18)),
      mesh: Mesh(SphereGeometry(radius: 0.08, segments: 12, rings: 8),
          mat(0xFFD27A, glow: true)),
    );
    lantern.shadowCastingMode = ShadowCastingMode.off; // the lantern casts none
    lantern.addComponent(PointLightComponent(
        PointLight(color: hexLin(0xFFD6A0), intensity: 6.0, range: 6.0)));
    keeper.add(lantern);
    scene.add(keeper);
  }

  // ---- per frame ----

  void _onTick(Duration elapsed, double sceneDt) {
    // The frame start: monotonic clock, read first.
    final nowUs = _clock.elapsedMicroseconds;
    final nowTl = Timeline.now;
    if (!ready) return;
    double dtMs;
    if (!everStarted) {
      everStarted = started = true;
      startupMs = _sinceLaunch();
      _log('STUDY_WORLD_READY');
      _log('FIRST_FRAME $startupMs');
      minute = _Minute(1, nowTl);
      prevUs = nowUs;
      dtMs = 0;
      tick = 0;
    } else if (!started) {
      return;
    } else {
      dtMs = (nowUs - prevUs) / 1000.0;
      prevUs = nowUs;
      tick++;
      t += dtMs / 1000.0;
    }
    minute.tickTl.add(nowTl);

    // Digs that were applied by the previous frame: this frame's start stops their clock.
    for (final d in pendingDigs) {
      d.latencyMs = (nowUs - d.startUs) / 1000.0;
      d.latencyFrames = tick - d.startTick;
    }
    pendingDigs.clear();

    if (t >= kMinuteSeconds) {
      _endMinute(nowTl);
      return;
    }

    _applyQueued(nowTl);
    _scheduleDigs();
    _updateKeeper();
    _updateSunAndSky();
    flowerMat.parameters.setFloat('time', t);

    if (tick > 0 && !(minute.number == 1 && t < kWarmup)) {
      minute.all.add(dtMs);
      (day ? minute.day : minute.night).add(dtMs);
      if (t >= 20 && t < 36) minute.dig.add(dtMs);
    }

    final stats = scene.renderStats.latest;
    if (stats != null && t >= kWarmup) {
      final d = stats.counters.draws;
      if (d > maxDraws) maxDraws = d;
      if (drawsSample == 0 && t > 10) drawsSample = d;
    }

    hudAcc += dtMs / 1000.0;
    hudFrames++;
    if (hudAcc >= 0.25) {
      final rss = ProcessInfo.currentRss;
      if (rss > rssPeak) rssPeak = rss;
      hud.value = 'fps ${(hudFrames / hudAcc).toStringAsFixed(0)}  '
          '${(hudAcc * 1000 / hudFrames).toStringAsFixed(2)} ms  '
          'mem ${(rss / 1048576).toStringAsFixed(0)} MB';
      hudAcc = 0;
      hudFrames = 0;
    }
    if (minute.number == 1 && studyT.isNotEmpty && t >= studyT.first) {
      _log('STUDY_T ${studyT.removeAt(0)}');
    }
    if (shotDir != null &&
        minute.number == 1 &&
        shotTimes.isNotEmpty &&
        t >= shotTimes.first) {
      _shot(shotTimes.removeAt(0));
    }
  }

  void _applyQueued(int nowTl) {
    if (applyQueue.isEmpty) return;
    for (final (m, rec) in applyQueue) {
      _applyChunk(m);
      if (rec != null && --rec.pending == 0) {
        rec.applyTick = tick;
        rec.applyTl = nowTl;
        pendingDigs.add(rec);
      }
    }
    applyQueue.clear();
  }

  void _scheduleDigs() {
    // 60 digs, every 0.25 s from t = 20 s, centres (0,50,0) -> (0,20,12) in 60 even steps.
    while (digsDone < 60 && t >= 20 + digsDone * 0.25) {
      final k = digsDone / 59.0;
      final cx = 0.0, cy = 50 - 30 * k, cz = 12 * k;
      // The clock starts before the carve: carving is part of the cost.
      final startUs = _clock.elapsedMicroseconds;
      final startTl = Timeline.now;
      final affected = carve(grid, cx, cy, cz);
      pool.dig(cx, cy, cz);
      final rec = _DigRecord(startUs, startTl, tick, affected.length);
      minute.digs.add(rec);
      for (final c in affected) {
        pool.mesh(c).then((m) => applyQueue.add((m, rec)));
      }
      digsDone++;
    }
  }

  double? topRadius;

  double _groundRadius(vm.Vector3 dir) {
    var r = 56.0;
    while (r > 0 && sampleGrid(grid, dir.x * r, dir.y * r, dir.z * r) <= 0) {
      r -= 0.1;
    }
    return r;
  }

  void _updateKeeper() {
    // Walks the great circle through (0,50,0) and (50,0,0) at 3 m/s, arriving at the top at
    // t = 20 s, standing still there until t = 35 s, then walking on.
    final s = t < 20 ? (t - 20) * 3 : (t < 35 ? 0.0 : (t - 35) * 3);
    final th = s / 50.0;
    final dir = vm.Vector3(math.sin(th), math.cos(th), 0);
    keeperFwd = vm.Vector3(math.cos(th), -math.sin(th), 0);
    keeperUp = dir;
    // Snap: march the density down along -up in 0.1 m steps, from above the highest terrain.
    // While it stands at the top it keeps the spot from before the first dig, or it drops into the tunnel.
    topRadius ??= _groundRadius(vm.Vector3(0, 1, 0));
    final standing = t >= 20 && t < 35;
    keeperPos = dir * (standing ? topRadius! : _groundRadius(dir));
    final right = keeperFwd.cross(keeperUp).normalized();
    final back = -keeperFwd;
    keeper.localTransform = vm.Matrix4.identity()
      ..setColumn(0, vm.Vector4(right.x, right.y, right.z, 0))
      ..setColumn(1, vm.Vector4(keeperUp.x, keeperUp.y, keeperUp.z, 0))
      ..setColumn(2, vm.Vector4(back.x, back.y, back.z, 0))
      ..setColumn(3, vm.Vector4(keeperPos.x, keeperPos.y, keeperPos.z, 1));
  }

  void _updateSunAndSky() {
    // SPEC_V2: a = 2*pi*t/60, direction TO the sun = (-sin a, cos a, 0).
    // Day = dot(sun, keeper up) > 0.001: the sun light and its shadow pass are on; at night both are off
    // (the light is taken out of the scene, so no shadow pass and no light term is drawn).
    final a = 2 * math.pi * t / 60;
    final toSun = vm.Vector3(-math.sin(a), math.cos(a), 0);
    final elev = toSun.dot(keeperUp);
    day = elev > 0.001;
    if (day != sunOn) {
      scene.directionalLight = day ? sun : null;
      sunOn = day;
    }
    if (day) sun.direction = -toSun;
    // Sky and fog colours still ease between day and night over +-0.1 (no cost, only looks).
    final blend = ((elev + 0.1) / 0.2).clamp(0.0, 1.0);
    final hz = hexLin(0xBFE3EE), zn = hexLin(0x4A9BE0);
    final nhz = hexLin(0x232F63), nzn = hexLin(0x0A0F2E);
    final horizon = nhz + (hz - nhz) * blend;
    final zenith = nzn + (zn - nzn) * blend;
    sky.parameters.setVec3('horizon', horizon);
    sky.parameters.setVec3('zenith', zenith);
    sky.parameters.setVec3('up', keeperUp);
    scene.fog.color = horizon;
    scene.environmentIntensity = 0.35 + 0.65 * blend;
  }

  // One camera, updated in place every frame.
  final PerspectiveCamera camera = PerspectiveCamera(
    fovRadiansY: 60 * vm.degrees2Radians,
    fovNear: 0.1,
    fovFar: 400,
  );

  Camera _camera(Duration elapsed) {
    camera.position = keeperPos - keeperFwd * 6 + keeperUp * 2.5;
    camera.target = keeperPos + keeperUp * 1.02; // the head
    camera.up = keeperUp;
    return camera;
  }

  // ---- results ----

  /// Scene time passed 60 s: close the minute, start the scene again from t = 0.
  void _endMinute(int nowTl) {
    final m = minute;
    m.endTl = nowTl;
    m.seconds = _r2(kMinuteSeconds - (m.number == 1 ? kWarmup : 0));
    final trisTerrain = _terrainTris();
    final trisFlowers = flowerTris * kFlowers;
    // The results need the last FrameTiming batches: give the engine a moment, then write them.
    Future.delayed(const Duration(milliseconds: 1500),
        () => _report(m, trisTerrain, trisFlowers));
    if (minutesToRun > 0 && m.number >= minutesToRun) {
      started = false; // stop measuring; the app exits after the report
      return;
    }
    // Start again: scene time 0, keeper at the start, the digs repeat at the same places.
    t = 0;
    digsDone = 0;
    minute = _Minute(m.number + 1, nowTl);
    minute.tickTl.add(nowTl);
    _updateKeeper();
    _updateSunAndSky();
  }

  /// FrameTiming of the frame whose build phase contains the instant [tl] (both are on the Timeline clock).
  FrameTiming? _timingAt(List<FrameTiming> sorted, int tl) {
    var lo = 0, hi = sorted.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid].timestampInMicroseconds(FramePhase.buildStart) <= tl) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (found < 0) return null;
    final f = sorted[found];
    return tl <= f.timestampInMicroseconds(FramePhase.buildFinish) ? f : null;
  }

  Future<void> _report(_Minute m, int trisTerrain, int trisFlowers) async {
    int bs(FrameTiming f) => f.timestampInMicroseconds(FramePhase.buildStart);
    final mine = timings.where((f) => bs(f) >= m.startTl && bs(f) < m.endTl).toList()
      ..sort((a, b) => bs(a).compareTo(bs(b)));
    final measured = m.number == 1
        ? mine.where((f) => bs(f) - m.startTl >= kWarmup * 1e6).toList()
        : mine;
    timings.removeWhere((f) => bs(f) < m.endTl);
    final build =
        measured.map((f) => f.buildDuration.inMicroseconds / 1000).toList();
    final raster =
        measured.map((f) => f.rasterDuration.inMicroseconds / 1000).toList();

    // Does every frame start (our tick) fall inside exactly the build phase of one FrameTiming?
    var matchedTicks = 0;
    for (final tl in m.tickTl) {
      if (_timingAt(mine, tl) != null) matchedTicks++;
    }

    // Dig latency, the SPEC_V2 rule: from before the carve to the start of the first frame after the frame
    // that drew the new mesh.
    final done = m.digs.where((d) => d.latencyMs >= 0).toList();
    final latMs = done.map((d) => d.latencyMs).toList();
    final latFrames = done.map((d) => d.latencyFrames).toList();
    // Also: from before the carve to rasterFinish of the frame that drew the new mesh (that frame is found
    // by the instant its tick started, which lies inside its FrameTiming build phase).
    final rasterLat = <double>[];
    for (final d in done) {
      final f = _timingAt(mine, d.applyTl);
      if (f != null) {
        rasterLat.add(
            (f.timestampInMicroseconds(FramePhase.rasterFinish) - d.startTl) /
                1000);
      }
    }

    final rss = ProcessInfo.currentRss;
    if (rss > rssPeak) rssPeak = rss;
    final buildMode =
        kReleaseMode ? 'release' : (kProfileMode ? 'profile' : 'debug');
    final notes = [
      'frame ms = wall-clock difference between successive onTick starts (Stopwatch); vsync cannot be turned off, '
          'the display limits the frame rate.',
      'dig: clock from before carve() to the start of the first frame after the frame that applied the last re-meshed '
          'chunk; frames = frame starts in between.',
      'dig_latency_raster: same start, stopped at rasterFinish of the frame that drew the mesh (CPU side of the raster '
          'thread, the GPU may still be working); ticks matched to a FrameTiming: $matchedTicks/${m.tickTl.length}.',
      'api is inferred from GpuContext.doesSupportFramebufferRenderMipmap; the proof is the logcat line "Using the '
          'Impeller rendering backend".',
      'triangles = terrain $trisTerrain + flowers $trisFlowers ($kFlowers x $flowerTris); the keeper is not counted.',
      if (kBackendRequested.isNotEmpty)
        'manifest ImpellerBackend=$kBackendRequested (the engine honours it in debug and profile only, ignores it in release).',
      'meshing on ${pool.workers} isolates; sun shadow: one cascade 2048^2 bilinear PCF 50 m, flowers receive only.',
    ].join(' ');
    final result = <String, Object?>{
      'engine': 'flutter',
      'version':
          'Flutter 3.47.8 (Dart ${Platform.version.split(' ').first}) + flutter_scene 0.25.1',
      'variant': kVariant,
      'build': buildMode,
      'api': api,
      'minute': m.number,
      'frames': m.all.length,
      'seconds': m.seconds,
      'size': renderSize,
      'all': _pcts(m.all),
      'day': _pcts(m.day),
      'night': _pcts(m.night),
      'dig': _pcts(m.dig),
      'dig_latency': {
        'avg_ms': _r2(_avg(latMs)),
        'max_ms': _r2(_max(latMs)),
        'avg_frames': _r2(_avg(latFrames)),
        'n': done.length,
      },
      'dig_latency_raster': {
        'avg_ms': _r2(_avg(rasterLat)),
        'max_ms': _r2(_max(rasterLat)),
        'n': rasterLat.length,
      },
      'triangles': trisTerrain + trisFlowers,
      'triangles_terrain': trisTerrain,
      'triangles_flowers': trisFlowers,
      'world_build_ms': _r2(gridMs + worldMeshMs + floraMs),
      'shadows': kShadows,
      'build_ms': _pcts(build),
      'raster_ms': _pcts(raster),
      'frame_timings': measured.length,
      'tick_matched': [matchedTicks, m.tickTl.length],
      'screen': screenSize,
      'pixel_ratio': _r2(renderRatio),
      'startup_ms': startupMs,
      'draw_calls': drawsSample,
      'draw_calls_max': maxDraws,
      'rss_mb': {
        'now': _r2(rss / 1048576),
        'peak': _r2(math.max(rssPeak, ProcessInfo.maxRss) / 1048576)
      },
      'grid_ms': _r2(gridMs),
      'world_mesh_ms': _r2(worldMeshMs),
      'flora_ms': _r2(floraMs),
      'notes': notes,
    };
    final text = jsonEncode(result);
    final parts = <String>[
      for (var i = 0; i < text.length; i += kPartChars)
        text.substring(i, math.min(text.length, i + kPartChars))
    ];
    for (var i = 0; i < parts.length; i++) {
      _log('STUDY_RESULT ${m.number} ${i + 1}/${parts.length} ${parts[i]}');
    }
    final out = Platform.environment['BENCH_OUT'];
    if (out != null && out.isNotEmpty && m.number == 1) {
      File(out).writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(result)}\n');
    }
    if (minutesToRun > 0 && m.number >= minutesToRun) {
      await stdout.flush();
      exit(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    screenSize = [
      view.physicalSize.width.round(),
      view.physicalSize.height.round()
    ];
    return Scaffold(
      backgroundColor: const Color(0xFF0A0F2E),
      body: RepaintBoundary(
          key: shotKey,
          child: Stack(children: [
            if (ready)
              Positioned.fill(
                child: LayoutBuilder(builder: (context, c) {
                  // Render scale 1.0: one render pixel per physical pixel (macOS: 1280x720 points at ratio 1).
                  renderRatio = Platform.isMacOS ? 1.0 : view.devicePixelRatio;
                  renderSize = [
                    (c.maxWidth * renderRatio).round(),
                    (c.maxHeight * renderRatio).round()
                  ];
                  return SceneView(
                    scene,
                    cameraBuilder: _camera,
                    onTick: _onTick,
                    pixelRatio: Platform.isMacOS ? 1.0 : null,
                  );
                }),
              )
            else
              const Center(
                  child: Text('building the planet…',
                      style: TextStyle(color: Colors.white70))),
            SafeArea(
              minimum: const EdgeInsets.all(8),
              child: Stack(children: [
                Positioned(
                  left: 0,
                  top: 0,
                  child: ValueListenableBuilder<String>(
                    valueListenable: hud,
                    builder: (_, v, _) => Text(v,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontFeatures: [FontFeature.tabularFigures()],
                            shadows: [Shadow(blurRadius: 2)])),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child:
                      ElevatedButton(onPressed: () {}, child: const Text('Dig')),
                ),
              ]),
            ),
          ])),
    );
  }
}
