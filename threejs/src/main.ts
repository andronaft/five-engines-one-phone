import * as THREE from 'three';
import { World } from './world';
import { makeFlowers } from './flowers';
import { NC } from './constants';

// Compile-time switches (vite.config.ts, build_v2.sh): shadows on/off, and the uncapped loop.
declare const __SHADOWS__: boolean;
declare const __UNCAPPED__: boolean;
declare const __CULLED__: boolean;

const tModule = performance.now();
let tDensity = 0, tFlowers = 0, startupMs = 0;
const MINUTE_S = 60, WARMUP_S = 2;
const params = new URLSearchParams(location.search);

// ---------- renderer ----------
const renderer = new THREE.WebGLRenderer({ antialias: false, powerPreference: 'high-performance' });
const dpr = params.has('dpr') ? Number(params.get('dpr')) : window.devicePixelRatio;
renderer.setPixelRatio(dpr);
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = __SHADOWS__;
renderer.shadowMap.type = THREE.PCFShadowMap;
document.body.prepend(renderer.domElement);
const gl = renderer.getContext();
const dbg = gl.getExtension('WEBGL_debug_renderer_info');
const glRenderer = dbg ? String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL)) : String(gl.getParameter(gl.RENDERER));

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(60, window.innerWidth / window.innerHeight, 0.1, 1000);
window.addEventListener('resize', () => {
  renderer.setSize(window.innerWidth, window.innerHeight);
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
});

// ---------- sky, fog, lights ----------
const DAY_H = new THREE.Color(0xbfe3ee), DAY_Z = new THREE.Color(0x4a9be0);
const NIGHT_H = new THREE.Color(0x232f63), NIGHT_Z = new THREE.Color(0x0a0f2e);
const skyU = { horizon: { value: new THREE.Color() }, zenith: { value: new THREE.Color() }, up: { value: new THREE.Vector3(0, 1, 0) } };
const sky = new THREE.Mesh(
  new THREE.SphereGeometry(500, 32, 16),
  new THREE.ShaderMaterial({
    uniforms: skyU, side: THREE.BackSide, depthWrite: false, fog: false,
    vertexShader: `varying vec3 vDir; void main(){ vDir = normalize((modelMatrix * vec4(position,1.0)).xyz - cameraPosition);
      gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); gl_Position.z = gl_Position.w; }`,
    fragmentShader: `uniform vec3 horizon; uniform vec3 zenith; uniform vec3 up; varying vec3 vDir;
      void main(){ float h = clamp(dot(normalize(vDir), up), 0.0, 1.0); gl_FragColor = vec4(mix(horizon, zenith, pow(h, 0.6)), 1.0);
      #include <colorspace_fragment>
      }`,
  }),
);
sky.renderOrder = -1;
sky.frustumCulled = false;
scene.add(sky);
scene.fog = new THREE.Fog(0xbfe3ee, 30, 120);
const ambient = new THREE.AmbientLight(0xffffff, 0.8);
scene.add(ambient);
const sun = new THREE.DirectionalLight(0xfff4e0, 2.5);
sun.castShadow = __SHADOWS__;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -25, right: 25, top: 25, bottom: -25, near: 1, far: 120 });
sun.shadow.bias = -0.0005;
scene.add(sun, sun.target);

// ---------- keeper ----------
const keeper = new THREE.Group();
const body = new THREE.Mesh(new THREE.ConeGeometry(0.35, 0.9, 12), new THREE.MeshLambertMaterial({ color: 0xa32e52 }));
body.position.y = 0.45;
const head = new THREE.Mesh(new THREE.SphereGeometry(0.22, 16, 12), new THREE.MeshLambertMaterial({ color: 0xf2d2b6 }));
head.position.y = 1.0;
const lantern = new THREE.Mesh(new THREE.SphereGeometry(0.08, 10, 8), new THREE.MeshBasicMaterial({ color: 0xffd27a }));
lantern.position.set(0.35, 0.6, -0.15);
const lamp = new THREE.PointLight(0xffd6a0, 4, 6, 2);
lantern.add(lamp);
keeper.add(body, head, lantern);
for (const m of [body, head]) { m.castShadow = __SHADOWS__; m.receiveShadow = __SHADOWS__; } // the lantern casts none
scene.add(keeper);
const keeperTris = [body, head, lantern].reduce((s, m) => s + (m.geometry.index ? m.geometry.index.count : m.geometry.getAttribute('position').count) / 3, 0);

// ---------- HUD ----------
const hud = document.getElementById('hud')!;
const perfMem = (performance as unknown as { memory?: { usedJSHeapSize: number } }).memory;
const memMB = () => (perfMem ? perfMem.usedJSHeapSize / 1048576 : NaN);

// ---------- world ----------
const terrainMat = new THREE.MeshLambertMaterial({ vertexColors: true });
const workerCount = Math.max(2, Math.min(8, (navigator.hardwareConcurrency || 4) - 1));
const world = new World(terrainMat, workerCount);
scene.add(world.group);
const uTime = { value: 0 };

// ---------- output (SPEC_V2): every line is far shorter than 900 characters ----------
function emitError(text: string) {
  for (let i = 0; i < text.length; i += 700) console.log('STUDY_ERROR ' + text.slice(i, i + 700).replace(/\s+/g, ' '));
}
window.addEventListener('error', (e) => emitError(`${e.message} at ${e.filename}:${e.lineno}:${e.colno} ${e.error && e.error.stack ? e.error.stack : ''}`));
window.addEventListener('unhandledrejection', (e) => emitError(`unhandled rejection: ${e.reason && e.reason.stack ? e.reason.stack : String(e.reason)}`));

// ---------- statistics ----------
type Stats = { p50: number; p95: number; p99: number; max: number } | null;
function stats(a: number[]): Stats {
  if (!a.length) return null;
  const s = Float64Array.from(a).sort();
  const q = (p: number) => s[Math.min(s.length - 1, Math.floor(p * (s.length - 1)))];
  const r = (v: number) => +v.toFixed(3);
  return { p50: r(q(0.5)), p95: r(q(0.95)), p99: r(q(0.99)), max: r(s[s.length - 1]) };
}
// all frames, day frames, night frames, and the digging window (scene seconds 20..36)
class Series {
  all: number[] = []; day: number[] = []; night: number[] = []; dig: number[] = [];
  push(v: number, isDay: boolean, inDig: boolean) {
    this.all.push(v); (isDay ? this.day : this.night).push(v); if (inDig) this.dig.push(v);
  }
  out() { return { all: stats(this.all), day: stats(this.day), night: stats(this.night), dig: stats(this.dig) }; }
}
type Minute = { n: number; frame: Series; work: Series; gpu: Series; digMs: number[]; digFrames: number[]; frames: number };
let minute: Minute = newMinute(1);
function newMinute(n: number): Minute {
  return { n, frame: new Series(), work: new Series(), gpu: new Series(), digMs: [], digFrames: [], frames: 0 };
}

// ---------- GPU time (EXT_disjoint_timer_query_webgl2), only if the WebView offers it ----------
const gl2 = renderer.getContext() as WebGL2RenderingContext;
const timerExt = gl2.getExtension('EXT_disjoint_timer_query_webgl2') as { TIME_ELAPSED_EXT: number; GPU_DISJOINT_EXT: number } | null;
type Pending = { q: WebGLQuery; series: Series | null; isDay: boolean; inDig: boolean };
const pendingQ: Pending[] = [];
let gpuSamples = 0, gpuDisjoint = 0, gpuDropped = 0;
function pollGpu() {
  if (!timerExt) return;
  while (pendingQ.length) {
    const p = pendingQ[0];
    if (!gl2.getQueryParameter(p.q, gl2.QUERY_RESULT_AVAILABLE)) break;
    pendingQ.shift();
    const disjoint = gl2.getParameter(timerExt.GPU_DISJOINT_EXT);
    if (disjoint) gpuDisjoint++;
    else if (p.series) { p.series.push(Number(gl2.getQueryParameter(p.q, gl2.QUERY_RESULT)) / 1e6, p.isDay, p.inDig); gpuSamples++; }
    gl2.deleteQuery(p.q);
  }
}

// ---------- scene state ----------
type Dig = { id: number; t0: number; f0: number; chunks: number[] };
let digSeq = 0, nextDig = 0;
let digsOpen: Dig[] = [];     // carved, not yet on screen
let digsDrawn: Dig[] = [];    // drawn by the last frame, closed at the start of the next frame
let frameIdx = 0;             // global frame-start counter after the world is ready
let sceneT0 = 0, lastStart = 0, ready = false;
let worldBuildMs = 0, meshStart = 0, initialChunks = 0, densityMs = 0, flowerTris = 0;
let memPeak = 0, drawCalls = 0, drawCallsMax = 0;
let sent6 = false, sent28 = false, sent50 = false;
let prev: { isDay: boolean; inDig: boolean; counted: boolean } | null = null;
let isDay = true;
let tBuild0 = 0;

const DIG_FROM = new THREE.Vector3(0, 50, 0), DIG_TO = new THREE.Vector3(0, 20, 12);
const up = new THREE.Vector3(), fwd = new THREE.Vector3(), right = new THREE.Vector3(), tmp = new THREE.Vector3();
const basis = new THREE.Matrix4();
let keeperPos = new THREE.Vector3(0, 50, 0);

// Keeper path: the great circle through (0,50,0) and (50,0,0) at 3 m/s (angle = arc / 50 m).
// It walks for 20 s, arriving at the top at t = 20, stands still until t = 35, then walks on.
function keeperAngle(t: number): number {
  const s = t < 20 ? (t - 20) * 3 : t <= 35 ? 0 : (t - 35) * 3;
  return s / 50;
}

function placeKeeper(t: number) {
  const a = keeperAngle(t);
  up.set(Math.sin(a), Math.cos(a), 0);
  fwd.set(Math.cos(a), -Math.sin(a), 0);
  if (!(t >= 20 && t <= 35 && t > 0)) {
    // snap: march the density along -up in 0.1 m steps from 8 m above the nominal radius
    let r = 58;
    while (r > 30 && world.sample(up.x * r, up.y * r, up.z * r) <= 0) r -= 0.1;
    keeperPos = up.clone().multiplyScalar(r);
  }
  right.crossVectors(fwd, up);
  basis.makeBasis(right, up, tmp.copy(fwd).negate()); // local -Z = forward
  keeper.position.copy(keeperPos);
  keeper.quaternion.setFromRotationMatrix(basis);
  // camera: 6 m behind, 2.5 m above, in the keeper's frame; looks at the head
  camera.position.copy(keeperPos).addScaledVector(fwd, -6).addScaledVector(up, 2.5);
  camera.up.copy(up);
  camera.lookAt(tmp.copy(keeperPos).addScaledVector(up, 1.0));
}

const sunDir = new THREE.Vector3();
function lighting(t: number) {
  const a = (2 * Math.PI * t) / 60;
  sunDir.set(-Math.sin(a), Math.cos(a), 0); // direction TO the sun (SPEC_V2), overhead at t = 0, 
  const elev = sunDir.dot(up); // above the keeper's horizon?
  isDay = elev > 0.001;
  const blend = THREE.MathUtils.smoothstep(elev, -0.1, 0.15); // sky and ambient fade
  skyU.horizon.value.copy(NIGHT_H).lerp(DAY_H, blend);
  skyU.zenith.value.copy(NIGHT_Z).lerp(DAY_Z, blend);
  skyU.up.value.copy(up);
  (scene.fog as THREE.Fog).color.copy(skyU.horizon.value);
  // By day the sun and its shadow pass are on; by night both are off (the light leaves the scene, so three.js
  // skips the shadow-map pass completely). Both light configurations are compiled before the clock starts.
  sun.visible = isDay;
  sun.intensity = 2.5 * THREE.MathUtils.smoothstep(elev, 0.0, 0.15);
  ambient.intensity = 0.25 + 0.55 * blend;
  sun.position.copy(keeperPos).addScaledVector(sunDir, 50);
  sun.target.position.copy(keeperPos);
  sky.position.copy(camera.position);
}

// ---------- one result line group per minute ----------
function emitMinute(m: Minute, secondsWall: number) {
  const dm = m.digMs, df = m.digFrames;
  const terrain = world.terrainTris();
  const result = {
    engine: 'three.js', version: `r${THREE.REVISION}`, variant: (__CULLED__ ? 'culled-' : '') + (__UNCAPPED__ ? 'uncapped' : (__SHADOWS__ ? 'shadows' : 'noshadows')),
    build: import.meta.env.PROD ? 'release' : 'dev', api: 'webgl2', minute: m.n, frames: m.frame.all.length,
    seconds: +secondsWall.toFixed(2), size: [gl2.drawingBufferWidth, gl2.drawingBufferHeight],
    ...m.frame.out(),
    dig_latency: { avg_ms: dm.length ? +(dm.reduce((a, b) => a + b, 0) / dm.length).toFixed(2) : null, max_ms: dm.length ? +Math.max(...dm).toFixed(2) : null,
      avg_frames: df.length ? +(df.reduce((a, b) => a + b, 0) / df.length).toFixed(2) : null, n: dm.length },
    triangles: terrain, triangles_flowers: flowerTris, triangles_keeper: keeperTris,
    world_build_ms: +worldBuildMs.toFixed(1), shadows: __SHADOWS__,
    work_ms: m.work.out(),
    gpu_ms: timerExt ? m.gpu.out() : null,
    gpu_timer: { available: !!timerExt, ext: 'EXT_disjoint_timer_query_webgl2', samples: gpuSamples, disjoint: gpuDisjoint, dropped: gpuDropped },
    fps_avg: +(1000 * m.frame.all.length / Math.max(1, m.frame.all.reduce((a, b) => a + b, 0))).toFixed(1),
    draw_calls_max: drawCallsMax, dpr, loop: __UNCAPPED__ ? 'MessageChannel + 1-pixel readPixels (waits for the GPU)' : 'requestAnimationFrame',
    mem_js_heap_mb: { peak: +memPeak.toFixed(1), end: +memMB().toFixed(1) },
    renderer: glRenderer,
    notes: 'frame_ms = start-to-start of frames (performance.now at callback start); work_ms = main-thread time of the frame callback' +
      (__UNCAPPED__ ? ' including the GPU wait' : '') + '; gpu_ms = timer query around render() if gpu_timer.available. Minute 1 skips scene seconds 0..2. Meshing in Web Workers.',
  };
  const text = JSON.stringify(result);
  const parts = Math.ceil(text.length / 700);
  for (let i = 0; i < parts; i++) console.log(`STUDY_RESULT ${m.n} ${i + 1}/${parts} ${text.slice(i * 700, (i + 1) * 700)}`);
  (window as unknown as { __RESULTS: unknown[] }).__RESULTS ??= [];
  (window as unknown as { __RESULTS: unknown[] }).__RESULTS.push(result);
}

// ---------- the frame ----------
let hudNext = 0, hudLast = 0, hudFrames = 0;
const pix = new Uint8Array(4);
let minuteWall0 = 0;

function frame() {
  const now = performance.now();
  if (!ready) { loading(); return; }
  frameIdx++;

  // 1. the frame time of the previous frame: start to start
  if (prev) {
    const dt = now - lastStart;
    if (prev.counted) { minute.frame.push(dt, prev.isDay, prev.inDig); minute.frames++; }
  }
  lastStart = now;
  // 2. digs the previous frame put on screen end here, at the start of this frame
  for (const d of digsDrawn) { minute.digMs.push(now - d.t0); minute.digFrames.push(frameIdx - d.f0); }
  digsDrawn = [];

  let t = (now - sceneT0) / 1000;
  if (t >= MINUTE_S) { // minute over: report, then the scene starts again from 0
    emitMinute(minute, (now - minuteWall0) / 1000);
    minute = newMinute(minute.n + 1);
    minuteWall0 = now; sceneT0 = now; t = 0; nextDig = 0; prev = null;
  }
  uTime.value = t;
  if (minute.n === 1) {
    if (!sent6 && t >= 6) { sent6 = true; console.log('STUDY_T 6'); }
    if (!sent28 && t >= 28) { sent28 = true; console.log('STUDY_T 28'); }
    if (!sent50 && t >= 50) { sent50 = true; console.log('STUDY_T 50'); }
  }

  // 3. digs: every 0.25 s of scene time from t = 20 s, 60 digs. The clock starts BEFORE the carve.
  while (nextDig < 60 && t >= 20 + nextDig * 0.25) {
    const t0 = performance.now();
    const c = tmp.copy(DIG_FROM).lerp(DIG_TO, nextDig / 59);
    const id = ++digSeq;
    digsOpen.push({ id, t0, f0: frameIdx, chunks: world.dig(c.x, c.y, c.z, 2.0, 3.0, id) });
    nextDig++;
  }

  placeKeeper(t);
  lighting(t);
  pollGpu();
  let q: WebGLQuery | null = null;
  if (timerExt && pendingQ.length < 12) { q = gl2.createQuery(); gl2.beginQuery(timerExt.TIME_ELAPSED_EXT, q!); }
  else if (timerExt) gpuDropped++;
  renderer.render(scene, camera);
  if (q) { gl2.endQuery(timerExt!.TIME_ELAPSED_EXT); }
  const inDig = t >= 20 && t < 36;
  if (q) pendingQ.push({ q, series: minute.n === 1 && t < WARMUP_S ? null : minute.gpu, isDay, inDig }); // seconds 0..2 of minute 1 are left out
  if (__UNCAPPED__) gl2.readPixels(0, 0, 1, 1, gl2.RGBA, gl2.UNSIGNED_BYTE, pix); // blocks until the GPU has finished this frame

  drawCalls = renderer.info.render.calls;
  if (t >= WARMUP_S || minute.n > 1) drawCallsMax = Math.max(drawCallsMax, drawCalls);

  // a dig is on screen once every chunk it touched has a mesh of its version or newer and a frame was drawn after that
  digsOpen = digsOpen.filter((d) => {
    if (d.chunks.every((c) => world.applied[c] >= d.id)) { digsDrawn.push(d); return false; }
    return true;
  });

  const mem = memMB();
  if (mem > memPeak) memPeak = mem;
  hudFrames++;
  if (now >= hudNext) {
    const span = now - hudLast;
    hud.textContent = `${(1000 * hudFrames / Math.max(1, span)).toFixed(0)} fps  ${(span / Math.max(1, hudFrames)).toFixed(2)} ms  ${isNaN(mem) ? '-' : mem.toFixed(0) + ' MB heap'}  t ${t.toFixed(1)}  min ${minute.n}`;
    hudNext = now + 250; hudLast = now; hudFrames = 0;
  }

  // 4. this frame's own numbers
  const counted = !(minute.n === 1 && t < WARMUP_S);
  const work = performance.now() - now;
  if (counted) minute.work.push(work, isDay, inDig);
  prev = { isDay, inDig, counted };
}

// Before the world is ready nothing is drawn: wait until every initial chunk has its mesh, compile both light
// configurations, then the first real frame prints STUDY_WORLD_READY and starts the bench clock.
function loading() {
  if (initialChunks > 0) {
    let ok = true;
    for (let c = 0; c < NC * NC * NC; c++) if (world.requested[c] === 0 && world.applied[c] < 0) { ok = false; break; }
    if (ok) {
      worldBuildMs = performance.now() - tBuild0;
      placeKeeper(0); lighting(0);
      for (const vis of [true, false, true]) { sun.visible = vis; renderer.render(scene, camera); } // shader programs for day and night
      gl2.finish();
      startupMs = performance.now();
      console.log(`FIRST_FRAME ${startupMs.toFixed(1)}`);
      ready = true;
      sceneT0 = performance.now(); minuteWall0 = sceneT0;
      // the first frame of the bench: scene time 0
      console.log(`STUDY_WORLD_READY world_build_ms=${worldBuildMs.toFixed(0)} density_ms=${densityMs.toFixed(0)} chunks=${initialChunks} size=${gl2.drawingBufferWidth}x${gl2.drawingBufferHeight} dpr=${dpr}`);
      frame();
    }
  }
}

// ---------- the loop ----------
// capped: requestAnimationFrame (the screen's pace). uncapped: a MessageChannel hop per frame, no rAF; frame() ends with a
// 1-pixel readPixels that blocks until the GPU is done, so the frame time is what a frame really costs.
let chan: MessageChannel | null = null;
function schedule() {
  if (__UNCAPPED__) chan!.port2.postMessage(0);
  else requestAnimationFrame(tick);
}
function tick() { try { frame(); } finally { schedule(); } }
if (__UNCAPPED__) { chan = new MessageChannel(); chan.port1.onmessage = tick; }


async function start() {
  tBuild0 = performance.now();
  densityMs = await world.buildDensity();
  tDensity = performance.now();
  console.log(`DENSITY ${densityMs.toFixed(1)} ms on ${workerCount} workers`);
  const flowers = makeFlowers(world, 2000, uTime, __CULLED__);
  flowerTris = flowers.trisPerFlower * 2000;
  scene.add(flowers.mesh);
  tFlowers = performance.now();
  meshStart = performance.now();
  initialChunks = world.meshAll();
  schedule();
}
start();
