//! Density grid, surface nets and flat-shaded chunk meshes (SPEC.md 1-3).

pub const N: usize = 128; // points per axis
pub const HALF: i32 = 64; // grid index i = coordinate + 64
pub const CHUNK: usize = 16;
pub const CHUNKS: usize = N / CHUNK; // 8 per axis
/// A chunk mesher reads points [c0 - 1, c0 + 16] on every axis.
pub const SUB: usize = CHUNK + 2;

#[inline]
pub fn idx(x: usize, y: usize, z: usize) -> usize {
    (x * N + y) * N + z
}

pub fn chunk_origin(ci: usize) -> [usize; 3] {
    [(ci / (CHUNKS * CHUNKS)) * CHUNK, ((ci / CHUNKS) % CHUNKS) * CHUNK, (ci % CHUNKS) * CHUNK]
}

pub fn chunk_index(cx: usize, cy: usize, cz: usize) -> usize {
    (cx * CHUNKS + cy) * CHUNKS + cz
}

/// Fills x-slab `x` of the grid (the caller runs slabs in parallel).
pub fn fill_slab(x: usize, slab: &mut [f32]) {
    for y in 0..N {
        for z in 0..N {
            let p = [x as i32 - HALF, y as i32 - HALF, z as i32 - HALF];
            slab[y * N + z] = crate::noise::density(p[0] as f64, p[1] as f64, p[2] as f64) as f32;
        }
    }
}

/// Trilinear density at any point; outside the grid is air.
pub fn sample(grid: &[f32], p: [f32; 3]) -> f32 {
    let g = [p[0] + HALF as f32, p[1] + HALF as f32, p[2] + HALF as f32];
    if g.iter().any(|v| *v < 0.0 || *v >= (N - 1) as f32) {
        return -1.0;
    }
    let i = [g[0] as usize, g[1] as usize, g[2] as usize];
    let f = [g[0] - i[0] as f32, g[1] - i[1] as f32, g[2] - i[2] as f32];
    let d = |a: usize, b: usize, c: usize| grid[idx(i[0] + a, i[1] + b, i[2] + c)];
    let x00 = d(0, 0, 0) + (d(1, 0, 0) - d(0, 0, 0)) * f[0];
    let x10 = d(0, 1, 0) + (d(1, 1, 0) - d(0, 1, 0)) * f[0];
    let x01 = d(0, 0, 1) + (d(1, 0, 1) - d(0, 0, 1)) * f[0];
    let x11 = d(0, 1, 1) + (d(1, 1, 1) - d(0, 1, 1)) * f[0];
    let y0 = x00 + (x10 - x00) * f[1];
    let y1 = x01 + (x11 - x01) * f[1];
    y0 + (y1 - y0) * f[2]
}

/// Does chunk `ci` contain the surface (its points [c0, c0 + 16] have both signs)?
pub fn chunk_has_surface(grid: &[f32], ci: usize) -> bool {
    let o = chunk_origin(ci);
    let (mut solid, mut air) = (false, false);
    for x in o[0]..(o[0] + CHUNK + 1).min(N) {
        for y in o[1]..(o[1] + CHUNK + 1).min(N) {
            for z in o[2]..(o[2] + CHUNK + 1).min(N) {
                if grid[idx(x, y, z)] > 0.0 {
                    solid = true
                } else {
                    air = true
                }
                if solid && air {
                    return true;
                }
            }
        }
    }
    false
}

/// Copies the 18^3 points a chunk mesher needs (runs on the main thread, ~6k floats).
pub fn copy_sub(grid: &[f32], ci: usize) -> Vec<f32> {
    let o = chunk_origin(ci);
    let mut out = vec![-1.0f32; SUB * SUB * SUB];
    for lx in 0..SUB {
        let gx = o[0] as i32 - 1 + lx as i32;
        if gx < 0 || gx >= N as i32 {
            continue;
        }
        for ly in 0..SUB {
            let gy = o[1] as i32 - 1 + ly as i32;
            if gy < 0 || gy >= N as i32 {
                continue;
            }
            let row = idx(gx as usize, gy as usize, 0);
            for lz in 0..SUB {
                let gz = o[2] as i32 - 1 + lz as i32;
                if gz < 0 || gz >= N as i32 {
                    continue;
                }
                out[(lx * SUB + ly) * SUB + lz] = grid[row + gz as usize];
            }
        }
    }
    out
}

#[derive(Default)]
pub struct MeshData {
    pub positions: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub colors: Vec<[f32; 4]>,
}

impl MeshData {
    pub fn triangles(&self) -> usize {
        self.positions.len() / 3
    }
}

pub struct Palette {
    pub grass: [f32; 4],
    pub soil: [f32; 4],
    pub stone: [f32; 4],
}

const CORNERS: [[usize; 3]; 8] =
    [[0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0], [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1]];
const EDGES: [[usize; 2]; 12] = [
    [0, 1], [2, 3], [4, 5], [6, 7], // x
    [0, 2], [1, 3], [4, 6], [5, 7], // y
    [0, 4], [1, 5], [2, 6], [3, 7], // z
];

/// Surface nets over one chunk. `sub` is the 18^3 copy from `copy_sub`, `ci` the chunk index.
pub fn mesh_chunk(sub: &[f32], ci: usize, pal: &Palette) -> MeshData {
    const C: usize = SUB - 1; // 17 cells per axis in the copy
    let o = chunk_origin(ci);
    let base = [
        o[0] as f32 - 1.0 - HALF as f32,
        o[1] as f32 - 1.0 - HALF as f32,
        o[2] as f32 - 1.0 - HALF as f32,
    ];
    let d = |x: usize, y: usize, z: usize| sub[(x * SUB + y) * SUB + z];

    // One vertex per cell the surface crosses: the mean of the edge crossings.
    let mut verts: Vec<Option<[f32; 3]>> = vec![None; C * C * C];
    for x in 0..C {
        for y in 0..C {
            for z in 0..C {
                let mut v = [0f32; 8];
                let mut mask = 0u8;
                for (k, c) in CORNERS.iter().enumerate() {
                    v[k] = d(x + c[0], y + c[1], z + c[2]);
                    if v[k] > 0.0 {
                        mask |= 1 << k;
                    }
                }
                if mask == 0 || mask == 255 {
                    continue;
                }
                let mut sum = [0f32; 3];
                let mut n = 0.0;
                for e in EDGES {
                    let (a, b) = (v[e[0]], v[e[1]]);
                    if (a > 0.0) == (b > 0.0) {
                        continue;
                    }
                    let t = a / (a - b);
                    let (ca, cb) = (CORNERS[e[0]], CORNERS[e[1]]);
                    for k in 0..3 {
                        sum[k] += ca[k] as f32 + (cb[k] as f32 - ca[k] as f32) * t;
                    }
                    n += 1.0;
                }
                verts[(x * C + y) * C + z] = Some([
                    base[0] + x as f32 + sum[0] / n,
                    base[1] + y as f32 + sum[1] / n,
                    base[2] + z as f32 + sum[2] / n,
                ]);
            }
        }
    }
    let cell = |x: usize, y: usize, z: usize| verts[(x * C + y) * C + z];

    let mut out = MeshData::default();
    let color_of = |p: [f32; 3]| {
        let r = (p[0] * p[0] + p[1] * p[1] + p[2] * p[2]).sqrt();
        if r > 49.0 {
            pal.grass
        } else if r >= 45.0 {
            pal.soil
        } else {
            pal.stone
        }
    };
    let mut push_tri = |a: [f32; 3], b: [f32; 3], c: [f32; 3], outward: [f32; 3]| {
        let u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
        let v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
        let mut nrm = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
        let len = (nrm[0] * nrm[0] + nrm[1] * nrm[1] + nrm[2] * nrm[2]).sqrt();
        let (b, c) = if nrm[0] * outward[0] + nrm[1] * outward[1] + nrm[2] * outward[2] < 0.0 {
            nrm = [-nrm[0], -nrm[1], -nrm[2]];
            (c, b)
        } else {
            (b, c)
        };
        let nrm = if len > 1e-12 { [nrm[0] / len, nrm[1] / len, nrm[2] / len] } else { outward };
        for p in [a, b, c] {
            out.positions.push(p);
            out.normals.push(nrm);
            out.colors.push(color_of(p));
        }
    };

    // Quads across crossed edges that start at the chunk's own points (local 1..=16).
    for x in 1..=CHUNK {
        for y in 1..=CHUNK {
            for z in 1..=CHUNK {
                let p = [x, y, z];
                let s0 = d(x, y, z) > 0.0;
                for a in 0..3 {
                    let mut q = p;
                    q[a] += 1;
                    if q[a] >= SUB {
                        continue;
                    }
                    let s1 = d(q[0], q[1], q[2]) > 0.0;
                    if s0 == s1 {
                        continue;
                    }
                    let (b, c) = ((a + 1) % 3, (a + 2) % 3);
                    let mut outward = [0f32; 3];
                    outward[a] = if s0 { 1.0 } else { -1.0 };
                    let c0 = p;
                    let mut c1 = p;
                    c1[b] -= 1;
                    let mut c2 = c1;
                    c2[c] -= 1;
                    let mut c3 = p;
                    c3[c] -= 1;
                    let (Some(v0), Some(v1), Some(v2), Some(v3)) = (
                        cell(c0[0], c0[1], c0[2]),
                        cell(c1[0], c1[1], c1[2]),
                        cell(c2[0], c2[1], c2[2]),
                        cell(c3[0], c3[1], c3[2]),
                    ) else {
                        continue;
                    };
                    push_tri(v0, v1, v2, outward);
                    push_tri(v0, v2, v3, outward);
                }
            }
        }
    }
    out
}
