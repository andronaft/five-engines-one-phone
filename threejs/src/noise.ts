// Port of common/noise.md. Math.imul wraps the multiply to signed 32-bit, `| 0` wraps the adds.
export function hash3(ix: number, iy: number, iz: number, seed: number): number {
  let h = (Math.imul(ix, 374761393) + Math.imul(iy, 668265263)) | 0;
  h = (h + Math.imul(iz, 2147483647)) | 0;
  h = (h + Math.imul(seed, 144665)) | 0;
  h = Math.imul(h ^ (h >> 13), 1274126177);
  h = h ^ (h >> 16);
  return (h & 0xffffff) / 16777216.0;
}

function fade(t: number): number {
  return t * t * (3 - 2 * t);
}

export function valueNoise(x: number, y: number, z: number, seed: number): number {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  const fx = fade(x - ix), fy = fade(y - iy), fz = fade(z - iz);
  const c000 = hash3(ix, iy, iz, seed), c100 = hash3(ix + 1, iy, iz, seed);
  const c010 = hash3(ix, iy + 1, iz, seed), c110 = hash3(ix + 1, iy + 1, iz, seed);
  const c001 = hash3(ix, iy, iz + 1, seed), c101 = hash3(ix + 1, iy, iz + 1, seed);
  const c011 = hash3(ix, iy + 1, iz + 1, seed), c111 = hash3(ix + 1, iy + 1, iz + 1, seed);
  const x00 = c000 + (c100 - c000) * fx;
  const x10 = c010 + (c110 - c010) * fx;
  const x01 = c001 + (c101 - c001) * fx;
  const x11 = c011 + (c111 - c011) * fx;
  const y0 = x00 + (x10 - x00) * fy;
  const y1 = x01 + (x11 - x01) * fy;
  return 2 * (y0 + (y1 - y0) * fz) - 1;
}

export function fbm(x: number, y: number, z: number): number {
  return (valueNoise(x, y, z, 1) + 0.5 * valueNoise(2 * x, 2 * y, 2 * z, 2)) / 1.5;
}

export function density(x: number, y: number, z: number): number {
  return 50 - Math.sqrt(x * x + y * y + z * z) + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08);
}
