// Background meshing: N long-lived worker isolates, each holding its own copy of the density grid.
// Dart isolates share no memory, so a dig is broadcast to every worker (it is cheap: a centre point)
// and mesh requests carry only a chunk index. Mesh results come back as TransferableTypedData
// (zero-copy hand-off of the Float32Lists).
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'voxel.dart';

/// Builds the grid in a one-shot isolate and moves it to the caller without a copy.
Future<Float32List> buildGridInBackground() async {
  final t = await Isolate.run(
      () => TransferableTypedData.fromList([buildDensityGrid()]));
  return t.materialize().asFloat32List();
}

class MesherPool {
  MesherPool._(this._ports);

  final List<SendPort> _ports;
  final _pending = <int, Completer<ChunkMesh>>{};
  // ignore: unused_field
  late final ReceivePort _replies; // keeps the reply port alive
  var _nextId = 0;
  var _rr = 0;

  int get workers => _ports.length;

  static Future<MesherPool> start(Float32List grid, int workers) async {
    final replies = ReceivePort();
    final hello = <SendPort>[];
    final helloDone = Completer<void>();
    late MesherPool pool;
    replies.listen((msg) {
      if (msg is SendPort) {
        hello.add(msg);
        if (hello.length == workers) helloDone.complete();
        return;
      }
      final m = msg as List;
      final id = m[0] as int;
      final c = pool._pending.remove(id)!;
      final vc = m[2] as int;
      c.complete(ChunkMesh(
        m[1] as int,
        (m[3] as TransferableTypedData).materialize().asFloat32List(),
        (m[4] as TransferableTypedData).materialize().asFloat32List(),
        (m[5] as TransferableTypedData).materialize().asFloat32List(),
        vc,
        m[6] as Float32List,
      ));
    });
    for (var i = 0; i < workers; i++) {
      await Isolate.spawn(_workerMain, [
        replies.sendPort,
        TransferableTypedData.fromList([grid]), // one copy of the 8 MB grid per worker
      ], debugName: 'mesher-$i');
    }
    await helloDone.future;
    pool = MesherPool._(List.of(hello));
    pool._replies = replies;
    return pool;
  }

  Future<ChunkMesh> mesh(int chunk) {
    final id = _nextId++;
    final c = Completer<ChunkMesh>();
    _pending[id] = c;
    _ports[_rr++ % _ports.length].send([0, id, chunk]);
    return c.future;
  }

  /// Broadcast a dig to every worker. Messages to one port arrive in order, so a mesh
  /// request sent after this always sees the carved grid.
  void dig(double x, double y, double z) {
    for (final p in _ports) {
      p.send([1, x, y, z]);
    }
  }
}

void _workerMain(List args) {
  final reply = args[0] as SendPort;
  final grid = (args[1] as TransferableTypedData).materialize().asFloat32List();
  final inbox = ReceivePort();
  reply.send(inbox.sendPort);
  inbox.listen((msg) {
    final m = msg as List;
    if (m[0] == 1) {
      carve(grid, m[1] as double, m[2] as double, m[3] as double);
      return;
    }
    final id = m[1] as int, chunk = m[2] as int;
    final r = meshChunk(grid, chunk);
    reply.send([
      id,
      chunk,
      r.vertexCount,
      TransferableTypedData.fromList([r.positions]),
      TransferableTypedData.fromList([r.normals]),
      TransferableTypedData.fromList([r.colors]),
      r.bounds,
    ]);
  });
}
