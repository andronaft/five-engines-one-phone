# The shared noise (so every engine builds the same planet)

```
hash(ix, iy, iz, seed) -> float in [0, 1):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 144665) wrapped to signed 32-bit
    h = (h ^ (h >> 13)) * 1274126177, wrapped to signed 32-bit
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF) / 16777216.0
```
`>>` is an arithmetic shift of the signed 32-bit value. Wrap after every multiply.

value_noise(x, y, z, seed):
- trilinear interpolation of hash() at the 8 integer corners around (x, y, z), with the smoothstep fade
  f = t * t * (3 - 2t);
- the result is mapped to -1..1 (2 * v - 1).

fbm(p) = value_noise(p, seed 1) + 0.5 * value_noise(2p, seed 2), divided by 1.5.

Flower directions:
- use `hash(i, 0, 0, 7)` and `hash(i, 1, 0, 7)` as u and v for flower i;
- z = 2u - 1, a = 2πv, direction = (sqrt(1 - z²) cos a, z, sqrt(1 - z²) sin a);
- tint index = floor(hash(i, 2, 0, 7) * 4).

Test vectors (check your port): hash(0,0,0,1), hash(1,2,3,1) and fbm((10.5, 20.25, -3.75)).
Reference values: `common/vectors.txt`, made by `common/noise_ref.py` (Python, the definition). Every port must match them to 1e-6.
