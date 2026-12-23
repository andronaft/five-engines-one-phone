// Flower mesh and seeded placements.
// The mesh is a line-by-line port of `_make_mesh()` in ../godot/flowers.gd (stem, 2 leaves, centre bicone,
// 6 petals), at scale 1.0: exactly 160 triangles. Vertices are not shared; each triangle has its own
// normal, computed the way Godot does it: (v2 - v0) x (v1 - v0).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

import 'noise.dart';

const int kFlowers = 2000;
const int kFlowerTriangles = 160;

double _lin(int c) {
  final s = c / 255.0;
  return s <= 0.04045
      ? s / 12.92
      : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

List<double> _rgba(int rgb, double a) =>
    [_lin(rgb >> 16 & 255), _lin(rgb >> 8 & 255), _lin(rgb & 255), a];

/// Flat arrays for MeshGeometry.fromArrays. Vertex colour alpha 0.5 marks petals (they take the
/// instance tint in the shader, like UV.x = 1 in the Godot shader).
({Float32List positions, Float32List normals, Float32List colors, int triangles})
    buildFlowerArrays() {
  const stemH = 0.4;
  final pos = <double>[];
  final nrm = <double>[];
  final col = <double>[];
  final green = _rgba(0x3E7D3A, 1.0);
  final yellow = _rgba(0xF7D154, 1.0);
  final petal = [1.0, 1.0, 1.0, 0.5];

  void tri(vm.Vector3 a, vm.Vector3 b, vm.Vector3 d, List<double> c) {
    final fn = (d - a).cross(b - a)..normalize();
    for (final p in [a, b, d]) {
      pos.addAll([p.x, p.y, p.z]);
      nrm.addAll([fn.x, fn.y, fn.z]);
      col.addAll(c);
    }
  }

  vm.Vector3 v3(double x, double y, double z) => vm.Vector3(x, y, z);
  const tau = 2 * math.pi;

  // Stem: 6 sides, 5 segments (60 triangles).
  const sides = 6, segs = 5;
  const sr = 0.018;
  for (var s = 0; s < segs; s++) {
    final y0 = stemH * s / segs, y1 = stemH * (s + 1) / segs;
    for (var k = 0; k < sides; k++) {
      final a0 = tau * k / sides, a1 = tau * (k + 1) / sides;
      final p00 = v3(math.cos(a0) * sr, y0, math.sin(a0) * sr);
      final p01 = v3(math.cos(a1) * sr, y0, math.sin(a1) * sr);
      final p10 = v3(math.cos(a0) * sr, y1, math.sin(a0) * sr);
      final p11 = v3(math.cos(a1) * sr, y1, math.sin(a1) * sr);
      tri(p00, p10, p11, green);
      tri(p00, p11, p01, green);
    }
  }
  // Leaves: 2 leaves, 6 triangles each (12).
  for (var l = 0; l < 2; l++) {
    final ang = math.pi * l + 0.6;
    final dir = v3(math.cos(ang), 0, math.sin(ang));
    final side = v3(-dir.z, 0, dir.x);
    final base = v3(0, 0.12, 0);
    final pts = [
      base,
      base + dir * 0.05 + side * 0.025 + v3(0, 0.02, 0),
      base + dir * 0.1 + side * 0.03 + v3(0, 0.05, 0),
      base + dir * 0.16 + v3(0, 0.08, 0),
      base + dir * 0.1 - side * 0.03 + v3(0, 0.05, 0),
      base + dir * 0.05 - side * 0.025 + v3(0, 0.02, 0),
    ];
    final mid = base + dir * 0.08 + v3(0, 0.04, 0);
    for (var k = 0; k < 6; k++) {
      tri(mid, pts[k], pts[(k + 1) % 6], green);
    }
  }
  // Centre: an 8-sided bicone (16 triangles).
  final top = v3(0, stemH + 0.03, 0);
  final bot = v3(0, stemH - 0.02, 0);
  for (var k = 0; k < 8; k++) {
    final a0 = tau * k / 8, a1 = tau * (k + 1) / 8;
    final p0 = v3(math.cos(a0) * 0.035, stemH + 0.005, math.sin(a0) * 0.035);
    final p1 = v3(math.cos(a1) * 0.035, stemH + 0.005, math.sin(a1) * 0.035);
    tri(top, p1, p0, yellow);
    tri(bot, p0, p1, yellow);
  }
  // Petals: 6 petals, each a fan of 12 triangles (72), tinted per instance.
  for (var p = 0; p < 6; p++) {
    final ang = tau * p / 6;
    final dir = v3(math.cos(ang), 0, math.sin(ang));
    final side = v3(-dir.z, 0, dir.x);
    final root = v3(0, stemH, 0) + dir * 0.02;
    final rim = <vm.Vector3>[];
    for (var k = 0; k < 13; k++) {
      final t = k / 12.0;
      final along = 0.13 * math.sin(t * math.pi);
      rim.add(root +
          dir * along +
          side * (0.04 * math.cos(t * math.pi)) +
          v3(0, 0.3 * along, 0));
    }
    for (var k = 0; k < 12; k++) {
      tri(root, rim[k], rim[k + 1], petal);
    }
  }
  return (
    positions: Float32List.fromList(pos),
    normals: Float32List.fromList(nrm),
    colors: Float32List.fromList(col),
    triangles: pos.length ~/ 9,
  );
}

/// Per flower: position (3), unit up (3), tint index, phase. Found by marching the analytic
/// density from the origin along the seeded direction (0.1 m steps, then bisection).
Float32List placeFlowers() {
  final out = Float32List(kFlowers * 8);
  for (var i = 0; i < kFlowers; i++) {
    final d = flowerDirection(i);
    var r = 0.0;
    while (density(d.x * r, d.y * r, d.z * r) > 0 && r < 70) {
      r += 0.1;
    }
    var lo = r - 0.1, hi = r;
    for (var k = 0; k < 12; k++) {
      final m = (lo + hi) / 2;
      if (density(d.x * m, d.y * m, d.z * m) > 0) {
        lo = m;
      } else {
        hi = m;
      }
    }
    final rr = lo; // on the surface, as in the Godot port
    out.setAll(i * 8, [
      d.x * rr, d.y * rr, d.z * rr, d.x, d.y, d.z, d.tint.toDouble(),
      hash3(i, 3, 0, 7) * 2 * math.pi, // wind phase
    ]);
  }
  return out;
}
