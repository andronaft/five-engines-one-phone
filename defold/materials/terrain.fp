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
    out_fragColor = vec4(shade(var_color, normalize(var_normal), var_wpos, var_spos, sun_dir, sun_col, ambient, lamp_pos, lamp_col, cam_pos, fog_col, fog), 1.0);
}
