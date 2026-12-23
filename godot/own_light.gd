# Control variant "ownlight" (not part of the comparison): the scene lit by the same few lines of shader code as the Defold port
# (defold/materials/light.glsl) in place of Godot's own lights and materials. It answers one question: how much of the
# difference between the two is the shader and how much is the engine. No shadows: an unshaded shader cannot read Godot's map.
class_name OwnLight

const LIGHT := """
global uniform vec4 own_sun_dir;
global uniform vec4 own_sun_col;
global uniform vec4 own_ambient;
global uniform highp vec4 own_lamp_pos;
global uniform vec4 own_lamp_col;
global uniform vec4 own_fog_col;
global uniform vec4 own_fog;
varying highp vec3 wpos;
varying vec3 wnormal;
varying vec3 col;
vec3 srgb_to_lin(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}
vec3 shade(vec3 albedo, vec3 n, highp vec3 p, highp vec3 cam) {
	vec3 light = own_ambient.rgb;
	if (own_sun_dir.w > 0.5) {
		light += own_sun_col.rgb * max(dot(n, own_sun_dir.xyz), 0.0);
	}
	highp vec3 to_lamp = own_lamp_pos.xyz - p;
	highp float dist = length(to_lamp);
	float att = clamp(1.0 - dist / own_lamp_pos.w, 0.0, 1.0);
	light += own_lamp_col.rgb * (att * att * max(dot(n, to_lamp / max(dist, 0.0001)), 0.0));
	float f = clamp((length(p - cam) - own_fog.x) / (own_fog.y - own_fog.x), 0.0, 1.0);
	// the OpenGL renderer shows an unshaded colour as it is, so the sRGB curve is ours, as in the Defold shader
	vec3 c = mix(albedo * light, own_fog_col.rgb, f);
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}
"""
const HEAD := "shader_type spatial;\nrender_mode unshaded, fog_disabled, shadows_disabled%s;\n"
const SOLID := """
uniform vec4 base : source_color = vec4(1.0);
uniform bool vertex_colours = false;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = mat3(MODEL_MATRIX) * NORMAL;
	col = vertex_colours ? srgb_to_lin(COLOR.rgb) : base.rgb;
}
void fragment() {
	ALBEDO = shade(col, normalize(wnormal), wpos, CAMERA_POSITION_WORLD);
}
"""
const FLOWER := """
const vec3 TINTS[4] = vec3[4](vec3(0.949020, 0.756863, 0.305882), vec3(0.909804, 0.415686, 0.572549),
	vec3(0.607843, 0.482353, 0.878431), vec3(0.960784, 0.945098, 0.909804));
void vertex() {
	VERTEX.x += 0.05 * VERTEX.y * sin(TIME * 2.0 + INSTANCE_CUSTOM.a);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = mat3(MODEL_MATRIX) * NORMAL;
	vec3 green = srgb_to_lin(vec3(0.243137, 0.490196, 0.227451));
	vec3 yellow = srgb_to_lin(vec3(0.968627, 0.819608, 0.329412));
	col = mix(mix(green, yellow, UV.y), srgb_to_lin(TINTS[int(INSTANCE_CUSTOM.r + 0.5)]), UV.x);
}
void fragment() {
	vec3 n = normalize(wnormal);
	if (dot(n, CAMERA_POSITION_WORLD - wpos) < 0.0) {
		n = -n;
	}
	ALBEDO = shade(col, n, wpos, CAMERA_POSITION_WORLD);
}
"""


static func _material(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


static func add_uniforms() -> void:
	for n in ["own_sun_dir", "own_sun_col", "own_ambient", "own_lamp_pos", "own_lamp_col", "own_fog_col", "own_fog"]:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4())


static func solid(c: Color, vertex_colours := false) -> ShaderMaterial:
	var m := _material(HEAD % "" + LIGHT + SOLID)
	m.set_shader_parameter("base", c)
	m.set_shader_parameter("vertex_colours", vertex_colours)
	return m


static func flower() -> ShaderMaterial:
	return _material(HEAD % ", cull_disabled" + LIGHT + FLOWER)


static func update(sun_dir: Vector3, day: bool, lamp: Vector3, ambient: Color, ambient_energy: float, fog: Color) -> void:
	var lin := func(c: Color, e: float) -> Vector4:
		var l := c.srgb_to_linear()
		return Vector4(l.r * e, l.g * e, l.b * e, 1.0)
	var put := RenderingServer.global_shader_parameter_set
	put.call("own_sun_dir", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, 1.0 if day else 0.0))
	put.call("own_sun_col", lin.call(Color("#FFF4E0"), 0.8))
	put.call("own_ambient", lin.call(ambient, ambient_energy))
	put.call("own_lamp_pos", Vector4(lamp.x, lamp.y, lamp.z, 6.0))
	put.call("own_lamp_col", lin.call(Color("#FFD6A0"), 1.5))
	put.call("own_fog_col", lin.call(fog, 1.0))
	put.call("own_fog", Vector4(30, 120, 0, 0))
