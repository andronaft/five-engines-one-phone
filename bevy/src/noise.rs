//! Port of common/noise.md (the definition is common/noise_ref.py).

/// hash(ix, iy, iz, seed) -> [0, 1). All arithmetic wraps to signed 32-bit; `>>` is arithmetic.
pub fn hash3(ix: i32, iy: i32, iz: i32, seed: i32) -> f64 {
    let mut h = ix
        .wrapping_mul(374761393)
        .wrapping_add(iy.wrapping_mul(668265263))
        .wrapping_add(iz.wrapping_mul(2147483647))
        .wrapping_add(seed.wrapping_mul(144665));
    h = (h ^ (h >> 13)).wrapping_mul(1274126177);
    h ^= h >> 16;
    (h & 0xFFFFFF) as f64 / 16777216.0
}

#[inline]
fn fade(t: f64) -> f64 {
    t * t * (3.0 - 2.0 * t)
}

pub fn value_noise(x: f64, y: f64, z: f64, seed: i32) -> f64 {
    let (fx0, fy0, fz0) = (x.floor(), y.floor(), z.floor());
    let (ix, iy, iz) = (fx0 as i32, fy0 as i32, fz0 as i32);
    let (fx, fy, fz) = (fade(x - fx0), fade(y - fy0), fade(z - fz0));
    let c = |a: i32, b: i32, d: i32| hash3(ix + a, iy + b, iz + d, seed);
    let x00 = c(0, 0, 0) + (c(1, 0, 0) - c(0, 0, 0)) * fx;
    let x10 = c(0, 1, 0) + (c(1, 1, 0) - c(0, 1, 0)) * fx;
    let x01 = c(0, 0, 1) + (c(1, 0, 1) - c(0, 0, 1)) * fx;
    let x11 = c(0, 1, 1) + (c(1, 1, 1) - c(0, 1, 1)) * fx;
    let y0 = x00 + (x10 - x00) * fy;
    let y1 = x01 + (x11 - x01) * fy;
    2.0 * (y0 + (y1 - y0) * fz) - 1.0
}

pub fn fbm(x: f64, y: f64, z: f64) -> f64 {
    (value_noise(x, y, z, 1) + 0.5 * value_noise(2.0 * x, 2.0 * y, 2.0 * z, 2)) / 1.5
}

pub fn density(x: f64, y: f64, z: f64) -> f64 {
    (50.0 - (x * x + y * y + z * z).sqrt()) + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08)
}

/// The values of common/vectors.txt, printed by `lantern_bevy --noise-check`.
pub fn vectors_text() -> String {
    format!(
        "hash(0,0,0,1) = {:.9}\nhash(1,2,3,1) = {:.9}\nhash(-5,7,-11,7) = {:.9}\nfbm(10.5,20.25,-3.75) = {:.9}\ndensity(0,50,0) = {:.9}\ndensity(12,-30,25) = {:.9}\n",
        hash3(0, 0, 0, 1),
        hash3(1, 2, 3, 1),
        hash3(-5, 7, -11, 7),
        fbm(10.5, 20.25, -3.75),
        density(0.0, 50.0, 0.0),
        density(12.0, -30.0, 25.0)
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_common_vectors() {
        let expected = [
            hash3(0, 0, 0, 1) - 0.694157004,
            hash3(1, 2, 3, 1) - 0.543899357,
            hash3(-5, 7, -11, 7) - 0.110685527,
            fbm(10.5, 20.25, -3.75) - -0.176155150,
            density(0.0, 50.0, 0.0) - 1.932211717,
            density(12.0, -30.0, 25.0) - 8.849573033,
        ];
        for (i, d) in expected.iter().enumerate() {
            assert!(d.abs() < 1e-6, "vector {i} off by {d}");
        }
        // Byte-for-byte against the file in the repo.
        let file = include_str!("../../common/vectors.txt");
        assert_eq!(vectors_text().trim(), file.trim());
    }
}
