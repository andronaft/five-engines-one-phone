# 2,000 flowers in one MultiMeshInstance3D: one shared mesh (stem, centre, 6 petals, 2 leaves),
# per-instance tint and sway phase in INSTANCE_CUSTOM, wind sway in the vertex shader.
class_name Flowers
extends MultiMeshInstance3D

const COUNT := 2000
const SEED := 7
const TINTS := [Color("#F2C14E"), Color("#E86A92"), Color("#9B7BE0"), Color("#F5F1E8")]
const STEM_H := 0.4
const YELLOW := Color("#F7D154")

# Colours are decoded in the shader from raw numbers, never from the vertex COLOR attribute: the Compatibility (OpenGL)
# renderer does not hand COLOR to a custom spatial shader the way the Mobile (Vulkan) one does (stems and centres came
# out black there), and the two renderers read vertex colours in different colour spaces. UV.x = 1 marks petals (per
# instance tint), UV.y = 1 marks the yellow centre, anything else is green. All hex colours are sRGB (as in SPEC).
const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

varying vec3 tint_lin;
const vec3 TINTS[4] = vec3[4](vec3(0.949020, 0.756863, 0.305882),  // #F2C14E
	vec3(0.909804, 0.415686, 0.572549),                              // #E86A92
	vec3(0.607843, 0.482353, 0.878431),                              // #9B7BE0
	vec3(0.960784, 0.945098, 0.909804));                             // #F5F1E8

vec3 srgb_to_lin(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	// offset = 0.05 * height * sin(time * 2 + instance phase)
	VERTEX.x += 0.05 * VERTEX.y * sin(TIME * 2.0 + INSTANCE_CUSTOM.a);
	tint_lin = srgb_to_lin(TINTS[int(INSTANCE_CUSTOM.r + 0.5)]);
}

void fragment() {
	vec3 green = srgb_to_lin(vec3(0.243137, 0.490196, 0.227451));  // #3E7D3A
	vec3 yellow = srgb_to_lin(vec3(0.968627, 0.819608, 0.329412)); // #F7D154
	ALBEDO = mix(mix(green, yellow, UV.y), tint_lin, UV.x);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
"""

var triangles := 0


# Round 3c, feature tag "culled": one MultiMesh per patch of ground instead of one for the planet. Godot skips a MultiMesh
# that is out of view, never a single instance of it.
func build(world: PlanetWorld, culled := false) -> void:
	var mesh := _make_mesh()
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	sm.shader = sh
	mesh.surface_set_material(0, sm)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = COUNT
	for i in COUNT:
		var u := PlanetNoise.hash3(i, 0, 0, SEED)
		var v := PlanetNoise.hash3(i, 1, 0, SEED)
		var z := 2.0 * u - 1.0
		var a := TAU * v
		var s := sqrt(1.0 - z * z)
		var dir := Vector3(s * cos(a), z, s * sin(a))
		var r := _surface_radius(world, dir)
		var up := dir
		var side := up.cross(Vector3(0, 0, 1) if absf(up.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		var fwd := side.cross(up)
		mm.set_instance_transform(i, Transform3D(Basis(side, up, fwd), dir * r))
		var k := int(floor(PlanetNoise.hash3(i, 2, 0, SEED) * 4.0))
		# custom data: r = tint index (the shader holds the four colours), a = sway phase
		mm.set_instance_custom_data(i, Color(float(k), 0.0, 0.0, PlanetNoise.hash3(i, 3, 0, SEED) * TAU))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if culled:
		_split(mm)
	else:
		multimesh = mm


# 96 patches: the six faces of a cube around the planet, 4 x 4 on each.
static func _patch(p: Vector3) -> int:
	var a := p.abs()
	var axis := 0 if a.x >= a.y and a.x >= a.z else (1 if a.y >= a.z else 2)
	var m := a[axis]
	var u := clampi(int((p[(axis + 1) % 3] / m + 1.0) * 2.0), 0, 3)
	var v := clampi(int((p[(axis + 2) % 3] / m + 1.0) * 2.0), 0, 3)
	return ((axis * 2 + (1 if p[axis] < 0.0 else 0)) * 4 + u) * 4 + v


func _split(mm: MultiMesh) -> void:
	var lists := {}
	for i in mm.instance_count:
		lists.get_or_add(_patch(mm.get_instance_transform(i).origin), []).append(i)
	for list: Array in lists.values():
		var part := MultiMesh.new()
		part.transform_format = MultiMesh.TRANSFORM_3D
		part.use_custom_data = true
		part.mesh = mm.mesh
		part.instance_count = list.size()
		for k in list.size():
			part.set_instance_transform(k, mm.get_instance_transform(list[k]))
			part.set_instance_custom_data(k, mm.get_instance_custom_data(list[k]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = part
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 0.1 # the sway moves the vertices in the shader
		add_child(node)


# A ray from the origin: march outward until the density turns to air, then interpolate.
static func _surface_radius(world: PlanetWorld, dir: Vector3) -> float:
	var r := 40.0
	var prev := world.sample(dir * r)
	while r < 60.0:
		var r2 := r + 0.1
		var d := world.sample(dir * r2)
		if d <= 0.0:
			return r + 0.1 * prev / (prev - d)
		prev = d
		r = r2
	return 50.0


func _make_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var green := Color("#3E7D3A")
	var yellow := YELLOW
	# Stem: 6 sides, 5 segments (60 triangles).
	var sides := 6
	var segs := 5
	var sr := 0.018
	for s in segs:
		var y0 := STEM_H * s / segs
		var y1 := STEM_H * (s + 1) / segs
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var p00 := Vector3(cos(a0) * sr, y0, sin(a0) * sr)
			var p01 := Vector3(cos(a1) * sr, y0, sin(a1) * sr)
			var p10 := Vector3(cos(a0) * sr, y1, sin(a0) * sr)
			var p11 := Vector3(cos(a1) * sr, y1, sin(a1) * sr)
			_tri(v, c, uv, p00, p10, p11, green, 0.0)
			_tri(v, c, uv, p00, p11, p01, green, 0.0)
	# Leaves: 2 leaves, 6 triangles each.
	for l in 2:
		var ang := PI * l + 0.6
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-dir.z, 0, dir.x)
		var base := Vector3(0, 0.12, 0)
		var pts := [base, base + dir * 0.05 + side * 0.025 + Vector3(0, 0.02, 0),
			base + dir * 0.1 + side * 0.03 + Vector3(0, 0.05, 0), base + dir * 0.16 + Vector3(0, 0.08, 0),
			base + dir * 0.1 - side * 0.03 + Vector3(0, 0.05, 0), base + dir * 0.05 - side * 0.025 + Vector3(0, 0.02, 0)]
		var mid := base + dir * 0.08 + Vector3(0, 0.04, 0)
		for k in 6:
			_tri(v, c, uv, mid, pts[k], pts[(k + 1) % 6], green, 0.0)
	# Centre: an 8-sided bicone (16 triangles).
	var top := Vector3(0, STEM_H + 0.03, 0)
	var bot := Vector3(0, STEM_H - 0.02, 0)
	for k in 8:
		var a0 := TAU * k / 8
		var a1 := TAU * (k + 1) / 8
		var p0 := Vector3(cos(a0) * 0.035, STEM_H + 0.005, sin(a0) * 0.035)
		var p1 := Vector3(cos(a1) * 0.035, STEM_H + 0.005, sin(a1) * 0.035)
		_tri(v, c, uv, top, p1, p0, yellow, 0.0)
		_tri(v, c, uv, bot, p0, p1, yellow, 0.0)
	# Petals: 6 petals, each a fan of 12 triangles, tinted per instance (UV.x = 1).
	for p in 6:
		var ang := TAU * p / 6
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-dir.z, 0, dir.x)
		var root := Vector3(0, STEM_H, 0) + dir * 0.02
		var rim := []
		for k in 13:
			var t := float(k) / 12.0 # half an ellipse from one side of the root, over the tip, to the other
			var along := 0.13 * sin(t * PI)
			rim.append(root + dir * along + side * (0.04 * cos(t * PI)) + Vector3(0, 0.3 * along, 0))
		for k in 12:
			_tri(v, c, uv, root, rim[k], rim[k + 1], Color.WHITE, 1.0)
	triangles = v.size() / 3
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, v.size(), 3):
		var fn := (v[t + 2] - v[t]).cross(v[t + 1] - v[t]).normalized()
		n[t] = fn; n[t + 1] = fn; n[t + 2] = fn
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _tri(v: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array,
		a: Vector3, b: Vector3, d: Vector3, col: Color, tint: float) -> void:
	v.append(a); v.append(b); v.append(d)
	for i in 3:
		c.append(col)
		uv.append(Vector2(tint, 1.0 if col == YELLOW else 0.0))
