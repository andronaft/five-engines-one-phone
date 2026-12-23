// Shared lighting for terrain, keeper and flowers: matte (Lambert) only, world space, all colours linear.
// Values come from the render script's constant buffer every frame; the C-side colours are linearised in Lua,
// so a pixel pays for one pow (the sRGB output), as in the engines that write to an sRGB target.
#include "/materials/variant.glsl"

#if SHADOWS
uniform highp sampler2D shadow_map; // the depth texture of the sun's render target
#endif

vec3 to_srgb(vec3 c)
{
    return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

// 1 = lit, 0 = in shadow. One hard comparison (GLES cannot be given a compare sampler from Defold's API).
float sun_visibility(highp vec3 s)
{
#if SHADOWS
    if (s.x <= 0.0 || s.x >= 1.0 || s.y <= 0.0 || s.y >= 1.0 || s.z >= 1.0) return 1.0; // outside the 50 m box
    return s.z - 0.0004 > textureLod(shadow_map, s.xy, 0.0).r ? 0.0 : 1.0;
#else
    return 1.0;
#endif
}

vec3 shade(vec3 albedo, vec3 n, highp vec3 wpos, highp vec3 spos,
           vec4 sun_dir, vec4 sun_col, vec4 ambient, highp vec4 lamp_pos, vec4 lamp_col,
           highp vec4 cam_pos, vec4 fog_col, highp vec4 fog)
{
    vec3 light = ambient.rgb;
    if (sun_dir.w > 0.5) { // day; at night there is no sun light and no shadow lookup
        float ndl = dot(n, sun_dir.xyz);
        if (ndl > 0.0) light += sun_col.rgb * (ndl * sun_visibility(spos));
    }
    highp vec3 to_lamp = lamp_pos.xyz - wpos;
    highp float dist = length(to_lamp);
    float att = clamp(1.0 - dist / lamp_pos.w, 0.0, 1.0);
    light += lamp_col.rgb * (att * att * max(dot(n, to_lamp / max(dist, 0.0001)), 0.0));
    highp float d = length(wpos - cam_pos.xyz);
    float f = clamp((d - fog.x) / (fog.y - fog.x), 0.0, 1.0);
    return to_srgb(mix(albedo * light, fog_col.rgb, f));
}
