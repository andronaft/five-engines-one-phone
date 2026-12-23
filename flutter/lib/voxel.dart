// The voxel planet: density grid, digging and surface nets meshing.
// Pure Dart (no Flutter imports) so it runs in worker isolates and in plain `dart` tests.
import 'dart:math' as math;
import 'dart:typed_data';

import 'noise.dart';

const int kN = 128; // grid points per axis
const int kHalf = 64; // grid index i = coordinate i - 64
const int kChunk = 16; // points per chunk axis
const int kChunksPerAxis = kN ~/ kChunk; // 8
const int kChunkCount = kChunksPerAxis * kChunksPerAxis * kChunksPerAxis; // 512

int gridIndex(int x, int y, int z) => (z * kN + y) * kN + x;

/// Fills the 128^3 density grid (8 MB of float32).
Float32List buildDensityGrid() {
  final g = Float32List(kN * kN * kN);
  var i = 0;
  for (var z = 0; z < kN; z++) {
    for (var y = 0; y < kN; y++) {
      for (var x = 0; x < kN; x++) {
        g[i++] = density(
          (x - kHalf).toDouble(),
          (y - kHalf).toDouble(),
          (z - kHalf).toDouble(),
        );
      }
    }
  }
  return g;
}

/// Carves a sphere of radius 2 at c: density = min(density, |q-c| - 2) for points within 3 m.
/// Returns the chunk indices whose meshes the dig can change.
List<int> carve(Float32List g, double cx, double cy, double cz) {
  const r = 2.0, reach = 3.0;
  final x0 = math.max(0, (cx - reach + kHalf).floor());
  final x1 = math.min(kN - 1, (cx + reach + kHalf).ceil());
  final y0 = math.max(0, (cy - reach + kHalf).floor());
  final y1 = math.min(kN - 1, (cy + reach + kHalf).ceil());
  final z0 = math.max(0, (cz - reach + kHalf).floor());
  final z1 = math.min(kN - 1, (cz + reach + kHalf).ceil());
  for (var z = z0; z <= z1; z++) {
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final dx = x - kHalf - cx, dy = y - kHalf - cy, dz = z - kHalf - cz;
        final d = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (d > reach) continue;
        final i = gridIndex(x, y, z);
        final v = d - r;
        if (v < g[i]) g[i] = v;
      }
    }
  }
  // A changed point p affects cells p-1..p, and edges owned by chunks containing p-1..p.
  final out = <int>{};
  for (var cz2 = (z0 - 1).clamp(0, kN - 1) ~/ kChunk;
      cz2 <= z1 ~/ kChunk;
      cz2++) {
    for (var cy2 = (y0 - 1).clamp(0, kN - 1) ~/ kChunk;
        cy2 <= y1 ~/ kChunk;
        cy2++) {
      for (var cx2 = (x0 - 1).clamp(0, kN - 1) ~/ kChunk;
          cx2 <= x1 ~/ kChunk;
          cx2++) {
        out.add((cz2 * kChunksPerAxis + cy2) * kChunksPerAxis + cx2);
      }
    }
  }
  return out.toList();
}

/// Trilinear sample of the grid at a world position (outside the grid: empty).
double sampleGrid(Float32List g, double wx, double wy, double wz) {
  final x = wx + kHalf, y = wy + kHalf, z = wz + kHalf;
  if (x < 0 || y < 0 || z < 0 || x >= kN - 1 || y >= kN - 1 || z >= kN - 1) {
    return -1.0;
  }
  final ix = x.floor(), iy = y.floor(), iz = z.floor();
  final fx = x - ix, fy = y - iy, fz = z - iz;
  double v(int a, int b, int c) => g[gridIndex(ix + a, iy + b, iz + c)];
  final x00 = v(0, 0, 0) + (v(1, 0, 0) - v(0, 0, 0)) * fx;
  final x10 = v(0, 1, 0) + (v(1, 1, 0) - v(0, 1, 0)) * fx;
  final x01 = v(0, 0, 1) + (v(1, 0, 1) - v(0, 0, 1)) * fx;
  final x11 = v(0, 1, 1) + (v(1, 1, 1) - v(0, 1, 1)) * fx;
  final y0 = x00 + (x10 - x00) * fy;
  final y1 = x01 + (x11 - x01) * fy;
  return y0 + (y1 - y0) * fz;
}

/// Result of meshing one chunk: flat-shaded, non-indexed triangles.
class ChunkMesh {
  ChunkMesh(this.chunk, this.positions, this.normals, this.colors,
      this.vertexCount, this.bounds);
  final int chunk;
  final Float32List positions; // 3 per vertex
  final Float32List normals; // 3 per vertex
  final Float32List colors; // 4 per vertex, linear RGBA
  final int vertexCount;
  final Float32List bounds; // minX minY minZ maxX maxY maxZ
  int get triangleCount => vertexCount ~/ 3;
}

// sRGB -> linear for the three vertex colours.
double _lin(int c) {
  final s = c / 255.0;
  return s <= 0.04045 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

final List<double> _grass = [_lin(0x6F), _lin(0xAE), _lin(0x4E)];
final List<double> _soil = [_lin(0x8A), _lin(0x5A), _lin(0x3C)];
final List<double> _stone = [_lin(0x6E), _lin(0x76), _lin(0x84)];

/// Surface nets for one chunk. The chunk owns the grid edges whose lower point lies in it;
/// vertices of neighbouring cells are computed on the fly from the shared grid, so chunk
/// borders have no seams.
ChunkMesh meshChunk(Float32List g, int chunk) {
  final cx = chunk % kChunksPerAxis;
  final cy = (chunk ~/ kChunksPerAxis) % kChunksPerAxis;
  final cz = chunk ~/ (kChunksPerAxis * kChunksPerAxis);
  final ox = cx * kChunk, oy = cy * kChunk, oz = cz * kChunk;

  // Cell vertex cache for cells ox-1 .. ox+15 on each axis (17^3).
  const m = kChunk + 1;
  final cache = Float32List(m * m * m * 3);
  final state = Int8List(m * m * m); // 0 unknown, 1 has vertex, 2 none

  bool cellVertex(int x, int y, int z, Float32List out, int o) {
    // cell (x,y,z) spans points x..x+1
    final lx = x - ox + 1, ly = y - oy + 1, lz = z - oz + 1;
    final ci = (lz * m + ly) * m + lx;
    final s = state[ci];
    if (s == 1) {
      out[o] = cache[ci * 3];
      out[o + 1] = cache[ci * 3 + 1];
      out[o + 2] = cache[ci * 3 + 2];
      return true;
    }
    if (s == 2) return false;
    if (x < 0 || y < 0 || z < 0 || x >= kN - 1 || y >= kN - 1 || z >= kN - 1) {
      state[ci] = 2;
      return false;
    }
    final d = List<double>.filled(8, 0);
    for (var k = 0; k < 8; k++) {
      d[k] = g[gridIndex(x + (k & 1), y + ((k >> 1) & 1), z + ((k >> 2) & 1))];
    }
    var sx = 0.0, sy = 0.0, sz = 0.0;
    var n = 0;
    // 12 edges: pairs of corners differing in one bit.
    for (var a = 0; a < 8; a++) {
      for (var bit = 1; bit < 8; bit <<= 1) {
        if (a & bit != 0) continue;
        final b = a | bit;
        final da = d[a], db = d[b];
        if ((da > 0) == (db > 0)) continue;
        final t = da / (da - db);
        final ax = (a & 1).toDouble(), ay = ((a >> 1) & 1).toDouble(),
            az = ((a >> 2) & 1).toDouble();
        final bx = (b & 1).toDouble(), by = ((b >> 1) & 1).toDouble(),
            bz = ((b >> 2) & 1).toDouble();
        sx += ax + (bx - ax) * t;
        sy += ay + (by - ay) * t;
        sz += az + (bz - az) * t;
        n++;
      }
    }
    if (n == 0) {
      state[ci] = 2;
      return false;
    }
    final px = x - kHalf + sx / n, py = y - kHalf + sy / n, pz = z - kHalf + sz / n;
    cache[ci * 3] = px;
    cache[ci * 3 + 1] = py;
    cache[ci * 3 + 2] = pz;
    state[ci] = 1;
    out[o] = px;
    out[o + 1] = py;
    out[o + 2] = pz;
    return true;
  }

  final pos = <double>[];
  final quad = Float32List(12);

  void emitTri(int a, int b, int c) {
    final ax = quad[a * 3], ay = quad[a * 3 + 1], az = quad[a * 3 + 2];
    final bx = quad[b * 3], by = quad[b * 3 + 1], bz = quad[b * 3 + 2];
    final qx = quad[c * 3], qy = quad[c * 3 + 1], qz = quad[c * 3 + 2];
    pos
      ..add(ax)
      ..add(ay)
      ..add(az)
      ..add(bx)
      ..add(by)
      ..add(bz)
      ..add(qx)
      ..add(qy)
      ..add(qz);
  }

  // For each axis, the two other axes in the order whose cross product is +axis.
  const axisOther = [
    [1, 2], // x: y,z
    [2, 0], // y: z,x
    [0, 1], // z: x,y
  ];
  final xEnd = math.min(ox + kChunk, kN - 1);
  final yEnd = math.min(oy + kChunk, kN - 1);
  final zEnd = math.min(oz + kChunk, kN - 1);
  final p = [0, 0, 0];
  final cell = [0, 0, 0];
  for (var z = oz; z < oz + kChunk; z++) {
    for (var y = oy; y < oy + kChunk; y++) {
      for (var x = ox; x < ox + kChunk; x++) {
        final d0 = g[gridIndex(x, y, z)];
        final solid0 = d0 > 0;
        p[0] = x;
        p[1] = y;
        p[2] = z;
        for (var axis = 0; axis < 3; axis++) {
          // edge from p to p + e_axis
          final q0 = p[0] + (axis == 0 ? 1 : 0);
          final q1 = p[1] + (axis == 1 ? 1 : 0);
          final q2 = p[2] + (axis == 2 ? 1 : 0);
          if (q0 >= kN || q1 >= kN || q2 >= kN) continue;
          if (axis == 0 && x >= xEnd + 1) continue;
          if (axis == 1 && y >= yEnd + 1) continue;
          if (axis == 2 && z >= zEnd + 1) continue;
          final solid1 = g[gridIndex(q0, q1, q2)] > 0;
          if (solid0 == solid1) continue;
          final u = axisOther[axis][0], v = axisOther[axis][1];
          if (p[u] < 1 || p[v] < 1) continue;
          // four cells around the edge, CCW in (u,v): (-1,-1) (0,-1) (0,0) (-1,0)
          const du = [-1, 0, 0, -1];
          const dv = [-1, -1, 0, 0];
          var ok = true;
          for (var k = 0; k < 4 && ok; k++) {
            cell[0] = p[0];
            cell[1] = p[1];
            cell[2] = p[2];
            cell[u] += du[k];
            cell[v] += dv[k];
            ok = cellVertex(cell[0], cell[1], cell[2], quad, k * 3);
          }
          if (!ok) continue;
          if (solid0) {
            // solid at the lower end: the surface faces +axis
            emitTri(0, 1, 2);
            emitTri(0, 2, 3);
          } else {
            emitTri(0, 2, 1);
            emitTri(0, 3, 2);
          }
        }
      }
    }
  }

  final vc = pos.length ~/ 3;
  final positions = Float32List.fromList(pos);
  final normals = Float32List(vc * 3);
  final colors = Float32List(vc * 4);
  final bounds = Float32List.fromList([1e9, 1e9, 1e9, -1e9, -1e9, -1e9]);
  for (var t = 0; t < vc; t += 3) {
    final i = t * 3;
    final e1x = positions[i + 3] - positions[i],
        e1y = positions[i + 4] - positions[i + 1],
        e1z = positions[i + 5] - positions[i + 2];
    final e2x = positions[i + 6] - positions[i],
        e2y = positions[i + 7] - positions[i + 1],
        e2z = positions[i + 8] - positions[i + 2];
    var nx = e1y * e2z - e1z * e2y,
        ny = e1z * e2x - e1x * e2z,
        nz = e1x * e2y - e1y * e2x;
    final l = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (l > 0) {
      nx /= l;
      ny /= l;
      nz /= l;
    }
    for (var k = 0; k < 3; k++) {
      final vi = t + k;
      normals[vi * 3] = nx;
      normals[vi * 3 + 1] = ny;
      normals[vi * 3 + 2] = nz;
      final px = positions[vi * 3], py = positions[vi * 3 + 1], pz = positions[vi * 3 + 2];
      final r = math.sqrt(px * px + py * py + pz * pz);
      final c = r > 49 ? _grass : (r >= 45 ? _soil : _stone);
      colors[vi * 4] = c[0];
      colors[vi * 4 + 1] = c[1];
      colors[vi * 4 + 2] = c[2];
      colors[vi * 4 + 3] = 1.0;
      if (px < bounds[0]) bounds[0] = px;
      if (py < bounds[1]) bounds[1] = py;
      if (pz < bounds[2]) bounds[2] = pz;
      if (px > bounds[3]) bounds[3] = px;
      if (py > bounds[4]) bounds[4] = py;
      if (pz > bounds[5]) bounds[5] = pz;
    }
  }
  return ChunkMesh(chunk, positions, normals, colors, vc, bounds);
}
