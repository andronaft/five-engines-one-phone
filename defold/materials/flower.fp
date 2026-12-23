#version 140
in highp vec3 var_wpos;
in highp vec3 var_spos;
in mediump vec3 var_normal;
in mediump vec3 var_color;
out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 sun_dir;   // w = 1 by day, 0 by night
    mediump vec4 sun_col;
    mediump vec4 ambient;
    highp vec4 lamp_pos;
    mediump vec4 lamp_col;
    highp vec4 cam_pos;
    mediump vec4 fog_col;
    highp vec4 fog;
};

#include "/materials/light.glsl"

void main()
{
    // two-sided, as in the other ports: the normal faces the viewer
    vec3 n = normalize(var_normal);
    if (dot(n, cam_pos.xyz - var_wpos) < 0.0) n = -n;
    out_fragColor = vec4(shade(var_color, n, var_wpos, var_spos, sun_dir, sun_col, ambient, lamp_pos, lamp_col, cam_pos, fog_col, fog), 1.0);
}
