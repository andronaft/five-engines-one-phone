// Worker: builds density slabs and surface-nets chunk meshes. Results go back as transferred typed arrays.
import { density } from './noise';
import { N, HALF, PAD, hexToLinear } from './constants';

const GRASS = hexToLinear(0x6fae4e), SOIL = hexToLinear(0x8a5a3c), STONE = hexToLinear(0x6e7684);

type DensityJob = { type: 'density'; x0: number; x1: number };
type MeshJob = { type: 'mesh'; chunk: number; version: number; block: Float32Array; ox: number; oy: number; oz: number };

self.onmessage = (e: MessageEvent<DensityJob | MeshJob>) => {
  const m = e.data;
  if (m.type === 'density') {
    const t0 = performance.now();
    const out = new Float32Array((m.x1 - m.x0) * N * N);
    let o = 0;
    for (let x = m.x0; x < m.x1; x++)
      for (let y = 0; y < N; y++)
        for (let z = 0; z < N; z++) out[o++] = density(x - HALF, y - HALF, z - HALF);
    (self as unknown as Worker).postMessage({ type: 'density', x0: m.x0, x1: m.x1, data: out, ms: performance.now() - t0 }, [out.buffer]);
  } else {
    const t0 = performance.now();
    const r = surfaceNets(m.block, m.ox, m.oy, m.oz);
    (self as unknown as Worker).postMessage(
      { type: 'mesh', chunk: m.chunk, version: m.version, pos: r.pos, nrm: r.nrm, col: r.col, tris: r.tris, ms: performance.now() - t0 },
      [r.pos.buffer, r.nrm.buffer, r.col.buffer],
    );
  }
};

// Grows on demand, reused between jobs.
let posBuf = new Float32Array(1 << 16);
const C = PAD - 1;                          // 17 cells per axis in the padded block
const cellVert = new Int32Array(C * C * C); // index of the cell's vertex in vx/vy/vz, -1 if none
const vx = new Float32Array(C * C * C), vy = new Float32Array(C * C * C), vz = new Float32Array(C * C * C);

// Surface nets on an 18^3 padded block whose point (0,0,0) is the global grid index (ox, oy, oz).
// The chunk owns the edges that start at block points 1..16 on every axis.
function surfaceNets(b: Float32Array, ox: number, oy: number, oz: number) {
  const P = PAD, P2 = PAD * PAD;
  const at = (x: number, y: number, z: number) => b[x * P2 + y * P + z];
  // 1. one vertex per crossed cell: the mean of the edge crossings
  let nv = 0;
  for (let x = 0; x < C; x++)
    for (let y = 0; y < C; y++)
      for (let z = 0; z < C; z++) {
        const ci = (x * C + y) * C + z;
        cellVert[ci] = -1;
        const d = [at(x, y, z), at(x + 1, y, z), at(x, y + 1, z), at(x + 1, y + 1, z),
                   at(x, y, z + 1), at(x + 1, y, z + 1), at(x, y + 1, z + 1), at(x + 1, y + 1, z + 1)];
        let mask = 0;
        for (let i = 0; i < 8; i++) if (d[i] > 0) mask |= 1 << i;
        if (mask === 0 || mask === 255) continue;
        let sx = 0, sy = 0, sz = 0, n = 0;
        for (let i = 0; i < 12; i++) {
          const a = EDGES[i * 2], c = EDGES[i * 2 + 1];
          if ((d[a] > 0) === (d[c] > 0)) continue;
          const t = d[a] / (d[a] - d[c]);
          sx += (a & 1) + (((c & 1) - (a & 1)) * t);
          sy += ((a >> 1) & 1) + ((((c >> 1) & 1) - ((a >> 1) & 1)) * t);
          sz += ((a >> 2) & 1) + ((((c >> 2) & 1) - ((a >> 2) & 1)) * t);
          n++;
        }
        vx[nv] = x + sx / n + ox - HALF;
        vy[nv] = y + sy / n + oy - HALF;
        vz[nv] = z + sz / n + oz - HALF;
        cellVert[ci] = nv++;
      }
  // 2. a quad across every crossed edge the chunk owns, 2 flat triangles, unshared vertices
  let nf = 0; // floats written into posBuf
  const cell = (x: number, y: number, z: number) => cellVert[(x * C + y) * C + z];
  const emit = (a: number, b2: number, c: number) => {
    if (nf + 9 > posBuf.length) { const g = new Float32Array(posBuf.length * 2); g.set(posBuf); posBuf = g; }
    posBuf[nf++] = vx[a]; posBuf[nf++] = vy[a]; posBuf[nf++] = vz[a];
    posBuf[nf++] = vx[b2]; posBuf[nf++] = vy[b2]; posBuf[nf++] = vz[b2];
    posBuf[nf++] = vx[c]; posBuf[nf++] = vy[c]; posBuf[nf++] = vz[c];
  };
  for (let x = 1; x <= 16; x++)
    for (let y = 1; y <= 16; y++)
      for (let z = 1; z <= 16; z++) {
        const d0 = at(x, y, z) > 0;
        for (let axis = 0; axis < 3; axis++) {
          const d1 = (axis === 0 ? at(x + 1, y, z) : axis === 1 ? at(x, y + 1, z) : at(x, y, z + 1)) > 0;
          if (d0 === d1) continue;
          // the 4 cells around the edge, counter-clockwise seen from +axis (b = axis+1, c = axis+2)
          let v0, v1, v2, v3;
          if (axis === 0) { v0 = cell(x, y - 1, z - 1); v1 = cell(x, y, z - 1); v2 = cell(x, y, z); v3 = cell(x, y - 1, z); }
          else if (axis === 1) { v0 = cell(x - 1, y, z - 1); v1 = cell(x - 1, y, z); v2 = cell(x, y, z); v3 = cell(x, y, z - 1); }
          else { v0 = cell(x - 1, y - 1, z); v1 = cell(x, y - 1, z); v2 = cell(x, y, z); v3 = cell(x - 1, y, z); }
          if (v0 < 0 || v1 < 0 || v2 < 0 || v3 < 0) continue;
          if (d0) { emit(v0, v1, v2); emit(v0, v2, v3); } // solid -> air along +axis: face looks +axis
          else { emit(v0, v2, v1); emit(v0, v3, v2); }
        }
      }
  const pos = posBuf.slice(0, nf);
  const nrm = new Float32Array(nf);
  const col = new Float32Array(nf);
  for (let i = 0; i < nf; i += 9) {
    const ax = pos[i + 3] - pos[i], ay = pos[i + 4] - pos[i + 1], az = pos[i + 5] - pos[i + 2];
    const bx = pos[i + 6] - pos[i], by = pos[i + 7] - pos[i + 1], bz = pos[i + 8] - pos[i + 2];
    let nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx;
    const l = Math.hypot(nx, ny, nz) || 1;
    nx /= l; ny /= l; nz /= l;
    for (let k = 0; k < 9; k += 3) {
      nrm[i + k] = nx; nrm[i + k + 1] = ny; nrm[i + k + 2] = nz;
      const r = Math.hypot(pos[i + k], pos[i + k + 1], pos[i + k + 2]);
      const c = r > 49 ? GRASS : r >= 45 ? SOIL : STONE;
      col[i + k] = c[0]; col[i + k + 1] = c[1]; col[i + k + 2] = c[2];
    }
  }
  return { pos, nrm, col, tris: nf / 9 };
}

// The 12 cube edges as corner pairs; corner bits: 1 = +x, 2 = +y, 4 = +z.
const EDGES = [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7];
