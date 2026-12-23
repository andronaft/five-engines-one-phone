// dart run tool/mesh_stats.dart: builds the planet on the CPU only and prints chunk/triangle counts and timings.
import '../lib/voxel.dart';

void main() {
  var sw = Stopwatch()..start();
  final g = buildDensityGrid();
  print('grid_ms ${sw.elapsedMilliseconds}');
  sw = Stopwatch()..start();
  var chunks = 0, tris = 0;
  for (var c = 0; c < kChunkCount; c++) {
    final m = meshChunk(g, c);
    if (m.vertexCount > 0) {
      chunks++;
      tris += m.triangleCount;
    }
  }
  print('mesh_ms ${sw.elapsedMilliseconds} chunks $chunks triangles $tris');
  // outward check: average dot(normal, position) of the top chunk triangles should be > 0
  var out = 0, inw = 0;
  for (var c = 0; c < kChunkCount; c++) {
    final m = meshChunk(g, c);
    for (var v = 0; v < m.vertexCount; v += 3) {
      final d = m.normals[v * 3] * m.positions[v * 3] +
          m.normals[v * 3 + 1] * m.positions[v * 3 + 1] +
          m.normals[v * 3 + 2] * m.positions[v * 3 + 2];
      if (d > 0) { out++; } else { inw++; }
    }
  }
  print('triangles facing outward $out, inward $inw');
  print('dig chunks ${carve(g, 0, 50, 0)}');
}
