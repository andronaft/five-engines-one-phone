// Sky gradient on an inside-out sphere around the camera: horizon -> zenith along the keeper's up.
import bevy_pbr::render::{
    forward_io::VertexOutput,
    mesh_view_bindings::view,
};

struct Sky {
    horizon: vec4<f32>,
    zenith: vec4<f32>,
    up: vec4<f32>,
}

@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> sky: Sky;

@fragment
fn fragment(in: VertexOutput) -> @location(0) vec4<f32> {
    let dir = normalize(in.world_position.xyz - view.world_position);
    let h = clamp(dot(dir, sky.up.xyz), 0.0, 1.0);
    let c = mix(sky.horizon.rgb, sky.zenith.rgb, smoothstep(0.0, 0.7, h));
    return vec4<f32>(c, 1.0);
}
