# Lantern Planet mini: scene setup, keeper, camera, sun and sky, HUD and the 60 s bench (SPEC.md).
extends Node3D

const DIG_START := 20.0
const DIG_END := 35.0
const DIG_COUNT := 60
const DIG_A := Vector3(0, 50, 0)
const DIG_B := Vector3(0, 20, 12)
const WALK_SPEED := 3.0
const PLANET_R := 50.0

# The gradient is mixed in sRGB (as a CSS gradient would be) from raw colour numbers and converted to linear by hand:
# the Mobile and the Compatibility renderers do not agree on how they treat a sky shader's colours (see NOTES.md).
const SKY_SHADER := """
shader_type sky;
uniform vec3 horizon;
uniform vec3 zenith;
uniform bool to_linear; // true where the sky pass wants linear colour (Vulkan Mobile), false where it takes display values (OpenGL)
vec3 srgb_to_lin(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}
void sky() {
	vec3 c = mix(horizon, zenith, clamp(EYEDIR.y, 0.0, 1.0));
	COLOR = to_linear ? srgb_to_lin(c) : c;
}
"""
const DAY_H := Color("#BFE3EE")
const DAY_Z := Color("#4A9BE0")
const NIGHT_H := Color("#232F63")
const NIGHT_Z := Color("#0A0F2E")

var world: PlanetWorld
var flowers: Flowers
var keeper: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var hud: Label

var keeper_pos := Vector3(0, 50, 0)
var keeper_fwd := Vector3(1, 0, 0)

# Bench state (SPEC_V2).
const MINUTE_S := 60.0
const WARMUP_S := 2.0
const DIG_WIN_END := 36.0 # digging window for the percentiles: scene seconds 20..36
const PART_CHARS := 600 # STUDY_RESULT parts stay far below 900 characters per logcat line
var out_path := ""
var sun_fixed := Vector3.ZERO
var shots: Array = [] # [seconds, path] pairs from --shot=<s>:<path>, for checking the picture (desktop only)
var max_minutes := 0 # --minutes=N quits after N minutes (desktop checks); 0 = never quits
var shadows := true
var own_light := false # control variant, see own_light.gd
var lantern: MeshInstance3D
var started := false # true once STUDY_WORLD_READY has been printed
var minute := 1
var minute_start_us := 0
var last_us := 0
var frame_idx := 0
var all_ms := PackedFloat64Array()
var day_ms := PackedFloat64Array()
var night_ms := PackedFloat64Array()
var dig_win_ms := PackedFloat64Array()
var is_day := true
var mem_peak := 0.0
var mem_source := ""
var digs_done := 0
var t_marks := [6.0, 28.0, 50.0]
var dig_pending := {} # dig index -> {chunks: {c: gen}, t_us, frame}
var dig_ms := PackedFloat64Array()
var dig_frames := PackedInt32Array()
var applied_this_frame: Array = []
var hud_timer := 0.0
var hud_frames := 0
var hud_time := 0.0
var light_energy := 0.8
# Compatibility (OpenGL) draws a shadow-casting light in its own pass blended in sRGB space, which makes lit surfaces
# about twice as bright as in Vulkan Mobile (godotengine/godot#90259, open). The sun energy used there is calibrated by
# eye and by pixel against the Mobile picture (0.8 -> 0.28, measured 21 Dec 2026); see NOTES.md.
const GL_SHADOW_ENERGY := 0.28
var gl_energy_fix := false
var ready_frames := 0
var fixed_t := -1.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	own_light = OS.has_feature("ownlight") or "--ownlight" in args
	if own_light:
		OwnLight.add_uniforms()
	shadows = not OS.has_feature("noshadows") # compile-time switch: custom feature tag of the export preset
	for a in args:
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--sun-fixed="): # debug only: a fixed sun direction, to check shadows
			var v := a.substr(12).split_floats(",")
			sun_fixed = Vector3(v[0], v[1], v[2]).normalized()
		elif a.begins_with("--fixed-t="): # pictures only: freeze the scene clock at this second (shots then use wall seconds)
			fixed_t = float(a.substr(10))
		elif a == "--noshadows": # desktop checks only (Android APKs use the feature tag)
			shadows = false
		elif a.begins_with("--minutes="):
			max_minutes = int(a.substr(10))
		elif a.begins_with("--shot="):
			var parts := a.substr(7).split(":", true, 1)
			shots.append([float(parts[0]), parts[1]])
	if shadows and _api().begins_with("gles"):
		light_energy = GL_SHADOW_ENERGY
		gl_energy_fix = true
	if out_path == "":
		out_path = OS.get_user_data_dir().path_join("godot-%s.json" % _platform())
	PlanetNoise.print_vectors()

	world = PlanetWorld.new()
	add_child(world)
	if own_light:
		world.material = OwnLight.solid(Color.WHITE, true)
	world.build_density()
	print("DENSITY_MS %.1f" % world.density_ms)
	world.chunk_applied.connect(_on_chunk_applied)
	RenderingServer.frame_post_draw.connect(_on_post_draw)

	_make_environment()
	_make_keeper()
	flowers = Flowers.new()
	add_child(flowers)
	var tf := Time.get_ticks_usec()
	flowers.build(world, OS.has_feature("culled") or "--culled" in OS.get_cmdline_user_args())
	if own_light:
		flowers.material_override = OwnLight.flower()
		for part in flowers.get_children():
			part.material_override = flowers.material_override
	print("FLOWERS_MS %.1f (mesh %d triangles)" % [(Time.get_ticks_usec() - tf) / 1000.0, flowers.triangles])
	_make_hud()
	world.mesh_all()


func _platform() -> String:
	return OS.get_name().to_lower()


func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	sky_mat.shader = sh
	sky.sky_material = sky_mat
	sky_mat.set_shader_parameter("to_linear", not _api().begins_with("gles"))
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8FA8C8")
	env.ambient_light_energy = 0.3
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color("#FFF4E0")
	sun.shadow_enabled = shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL # one cascade, 2048 map and hard filter: project.godot
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 60.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 400.0
	add_child(camera)
	camera.make_current()


func _make_keeper() -> void:
	keeper = Node3D.new()
	add_child(keeper)
	var body := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.35
	cone.height = 0.9
	cone.radial_segments = 12
	cone.rings = 0
	body.mesh = cone
	body.position = Vector3(0, 0.45, 0)
	body.material_override = _mat(Color("#A32E52"))
	keeper.add_child(body)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.22
	hs.height = 0.44
	head.mesh = hs
	head.position = Vector3(0, 1.0, 0)
	head.material_override = _mat(Color("#F2D2B6"))
	keeper.add_child(head)
	lantern = MeshInstance3D.new()
	var ls := SphereMesh.new()
	ls.radius = 0.08
	ls.height = 0.16
	lantern.mesh = ls
	lantern.position = Vector3(0.35, 0.6, -0.15)
	lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lm := _std(Color("#FFD27A"))
	lm.emission_enabled = true
	lm.emission = Color("#FFD27A")
	lantern.material_override = lm
	keeper.add_child(lantern)
	var light := OmniLight3D.new()
	light.omni_range = 6.0
	light.light_color = Color("#FFD6A0")
	light.light_energy = 1.5
	light.visible = not own_light
	lantern.add_child(light)


# Matte diffuse only: Lambert, no specular, roughness 1, metallic 0 (SPEC_V2 rule 3).
func _mat(c: Color) -> Material:
	return OwnLight.solid(c) if own_light else _std(c)


func _std(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.metallic = 0.0
	return m


func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	layer.add_child(hud)
	var btn := Button.new()
	btn.text = "Dig"
	btn.custom_minimum_size = Vector2(120, 64)
	btn.add_theme_font_size_override("font_size", 24)
	btn.anchor_left = 1.0; btn.anchor_top = 1.0; btn.anchor_right = 1.0; btn.anchor_bottom = 1.0
	btn.offset_left = -140; btn.offset_top = -84; btn.offset_right = -20; btn.offset_bottom = -20
	layer.add_child(btn) # does nothing in the bench


func _process(_delta: float) -> void:
	# Frame time = wall clock between the starts of two successive frames (monotonic clock).
	var now := Time.get_ticks_usec()
	frame_idx += 1
	var dt_ms := (now - last_us) / 1000.0
	last_us = now
	# Dig latency stops at the START of the first frame after the frame that drew the new mesh.
	for k in applied_this_frame:
		var d: Dictionary = dig_pending[k]
		dig_ms.append((now - int(d["t_us"])) / 1000.0)
		dig_frames.append(frame_idx - int(d["frame"]))
		dig_pending.erase(k)
	applied_this_frame.clear()

	var t := 0.0
	var shot_clock := 0.0
	if started:
		t = (now - minute_start_us) / 1e6
		if fixed_t >= 0.0:
			shot_clock = t
			t = fixed_t
		if minute > 1 or t > WARMUP_S:
			all_ms.append(dt_ms)
			(day_ms if is_day else night_ms).append(dt_ms)
			if t >= DIG_START and t < DIG_WIN_END:
				dig_win_ms.append(dt_ms)
		if minute == 1:
			while not t_marks.is_empty() and t >= t_marks[0]:
				print("STUDY_T %d" % int(t_marks.pop_front()))

	world.apply_results()

	# Digging: every 0.25 s from t = 20 s, 60 digs. The timer starts BEFORE the carve.
	while started and digs_done < DIG_COUNT and t >= DIG_START + digs_done * 0.25:
		var c := DIG_A.lerp(DIG_B, float(digs_done) / (DIG_COUNT - 1))
		var t0 := Time.get_ticks_usec()
		var jobs := world.dig(c, 2.0)
		dig_pending[digs_done] = {"chunks": jobs, "t_us": t0, "frame": frame_idx}
		digs_done += 1

	_update_keeper(t)
	_update_sun(t)
	_update_hud(dt_ms)
	if started:
		ready_frames += 1
	if not shots.is_empty() and started and ready_frames >= 40 and maxf(t, shot_clock) >= shots[0][0]:
		var shot: Array = shots.pop_front()
		get_viewport().get_texture().get_image().save_png(shot[1])

	if started and t >= MINUTE_S:
		_end_minute(t)
		if max_minutes > 0 and minute > max_minutes:
			get_tree().quit()
			return
		# The scene starts again: clock 0, digs repeated at the same places, keeper from its start.
		minute_start_us = Time.get_ticks_usec()
		digs_done = 0
		all_ms.clear(); day_ms.clear(); night_ms.clear(); dig_win_ms.clear()
		dig_ms.clear(); dig_frames.clear()


func _on_chunk_applied(c: int, gen: int) -> void:
	for k in dig_pending.keys():
		var jobs: Dictionary = dig_pending[k]["chunks"]
		if jobs.has(c) and gen >= jobs[c]:
			jobs.erase(c)
			if jobs.is_empty():
				applied_this_frame.append(k)


# The first frame in which the whole planet has its meshes and has been drawn: the bench clock starts here.
func _on_post_draw() -> void:
	if started or world.world_mesh_ms < 0.0:
		return
	started = true
	minute_start_us = Time.get_ticks_usec()
	print("STUDY_WORLD_READY")
	print("STUDY_SIZE render target %s, window %s, render scale %.1f" % [get_viewport().get_visible_rect().size,
		DisplayServer.window_get_size(), get_viewport().scaling_3d_scale])


func _walk_angle(t: float) -> float:
	# Walk for 20 s to reach the top, stand still from 20 s to 35 s, then walk on.
	var walked := minf(t, DIG_START) + maxf(t - DIG_END, 0.0) - DIG_START
	return walked * WALK_SPEED / PLANET_R


func _update_keeper(t: float) -> void:
	var standing := t >= DIG_START and t < DIG_END
	if not standing:
		var a := _walk_angle(t)
		var up := Vector3(sin(a), cos(a), 0.0)
		keeper_fwd = Vector3(cos(a), -sin(a), 0.0)
		# Snap to the ground: march the density along -up in 0.1 m steps.
		var r := 58.0
		while r > 30.0 and world.sample(up * r) <= 0.0:
			r -= 0.1
		keeper_pos = up * r
	var up_v := keeper_pos.normalized()
	var back := -keeper_fwd
	var right := up_v.cross(back).normalized()
	keeper.transform = Transform3D(Basis(right, up_v, back), keeper_pos)
	var head := keeper_pos + up_v * 1.0
	var cam_pos := keeper_pos + up_v * 2.5 - keeper_fwd * 6.0
	camera.look_at_from_position(cam_pos, head, up_v)


func _update_sun(t: float) -> void:
	var phi := TAU * t / 60.0
	var s := Vector3(-sin(phi), cos(phi), 0.0) # direction TO the sun, overhead at t = 0
	if sun_fixed != Vector3.ZERO:
		s = sun_fixed
	sun.basis = Basis.looking_at(-s, Vector3(0, 0, 1))
	var d := s.dot(keeper_pos.normalized()) # day: sun above the keeper's horizon
	is_day = d > 0.001
	# By day the sun light and its shadow pass are on; by night the light (and so its shadow pass) is off.
	sun.light_energy = light_energy
	sun.visible = is_day and not own_light
	# Sky, fog and ambient follow a smooth version of the same angle (sky only, no extra cost).
	var k := smoothstep(-0.1, 0.15, d)
	var h := NIGHT_H.lerp(DAY_H, k)
	var z := NIGHT_Z.lerp(DAY_Z, k)
	sky_mat.set_shader_parameter("horizon", Vector3(h.r, h.g, h.b))
	sky_mat.set_shader_parameter("zenith", Vector3(z.r, z.g, z.b))
	env.fog_light_color = h
	env.ambient_light_energy = lerpf(0.2, 0.3, k)
	if own_light:
		OwnLight.update(s, is_day, lantern.global_position, env.ambient_light_color, env.ambient_light_energy, h)


# Process RSS from /proc on Android and Linux; elsewhere the engine's static heap monitor (debug builds
# only, it reads 0 in release builds; bench.sh measures the RSS of the macOS run from outside).
func _mem_mb() -> float:
	if FileAccess.file_exists("/proc/self/status"):
		var f := FileAccess.open("/proc/self/status", FileAccess.READ)
		if f:
			for line in f.get_as_text().split("\n"):
				if line.begins_with("VmRSS:"):
					mem_source = "process RSS (/proc/self/status VmRSS), sampled 4 times a second"
					return float(line.substr(6).strip_edges().split(" ")[0]) / 1024.0 # "VmRSS:   123456 kB"
	mem_source = "Performance.MEMORY_STATIC (engine heap; 0 in release builds)"
	return Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0


func _update_hud(dt_ms: float) -> void:
	hud_frames += 1
	hud_time += dt_ms
	hud_timer += dt_ms
	if hud_timer < 250.0:
		return
	var fps := hud_frames * 1000.0 / hud_time
	var mem_mb := _mem_mb()
	mem_peak = maxf(mem_peak, mem_mb)
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	hud.text = "%.0f fps  %.2f ms  mem %.0f MB  vram %.0f MB" % [fps, hud_time / hud_frames, mem_mb, vram]
	hud_timer = 0.0
	hud_frames = 0
	hud_time = 0.0


func _pct(sorted: PackedFloat64Array, p: float) -> float:
	if sorted.is_empty():
		return 0.0
	var i := clampi(int(ceil(p * sorted.size())) - 1, 0, sorted.size() - 1)
	return snappedf(sorted[i], 0.001)


func _stats(a: PackedFloat64Array) -> Dictionary:
	var s := a.duplicate()
	s.sort()
	return {"p50": _pct(s, 0.5), "p95": _pct(s, 0.95), "p99": _pct(s, 0.99), "max": _pct(s, 1.0)}


func _api() -> String:
	var n := RenderingServer.get_current_rendering_driver_name()
	if n == "vulkan" or n == "metal" or n == "d3d12":
		return n
	return "gles3" if n.begins_with("opengl3") else n


func _end_minute(t: float) -> void:
	var dsum := 0.0
	var dmax := 0.0
	var df := 0.0
	for i in dig_ms.size():
		dsum += dig_ms[i]
		dmax = maxf(dmax, dig_ms[i])
		df += dig_frames[i]
	var n := dig_ms.size()
	var vi := Engine.get_version_info()
	var api := _api()
	var wt := world.triangles_total()
	var res := {
		"engine": "godot",
		"version": "%s (%s)" % [vi["string"], vi["hash"].substr(0, 9)],
		"variant": "%s%s%s-%s" % [api, "-ownlight" if own_light else "", "-culled" if flowers.get_child_count() > 0 else "", "shadows" if shadows else "noshadows"],
		"build": "release" if not OS.is_debug_build() else "debug",
		"api": api,
		"minute": minute,
		"frames": all_ms.size(),
		"seconds": snappedf(minf(t, MINUTE_S) - (WARMUP_S if minute == 1 else 0.0), 0.01),
		"size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"all": _stats(all_ms),
		"day": _stats(day_ms),
		"night": _stats(night_ms),
		"dig": _stats(dig_win_ms),
		"dig_latency": {"avg_ms": snappedf(dsum / maxi(n, 1), 0.001), "max_ms": snappedf(dmax, 0.001),
			"avg_frames": snappedf(df / maxi(n, 1), 0.001), "n": n},
		"triangles": wt + Flowers.COUNT * flowers.triangles,
		"triangles_world": wt,
		"triangles_flowers": Flowers.COUNT * flowers.triangles,
		"world_build_ms": snappedf(world.world_mesh_ms, 0.1),
		"density_ms": snappedf(world.density_ms, 0.1),
		"shadows": shadows,
		"sun_energy": light_energy,
		"mem_mb_peak": snappedf(mem_peak, 0.1),
		"renderer": "%s / %s" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()],
		"notes": "GDScript. Density grid and surface nets on WorkerThreadPool (one task per chunk), ArrayMesh made on the main thread. Flowers: one MultiMesh, 160 triangles each, scale 1.0, receive shadows only. Terrain and keeper cast and receive; the lantern casts none. Sun light and shadow pass off by night. Lambert, no specular, linear tonemap, no MSAA. world_build_ms = world.mesh_all start to the last chunk applied (density grid not included, see density_ms). triangles = world + 2000 flowers (keeper and lantern meshes not counted). Frame time = start-to-start wall clock; vsync requested off. mem = process RSS from /proc, 4 times a second.",
	}
	var txt := JSON.stringify(res)
	var parts := ceili(float(txt.length()) / PART_CHARS)
	for i in parts:
		print("STUDY_RESULT %d %d/%d %s" % [minute, i + 1, parts, txt.substr(i * PART_CHARS, PART_CHARS)])
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(res, "  ") + "\n")
		f.close()
	minute += 1


