// The density grid lives on the main thread; workers build it in slabs and mesh chunks from padded copies.
import * as THREE from 'three';
import { N, HALF, CS, NC, PAD } from './constants';
import MesherWorker from './mesher.worker?worker';

type MeshResult = { type: 'mesh'; chunk: number; version: number; pos: Float32Array; nrm: Float32Array; col: Float32Array; tris: number; ms: number };
type Job = { chunk: number; version: number };

export class World {
  grid = new Float32Array(N * N * N);
  group = new THREE.Group();
  material: THREE.Material;
  meshes = new Map<number, THREE.Mesh>();
  chunkTris = new Int32Array(NC * NC * NC);
  requested = new Int32Array(NC * NC * NC).fill(-1); // latest version asked for, per chunk
  applied = new Int32Array(NC * NC * NC).fill(-1);   // latest version on screen, per chunk
  workers: Worker[] = [];
  idle: Worker[] = [];
  queue: Job[] = [];
  workerMeshMs = 0;
  meshJobs = 0;
  onApplied: (() => void) | null = null;

  constructor(material: THREE.Material, workerCount: number) {
    this.material = material;
    for (let i = 0; i < workerCount; i++) {
      const w = new MesherWorker();
      w.onmessage = (e) => this.onMessage(w, e.data);
      w.onerror = (e) => console.log('STUDY_ERROR worker: ' + e.message);
      this.workers.push(w);
    }
  }

  idx(x: number, y: number, z: number) { return (x * N + y) * N + z; }

  // Fills the grid with one slab per worker. Resolves with the wall time in ms.
  buildDensity(): Promise<number> {
    const t0 = performance.now();
    return new Promise((resolve) => {
      const n = this.workers.length;
      let left = n;
      this.workers.forEach((w, i) => {
        const x0 = Math.floor((i * N) / n), x1 = Math.floor(((i + 1) * N) / n);
        w.onmessage = (e) => {
          this.grid.set(e.data.data, x0 * N * N);
          w.onmessage = (ev) => this.onMessage(w, ev.data);
          if (--left === 0) { this.idle = [...this.workers]; resolve(performance.now() - t0); }
        };
        w.postMessage({ type: 'density', x0, x1 });
      });
    });
  }

  // Trilinear density at a world point (outside the grid: air).
  sample(x: number, y: number, z: number): number {
    const gx = x + HALF, gy = y + HALF, gz = z + HALF;
    const ix = Math.floor(gx), iy = Math.floor(gy), iz = Math.floor(gz);
    if (ix < 0 || iy < 0 || iz < 0 || ix >= N - 1 || iy >= N - 1 || iz >= N - 1) return -1;
    const fx = gx - ix, fy = gy - iy, fz = gz - iz, g = this.grid;
    const i = this.idx(ix, iy, iz), sx = N * N, sy = N;
    const c00 = g[i] + (g[i + sx] - g[i]) * fx;
    const c10 = g[i + sy] + (g[i + sx + sy] - g[i + sy]) * fx;
    const c01 = g[i + 1] + (g[i + sx + 1] - g[i + 1]) * fx;
    const c11 = g[i + sy + 1] + (g[i + sx + sy + 1] - g[i + sy + 1]) * fx;
    const c0 = c00 + (c10 - c00) * fy, c1 = c01 + (c11 - c01) * fy;
    return c0 + (c1 - c0) * fz;
  }

  // Padded 18^3 copy of the points a chunk needs (points outside the grid read as air).
  block(chunk: number): { block: Float32Array; ox: number; oy: number; oz: number; crosses: boolean } {
    const cx = chunk >> 6, cy = (chunk >> 3) & 7, cz = chunk & 7;
    const ox = cx * CS - 1, oy = cy * CS - 1, oz = cz * CS - 1;
    const b = new Float32Array(PAD * PAD * PAD);
    let pos = false, neg = false, o = 0;
    for (let x = 0; x < PAD; x++)
      for (let y = 0; y < PAD; y++)
        for (let z = 0; z < PAD; z++) {
          const gx = ox + x, gy = oy + y, gz = oz + z;
          const v = gx < 0 || gy < 0 || gz < 0 || gx >= N || gy >= N || gz >= N ? -1 : this.grid[this.idx(gx, gy, gz)];
          b[o++] = v;
          if (v > 0) pos = true; else neg = true;
        }
    return { block: b, ox, oy, oz, crosses: pos && neg };
  }

  // Queues the surface chunks; returns how many.
  meshAll(): number {
    let n = 0;
    for (let c = 0; c < NC * NC * NC; c++) {
      if (!this.block(c).crosses) continue; // cheap enough (512 x 5832 reads), keeps empty chunks off the workers
      this.request(c, 0, false);
      n++;
    }
    return n;
  }

  request(chunk: number, version: number, urgent: boolean) {
    this.requested[chunk] = version;
    const job = { chunk, version };
    if (urgent) this.queue.unshift(job); else this.queue.push(job);
    this.pump();
  }

  pump() {
    while (this.idle.length && this.queue.length) {
      const job = this.queue.shift()!;
      if (job.version < this.requested[job.chunk]) continue; // superseded before it started
      const w = this.idle.pop()!;
      const b = this.block(job.chunk);
      w.postMessage({ type: 'mesh', chunk: job.chunk, version: job.version, block: b.block, ox: b.ox, oy: b.oy, oz: b.oz }, [b.block.buffer]);
    }
  }

  onMessage(w: Worker, m: MeshResult) {
    this.idle.push(w);
    this.workerMeshMs += m.ms;
    this.meshJobs++;
    if (m.version > this.applied[m.chunk]) {
      this.applied[m.chunk] = m.version;
      this.chunkTris[m.chunk] = m.tris;
      const old = this.meshes.get(m.chunk);
      if (old) { this.group.remove(old); old.geometry.dispose(); this.meshes.delete(m.chunk); }
      if (m.tris > 0) {
        const g = new THREE.BufferGeometry();
        g.setAttribute('position', new THREE.BufferAttribute(m.pos, 3));
        g.setAttribute('normal', new THREE.BufferAttribute(m.nrm, 3));
        g.setAttribute('color', new THREE.BufferAttribute(m.col, 3));
        g.computeBoundingSphere();
        const mesh = new THREE.Mesh(g, this.material);
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.matrixAutoUpdate = false;
        this.group.add(mesh);
        this.meshes.set(m.chunk, mesh);
      }
      this.onApplied?.();
    }
    this.pump();
  }

  // Carves a sphere and re-meshes every chunk whose padded block holds a changed point. Returns those chunks.
  dig(cx: number, cy: number, cz: number, radius: number, reach: number, version: number): number[] {
    const lo = [cx, cy, cz].map((c) => Math.max(0, Math.ceil(c - reach) + HALF));
    const hi = [cx, cy, cz].map((c) => Math.min(N - 1, Math.floor(c + reach) + HALF));
    for (let x = lo[0]; x <= hi[0]; x++)
      for (let y = lo[1]; y <= hi[1]; y++)
        for (let z = lo[2]; z <= hi[2]; z++) {
          const dx = x - HALF - cx, dy = y - HALF - cy, dz = z - HALF - cz;
          const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
          if (d > reach) continue;
          const i = this.idx(x, y, z);
          this.grid[i] = Math.min(this.grid[i], d - radius);
        }
    // chunk c's block covers points 16c-1 .. 16c+16
    const cr = (l: number, h: number) => [Math.max(0, Math.ceil((l - 16) / 16)), Math.min(NC - 1, Math.floor((h + 1) / 16))];
    const [x0, x1] = cr(lo[0], hi[0]), [y0, y1] = cr(lo[1], hi[1]), [z0, z1] = cr(lo[2], hi[2]);
    const chunks: number[] = [];
    for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) chunks.push((x << 6) | (y << 3) | z);
    for (const c of chunks) this.request(c, version, true);
    return chunks;
  }

  terrainTris(): number { let t = 0; for (const v of this.chunkTris) t += v; return t; }
}
