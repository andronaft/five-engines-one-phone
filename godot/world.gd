# The voxel planet: a 128^3 density grid, 512 chunks of 16^3 points, surface nets meshing on the
# WorkerThreadPool, and digging. Results come back to the main thread through a mutex-guarded queue.
class_name PlanetWorld
extends Node3D

const N := 128
const HALF := 64
const CS := 16
const CN := 8 # chunks per axis
const PAD := CS + 2 # 18 points per axis in a chunk's local block (one before, one after)
const CELLS := CS + 1 # 17 cells per axis whose vertex a chunk may need
const AIR := -10.0

const GRASS := Color("#6FAE4E")
const SOIL := Color("#8A5A3C")
const STONE := Color("#6E7684")

var density := PackedFloat32Array()
var material: Material
var instances: Array[MeshInstance3D] = []
var chunk_tris := PackedInt32Array()
var chunk_gen := PackedInt32Array() # newest generation requested per chunk
var applied_gen := PackedInt32Array() # generation now on screen per chunk

var _mutex := Mutex.new()
var _results: Array = [] # [chunk, gen, verts, normals, colors]
var _slices: Array = []

# Initial meshing bookkeeping.
var init_pending := 0
var init_start_us := 0
var world_mesh_ms := -1.0
var chunks_meshed := 0
var density_ms := 0.0

signal chunk_applied(chunk: int, gen: int)


func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true # the hex colours of SPEC are sRGB; without this they are read as linear
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT # matte diffuse only (SPEC_V2 rule 3)
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.metallic = 0.0
	material = m
	instances.resize(CN * CN * CN)
	chunk_tris.resize(CN * CN * CN)
	chunk_gen.resize(CN * CN * CN)
	applied_gen.resize(CN * CN * CN)


# ---------------------------------------------------------------- density grid

func build_density() -> void:
	var t0 := Time.get_ticks_usec()
	_prepare_lattice()
	_slices.resize(N)
	var task := WorkerThreadPool.add_group_task(_density_slice, N, -1, true, "density")
	WorkerThreadPool.wait_for_group_task_completion(task)
	density = PackedFloat32Array()
	for z in N:
		density.append_array(_slices[z])
	_slices.clear()
	density_ms = (Time.get_ticks_usec() - t0) / 1000.0
	# Spot check against the direct port of noise_ref.py.
	var worst := 0.0
	for k in 2000:
		var gi := (k * 7919) % (N * N * N)
		var x := gi % N - HALF; var y := (gi / N) % N - HALF; var z := gi / (N * N) - HALF
		worst = maxf(worst, absf(density[gi] - PlanetNoise.density(x, y, z)))
	print("DENSITY_CHECK max |grid - reference| over 2000 points = %.9f (float32 storage)" % worst)


# The noise lattice is tiny (octave 1 spans cells -6..6, octave 2 spans -11..11), so the hashes of its
# corners are computed once; each grid point then only interpolates. Same doubles as noise_ref.py:
# s1 = c * 0.08, s2 = 2 * (c * 0.08).
const LAT := 26 # lattice coordinates -13..12
const LOFF := 13
var _lat1 := PackedFloat64Array()
var _lat2 := PackedFloat64Array()
var _ax := [] # per axis coordinate: [i1, f1, i2, f2]


func _prepare_lattice() -> void:
	_lat1.resize(LAT * LAT * LAT)
	_lat2.resize(LAT * LAT * LAT)
	for z in LAT:
		for y in LAT:
			for x in LAT:
				var i := x + y * LAT + z * LAT * LAT
				_lat1[i] = PlanetNoise.hash3(x - LOFF, y - LOFF, z - LOFF, 1)
				_lat2[i] = PlanetNoise.hash3(x - LOFF, y - LOFF, z - LOFF, 2)
	_ax.clear()
	for i in N:
		var s1 := (i - HALF) * 0.08
		var s2 := 2.0 * s1
		_ax.append([floori(s1) + LOFF, PlanetNoise.fade(s1 - floori(s1)), floori(s2) + LOFF, PlanetNoise.fade(s2 - floori(s2))])


func _density_slice(z: int) -> void:
	var out := PackedFloat32Array()
	out.resize(N * N)
	var az: Array = _ax[z]
	var cz := z - HALF
	var l1 := _lat1
	var l2 := _lat2
	const SY := LAT
	const SZ := LAT * LAT
	for y in N:
		var ay: Array = _ax[y]
		var cy := y - HALF
		var b1: int = ay[0] * SY + az[0] * SZ
		var b2: int = ay[2] * SY + az[2] * SZ
		var fy1: float = ay[1]; var fz1: float = az[1]
		var fy2: float = ay[3]; var fz2: float = az[3]
		for x in N:
			var ax: Array = _ax[x]
			var i: int = b1 + ax[0]
			var fx: float = ax[1]
			var x00 := l1[i] + (l1[i + 1] - l1[i]) * fx
			var x10 := l1[i + SY] + (l1[i + SY + 1] - l1[i + SY]) * fx
			var x01 := l1[i + SZ] + (l1[i + SZ + 1] - l1[i + SZ]) * fx
			var x11 := l1[i + SY + SZ] + (l1[i + SY + SZ + 1] - l1[i + SY + SZ]) * fx
			var y0 := x00 + (x10 - x00) * fy1
			var y1 := x01 + (x11 - x01) * fy1
			var v1 := 2.0 * (y0 + (y1 - y0) * fz1) - 1.0
			i = b2 + ax[2]
			fx = ax[3]
			x00 = l2[i] + (l2[i + 1] - l2[i]) * fx
			x10 = l2[i + SY] + (l2[i + SY + 1] - l2[i + SY]) * fx
			x01 = l2[i + SZ] + (l2[i + SZ + 1] - l2[i + SZ]) * fx
			x11 = l2[i + SY + SZ] + (l2[i + SY + SZ + 1] - l2[i + SY + SZ]) * fx
			y0 = x00 + (x10 - x00) * fy2
			y1 = x01 + (x11 - x01) * fy2
			var v2 := 2.0 * (y0 + (y1 - y0) * fz2) - 1.0
			var cx := x - HALF
			out[x + y * N] = (50.0 - sqrt(float(cx * cx + cy * cy + cz * cz))) + 2.5 * ((v1 + 0.5 * v2) / 1.5)
	_slices[z] = out


# Trilinear density at any world point (air outside the grid).
func sample(p: Vector3) -> float:
	var gx := p.x + HALF
	var gy := p.y + HALF
	var gz := p.z + HALF
	if gx < 0.0 or gy < 0.0 or gz < 0.0 or gx >= N - 1 or gy >= N - 1 or gz >= N - 1:
		return AIR
	var ix := int(gx); var iy := int(gy); var iz := int(gz)
	var fx := gx - ix; var fy := gy - iy; var fz := gz - iz
	var i := ix + iy * N + iz * N * N
	var d := density
	var x00 := lerpf(d[i], d[i + 1], fx)
	var x10 := lerpf(d[i + N], d[i + N + 1], fx)
	var x01 := lerpf(d[i + N * N], d[i + N * N + 1], fx)
	var x11 := lerpf(d[i + N * N + N], d[i + N * N + N + 1], fx)
	return lerpf(lerpf(x00, x10, fy), lerpf(x01, x11, fy), fz)


# ---------------------------------------------------------------- meshing

func mesh_all() -> void:
	init_start_us = Time.get_ticks_usec()
	init_pending = CN * CN * CN
	for c in CN * CN * CN:
		request_chunk(c)


func request_chunk(c: int) -> int:
	chunk_gen[c] += 1
	var gen := chunk_gen[c]
	WorkerThreadPool.add_task(_mesh_job.bind(c, gen), true, "mesh")
	return gen


func _mesh_job(c: int, gen: int) -> void:
	var r := mesh_chunk(c)
	_mutex.lock()
	_results.append([c, gen, r[0], r[1], r[2]])
	_mutex.unlock()


# Surface nets for one chunk. Returns [verts, normals, colors], flat shaded (no shared vertices).
func mesh_chunk(c: int) -> Array:
	var bx := (c % CN) * CS
	var by := ((c / CN) % CN) * CS
	var bz := (c / (CN * CN)) * CS
	var d := density
	# Local block of points b-1 .. b+16 (18 per axis).
	var blk := PackedFloat32Array()
	blk.resize(PAD * PAD * PAD)
	var pos_n := 0
	var neg_n := 0
	for k in PAD:
		var gz := bz - 1 + k
		for j in PAD:
			var gy := by - 1 + j
			var row := (j + k * PAD) * PAD
			for i in PAD:
				var gx := bx - 1 + i
				var v := AIR
				if gx >= 0 and gy >= 0 and gz >= 0 and gx < N and gy < N and gz < N:
					v = d[gx + gy * N + gz * N * N]
				blk[row + i] = v
				if v > 0.0: pos_n += 1
				else: neg_n += 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	if pos_n == 0 or neg_n == 0:
		return [verts, normals, colors]

	# One vertex per crossed cell; cell (i,j,k) has its min corner at local point (i,j,k), i in 0..16.
	var cell_v := PackedVector3Array()
	cell_v.resize(CELLS * CELLS * CELLS)
	var has_v := PackedByteArray()
	has_v.resize(CELLS * CELLS * CELLS)
	var ox := float(bx - 1 - HALF)
	var oy := float(by - 1 - HALF)
	var oz := float(bz - 1 - HALF)
	const S1 := 1
	const S2 := PAD
	const S3 := PAD * PAD
	for k in CELLS:
		for j in CELLS:
			for i in CELLS:
				var p := i + j * S2 + k * S3
				var v0 := blk[p]; var v1 := blk[p + S1]; var v2 := blk[p + S2]; var v3 := blk[p + S1 + S2]
				var v4 := blk[p + S3]; var v5 := blk[p + S1 + S3]; var v6 := blk[p + S2 + S3]; var v7 := blk[p + S1 + S2 + S3]
				var m := 0
				if v0 > 0.0: m |= 1
				if v1 > 0.0: m |= 2
				if v2 > 0.0: m |= 4
				if v3 > 0.0: m |= 8
				if v4 > 0.0: m |= 16
				if v5 > 0.0: m |= 32
				if v6 > 0.0: m |= 64
				if v7 > 0.0: m |= 128
				if m == 0 or m == 255:
					continue
				var sx := 0.0; var sy := 0.0; var sz := 0.0; var n := 0
				# 12 edges: x-edges (0-1, 2-3, 4-5, 6-7), y-edges (0-2, 1-3, 4-6, 5-7), z-edges (0-4, 1-5, 2-6, 3-7)
				if (v0 > 0.0) != (v1 > 0.0):
					sx += v0 / (v0 - v1); n += 1
				if (v2 > 0.0) != (v3 > 0.0):
					sx += v2 / (v2 - v3); sy += 1.0; n += 1
				if (v4 > 0.0) != (v5 > 0.0):
					sx += v4 / (v4 - v5); sz += 1.0; n += 1
				if (v6 > 0.0) != (v7 > 0.0):
					sx += v6 / (v6 - v7); sy += 1.0; sz += 1.0; n += 1
				if (v0 > 0.0) != (v2 > 0.0):
					sy += v0 / (v0 - v2); n += 1
				if (v1 > 0.0) != (v3 > 0.0):
					sy += v1 / (v1 - v3); sx += 1.0; n += 1
				if (v4 > 0.0) != (v6 > 0.0):
					sy += v4 / (v4 - v6); sz += 1.0; n += 1
				if (v5 > 0.0) != (v7 > 0.0):
					sy += v5 / (v5 - v7); sx += 1.0; sz += 1.0; n += 1
				if (v0 > 0.0) != (v4 > 0.0):
					sz += v0 / (v0 - v4); n += 1
				if (v1 > 0.0) != (v5 > 0.0):
					sz += v1 / (v1 - v5); sx += 1.0; n += 1
				if (v2 > 0.0) != (v6 > 0.0):
					sz += v2 / (v2 - v6); sy += 1.0; n += 1
				if (v3 > 0.0) != (v7 > 0.0):
					sz += v3 / (v3 - v7); sx += 1.0; sy += 1.0; n += 1
				var ci := i + j * CELLS + k * CELLS * CELLS
				cell_v[ci] = Vector3(ox + i + sx / n, oy + j + sy / n, oz + k + sz / n)
				has_v[ci] = 1

	# Quads across crossed edges owned by this chunk: points at local 1..16, edge to the next point.
	const C2 := CELLS
	const C3 := CELLS * CELLS
	for k in range(1, CS + 1):
		for j in range(1, CS + 1):
			for i in range(1, CS + 1):
				var p := i + j * S2 + k * S3
				var a := blk[p]
				var sa := a > 0.0
				var ci := i + j * C2 + k * C3
				# x edge: cells (i, j-1..j, k-1..k)
				if sa != (blk[p + S1] > 0.0):
					_quad(verts, normals, colors, cell_v, has_v, ci - C2 - C3, ci - C3, ci, ci - C2, Vector3(1, 0, 0) if sa else Vector3(-1, 0, 0))
				# y edge: cells (i-1..i, j, k-1..k)
				if sa != (blk[p + S2] > 0.0):
					_quad(verts, normals, colors, cell_v, has_v, ci - 1 - C3, ci - 1, ci, ci - C3, Vector3(0, 1, 0) if sa else Vector3(0, -1, 0))
				# z edge: cells (i-1..i, j-1..j, k)
				if sa != (blk[p + S3] > 0.0):
					_quad(verts, normals, colors, cell_v, has_v, ci - 1 - C2, ci - C2, ci, ci - 1, Vector3(0, 0, 1) if sa else Vector3(0, 0, -1))
	return [verts, normals, colors]


static func _color_at(p: Vector3) -> Color:
	var r := p.length()
	if r > 49.0: return GRASS
	if r >= 45.0: return SOIL
	return STONE


# Two flat triangles. `out` is the direction from solid to air; Godot treats clockwise as front.
static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		cell_v: PackedVector3Array, has_v: PackedByteArray, a: int, b: int, c: int, d: int, out: Vector3) -> void:
	if has_v[a] == 0 or has_v[b] == 0 or has_v[c] == 0 or has_v[d] == 0:
		return
	var p0 := cell_v[a]; var p1 := cell_v[b]; var p2 := cell_v[c]; var p3 := cell_v[d]
	_tri(verts, normals, colors, p0, p1, p2, out)
	_tri(verts, normals, colors, p0, p2, p3, out)


static func _tri(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		p0: Vector3, p1: Vector3, p2: Vector3, out: Vector3) -> void:
	var n := (p1 - p0).cross(p2 - p0)
	if n.dot(out) < 0.0:
		n = -n
		var t := p1; p1 = p2; p2 = t
	# Now p0,p1,p2 is counter-clockwise seen from outside; emit p0,p2,p1 (clockwise = front in Godot).
	n = n.normalized()
	verts.append(p0); verts.append(p2); verts.append(p1)
	normals.append(n); normals.append(n); normals.append(n)
	colors.append(_color_at(p0)); colors.append(_color_at(p2)); colors.append(_color_at(p1))


# Called by main every frame: applies finished meshes on the main thread.
func apply_results() -> void:
	_mutex.lock()
	var batch := _results
	_results = []
	_mutex.unlock()
	for r in batch:
		var c: int = r[0]
		var gen: int = r[1]
		if gen < applied_gen[c]:
			continue
		applied_gen[c] = gen
		var verts: PackedVector3Array = r[2]
		var mi := instances[c]
		if verts.is_empty():
			if mi:
				mi.mesh = null
			chunk_tris[c] = 0
		else:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = r[3]
			arrays[Mesh.ARRAY_COLOR] = r[4]
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, material)
			if mi == null:
				mi = MeshInstance3D.new()
				add_child(mi)
				instances[c] = mi
			mi.mesh = mesh
			chunk_tris[c] = verts.size() / 3
		if init_pending > 0 and gen == 1:
			init_pending -= 1
			if not verts.is_empty():
				chunks_meshed += 1
			if init_pending == 0:
				world_mesh_ms = (Time.get_ticks_usec() - init_start_us) / 1000.0
				print("WORLD_MESHED %.0f ms" % world_mesh_ms)
		chunk_applied.emit(c, gen)


func triangles_total() -> int:
	var t := 0
	for v in chunk_tris:
		t += v
	return t


# Carve a sphere and re-mesh every chunk whose mesh can change. Returns {chunk: gen}.
func dig(center: Vector3, radius: float) -> Dictionary:
	var reach := radius + 1.0 # points within 3 m
	var lo := Vector3i((center - Vector3.ONE * reach).floor()) + Vector3i(HALF, HALF, HALF)
	var hi := Vector3i((center + Vector3.ONE * reach).ceil()) + Vector3i(HALF, HALF, HALF)
	lo = lo.clamp(Vector3i.ZERO, Vector3i(N - 1, N - 1, N - 1))
	hi = hi.clamp(Vector3i.ZERO, Vector3i(N - 1, N - 1, N - 1))
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var q := Vector3(x - HALF, y - HALF, z - HALF)
				var dist := q.distance_to(center)
				if dist > reach:
					continue
				var i := x + y * N + z * N * N
				density[i] = minf(density[i], dist - radius)
	# Cells and owned edges that read these points live in chunks covering points lo-1 .. hi+1.
	var c_lo := (lo - Vector3i.ONE).clamp(Vector3i.ZERO, Vector3i(N - 1, N - 1, N - 1)) / CS
	var c_hi := (hi + Vector3i.ONE).clamp(Vector3i.ZERO, Vector3i(N - 1, N - 1, N - 1)) / CS
	var jobs := {}
	for cz in range(c_lo.z, c_hi.z + 1):
		for cy in range(c_lo.y, c_hi.y + 1):
			for cx in range(c_lo.x, c_hi.x + 1):
				var c := cx + cy * CN + cz * CN * CN
				jobs[c] = request_chunk(c)
	return jobs
