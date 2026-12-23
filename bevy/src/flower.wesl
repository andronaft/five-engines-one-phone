// Flower vertex shader: the StandardMaterial mesh vertex stage plus wind sway and a per-instance tint.
// WESL (Bevy 0.20's shader dialect, a superset of WGSL; plain .wgsl files in 0.20 cannot import Bevy modules).
import bevy_pbr::render::{
    mesh_functions,
    forward_io::{Vertex, VertexOutput, decompress_vertex},
    view_transformations::position_world_to_clip,
    mesh_view_bindings::globals,
};

@vertex
fn vertex(vertex_in: Vertex) -> VertexOutput {
    var out: VertexOutput;
    let v = decompress_vertex(vertex_in, vertex_in.instance_index);
    // MeshTag = tint index (2 bits) | phase (24 bits) << 2. It lives in the per-instance mesh uniform,
    // so all 2,000 flowers keep the same mesh + material and Bevy batches them.
    let tag = mesh_functions::get_tag(vertex_in.instance_index);
    // The four tints of godot/flowers.gd (#F2C14E #E86A92 #9B7BE0 #F5F1E8), converted from sRGB to linear.
    var palette = array<vec4<f32>, 4>(
        vec4<f32>(0.887923, 0.533276, 0.076185, 1.0),
        vec4<f32>(0.806952, 0.144128, 0.287441, 1.0),
        vec4<f32>(0.327778, 0.198069, 0.745404, 1.0),
        vec4<f32>(0.913099, 0.879622, 0.806952, 1.0),
    );
    let phase = f32(tag >> 2u) / 16777216.0 * 6.2831853;
    var local = v.position;
    // offset = 0.05 * height * sin(time * 2 + instance phase), height = local y (the stem is up)
    local.x += 0.05 * local.y * sin(globals.time * 2.0 + phase);
    let world_from_local = mesh_functions::get_world_from_local(vertex_in.instance_index);
    out.world_position = mesh_functions::mesh_position_local_to_world(world_from_local, vec4<f32>(local, 1.0));
    out.position = position_world_to_clip(out.world_position.xyz);
    out.world_normal = mesh_functions::mesh_normal_local_to_world(v.normal, vertex_in.instance_index);
@if(VERTEX_COLORS)
    // Petal vertices are white in the mesh (blue channel 1.0); everything else keeps its own colour.
    out.color = select(v.color, palette[tag & 3u], v.color.b > 0.99);
@if(VERTEX_OUTPUT_INSTANCE_INDEX)
    out.instance_index = vertex_in.instance_index;
    return out;
}
