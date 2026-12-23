// Port of common/noise.md (reference: common/noise_ref.py).
// Dart ints are 64-bit on native, so every multiply is followed by toSigned(32).
import 'dart:math' as math;

double hash3(int ix, int iy, int iz, int seed) {
  int h = ((ix * 374761393).toSigned(32) + (iy * 668265263).toSigned(32))
      .toSigned(32);
  h = (h + (iz * 2147483647).toSigned(32)).toSigned(32);
  h = (h + (seed * 144665).toSigned(32)).toSigned(32);
  h = ((h ^ (h >> 13)) * 1274126177).toSigned(32);
  h = h ^ (h >> 16);
  return (h & 0xFFFFFF) / 16777216.0;
}

double _fade(double t) => t * t * (3 - 2 * t);

double valueNoise(double x, double y, double z, int seed) {
  final ix = x.floor(), iy = y.floor(), iz = z.floor();
  final fx = _fade(x - ix), fy = _fade(y - iy), fz = _fade(z - iz);
  final c000 = hash3(ix, iy, iz, seed);
  final c100 = hash3(ix + 1, iy, iz, seed);
  final c010 = hash3(ix, iy + 1, iz, seed);
  final c110 = hash3(ix + 1, iy + 1, iz, seed);
  final c001 = hash3(ix, iy, iz + 1, seed);
  final c101 = hash3(ix + 1, iy, iz + 1, seed);
  final c011 = hash3(ix, iy + 1, iz + 1, seed);
  final c111 = hash3(ix + 1, iy + 1, iz + 1, seed);
  final x00 = c000 + (c100 - c000) * fx;
  final x10 = c010 + (c110 - c010) * fx;
  final x01 = c001 + (c101 - c001) * fx;
  final x11 = c011 + (c111 - c011) * fx;
  final y0 = x00 + (x10 - x00) * fy;
  final y1 = x01 + (x11 - x01) * fy;
  return 2 * (y0 + (y1 - y0) * fz) - 1;
}

double fbm(double x, double y, double z) =>
    (valueNoise(x, y, z, 1) + 0.5 * valueNoise(2 * x, 2 * y, 2 * z, 2)) / 1.5;

double density(double x, double y, double z) =>
    (50 - math.sqrt(x * x + y * y + z * z)) +
    2.5 * fbm(x * 0.08, y * 0.08, z * 0.08);

/// Seeded flower direction i (unit vector) and tint index, per common/noise.md.
({double x, double y, double z, int tint}) flowerDirection(int i) {
  final u = hash3(i, 0, 0, 7), v = hash3(i, 1, 0, 7);
  final z = 2 * u - 1, a = 2 * math.pi * v;
  final s = math.sqrt(math.max(0.0, 1 - z * z));
  return (
    x: s * math.cos(a),
    y: z,
    z: s * math.sin(a),
    tint: (hash3(i, 2, 0, 7) * 4).floor(),
  );
}
