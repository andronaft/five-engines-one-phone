#version 140
in highp vec2 var_ndc;
out vec4 out_fragColor;

uniform fs_uniforms
{
    highp vec4 cam_right;   // xyz, w = tan(fov/2) * aspect
    highp vec4 cam_up;      // xyz, w = tan(fov/2)
    highp vec4 cam_fwd;
    highp vec4 planet_up;   // the local up at the camera
    mediump vec4 sky_horizon;
    mediump vec4 sky_zenith;
};

void main()
{
    vec3 ray = normalize(cam_fwd.xyz + var_ndc.x * cam_right.w * cam_right.xyz + var_ndc.y * cam_up.w * cam_up.xyz);
    float h = clamp(dot(ray, planet_up.xyz), 0.0, 1.0);
    out_fragColor = vec4(mix(sky_horizon.rgb, sky_zenith.rgb, sqrt(h)), 1.0);
}
