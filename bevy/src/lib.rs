//! "Lantern Planet mini" in Bevy (engine-study-3d/SPEC.md, overridden by SPEC_V2.md).
pub mod mesher;
pub mod noise;
pub mod study;

use std::collections::HashMap;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Instant;

use bevy::asset::{embedded_asset, RenderAssetUsages};
use bevy::camera::visibility::NoFrustumCulling;
use bevy::core_pipeline::tonemapping::{DebandDither, Tonemapping};
use bevy::render::view::screenshot::{save_to_disk, Screenshot};
use bevy::light::{
    CascadeShadowConfigBuilder, DirectionalLightShadowMap, NotShadowCaster, NotShadowReceiver, ShadowFilteringMethod,
};
use bevy::log::LogPlugin;
use bevy::mesh::{MeshTag, PrimitiveTopology};
use bevy::pbr::{ExtendedMaterial, MaterialExtension};
use bevy::prelude::*;
use bevy::render::render_resource::{AsBindGroup, PipelineCache};
use bevy::render::renderer::RenderAdapterInfo;
use bevy::render::settings::{Backends, WgpuSettings};
use bevy::render::view::ViewTarget;
use bevy::render::{Extract, ExtractSchedule, Render, RenderApp, RenderPlugin, RenderSystems};
use bevy::shader::ShaderRef;
use bevy::tasks::{futures::check_ready, AsyncComputeTaskPool, ComputeTaskPool, Task};
use bevy::window::{AppLifecycle, PresentMode};
use bevy::winit::WinitSettings;
#[cfg(not(target_os = "android"))]
use bevy::window::WindowResolution;

use mesher::{MeshData, Palette};

pub const BEVY_VERSION: &str = "0.20.1";
const MINUTE_SECONDS: f32 = 60.0;
const WARMUP_SECONDS: f32 = 2.0;
const PLANET_R: f32 = 50.0;
/// Compile-time switch of SPEC_V2: everything else is identical in the two builds.
const SHADOWS: bool = cfg!(feature = "shadows");
/// Sunlight on a surface that faces the sun = 0.8 x its colour (the same as the Godot port), at Bevy's default
/// exposure (EV100 9.7: 1 / (1.2 * 2^9.7)) and with the 1/pi of a diffuse surface.
const SUN_LUX: f32 = 2_500.0;

static PROCESS_START: OnceLock<Instant> = OnceLock::new();

fn since_start_ms(t: Instant) -> f64 {
    (t - *PROCESS_START.get().unwrap()).as_secs_f64() * 1000.0
}

fn hex(h: u32) -> Color {
    Color::srgb_u8((h >> 16) as u8, (h >> 8) as u8, h as u8)
}

fn lin(h: u32) -> [f32; 4] {
    hex(h).to_linear().to_f32_array()
}

// ---------------------------------------------------------------------------------------------
// Shared state between the main world and the render thread (first frame, mesh-on-screen times).

#[derive(Default)]
struct SharedState {
    /// End of the first rendered frame that had every terrain mesh and every pipeline: the bench clock starts here.
    world_ready: Option<Instant>,
    api: &'static str,
    renderer: String,
    /// The real render target of the 3D pass.
    size: (u32, u32),
    /// Newest dig whose meshes have been drawn.
    drawn_dig: u32,
    /// Opaque main pass: (multi-draw batch sets, batchable bins, unbatchable entities), max over the run.
    opaque_phase: (usize, usize, usize),
}

#[derive(Resource, Clone, Default)]
struct Shared(Arc<Mutex<SharedState>>);

/// Main world: the newest dig whose meshes are all in the asset store (0 = none yet).
#[derive(Resource, Default, Clone, Copy)]
struct AppliedGen {
    world: bool,
    dig_id: u32,
}

#[derive(Resource, Default)]
struct RenderApplied(AppliedGen);

fn extract_applied(applied: Extract<Res<AppliedGen>>, mut r: ResMut<RenderApplied>) {
    r.0 = **applied;
}

/// Counts what Bevy's binned opaque phase will draw: one multi-draw call per batch set (on Metal wgpu
/// runs that as one indirect draw per bin, i.e. per distinct mesh), plus batchable bins and unbatchable entities.
fn count_opaque_phase(
    phases: Res<bevy::render::render_phase::ViewBinnedRenderPhases<bevy::core_pipeline::core_3d::Opaque3d>>,
    shared: Res<Shared>,
) {
    let (mut sets, mut bins, mut single) = (0, 0, 0);
    for phase in phases.0.values() {
        sets += phase.multidrawable_meshes.len();
        bins += phase.batchable_meshes.len();
        single += phase.unbatchable_meshes.values().map(|u| u.entities.len()).sum::<usize>();
    }
    let mut s = shared.0.lock().unwrap();
    s.opaque_phase = (sets.max(s.opaque_phase.0), bins.max(s.opaque_phase.1), single.max(s.opaque_phase.2));
}

fn after_render(
    r: Res<RenderApplied>,
    shared: Res<Shared>,
    adapter: Res<RenderAdapterInfo>,
    pipelines: Res<PipelineCache>,
    targets: Query<&ViewTarget>,
) {
    let now = Instant::now();
    let mut s = shared.0.lock().unwrap();
    s.drawn_dig = r.0.dig_id;
    if s.world_ready.is_none() && r.0.world && pipelines.waiting_pipelines().next().is_none() {
        use bevy::render::settings::Backends as B;
        s.world_ready = Some(now);
        s.api = match B::from(adapter.backend) {
            B::VULKAN => "vulkan",
            B::GL => "gles3",
            B::METAL => "metal",
            _ => "other",
        };
        s.renderer = format!("{} / {}", adapter.name, adapter.driver_info);
        if let Some(t) = targets.iter().next() {
            let size = t.main_texture().size();
            s.size = (size.width, size.height);
        }
        study::line("STUDY_WORLD_READY");
        study::line(&format!(
            "STUDY_SIZE render target {}x{}, render scale 1.0, api {}, {}",
            s.size.0, s.size.1, s.api, s.renderer
        ));
        study::line(&format!("STUDY_STARTUP {:.0} ms from Rust main() to STUDY_WORLD_READY", since_start_ms(now)));
    }
}

// ---------------------------------------------------------------------------------------------
// World resources

#[derive(Resource)]
struct Grid(Vec<f32>);

#[derive(Resource)]
struct Offscreen(Option<Handle<Image>>);

#[derive(Resource)]
struct TerrainAssets {
    material: Handle<StandardMaterial>,
}

struct PendingMesh {
    ci: usize,
    version: u32,
    dig_id: u32,
    task: Task<(Option<Mesh>, usize)>,
}

#[derive(Resource, Default)]
struct Chunks {
    entity: HashMap<usize, Entity>,
    tris: HashMap<usize, usize>,
    version: Vec<u32>,
    applied_version: Vec<u32>,
    pending: Vec<PendingMesh>,
    remaining: HashMap<u32, usize>,
    /// dig dig_id -> (dig call time, frame)
    dig_started: HashMap<u32, (Instant, u64)>,
    /// newest dig id handed out (goes on counting through the minutes)
    last_dig_id: u32,
}

#[derive(Resource, Default)]
struct Bench {
    frame: u64,
    last_frame: Option<Instant>,
    /// Start of the current scene minute.
    clock0: Option<Instant>,
    minute: u32,
    /// Scene time, 0..60 s.
    t: f32,
    /// By day the sun light and its shadow pass exist (set once per frame in `sun_and_sky`).
    day: bool,
    paused_at: Option<Instant>,
    suspends: u32,
    all_ms: Vec<f32>,
    day_ms: Vec<f32>,
    night_ms: Vec<f32>,
    dig_window_ms: Vec<f32>,
    marks: usize,
    grid_ms: f64,
    world_mesh_start: Option<Instant>,
    world_mesh_ms: Option<f64>,
    chunks_meshed: usize,
    next_dig: u32,
    dig_chunks: u32,
    dig_ms: Vec<f64>,
    dig_frames: Vec<u64>,
    mem_peak_mb: f64,
    flower_tris: usize,
    keeper_tris: usize,
}

#[derive(Component)]
struct Keeper;
#[derive(Component)]
struct MainCam;
#[derive(Component)]
struct Sun;

/// GLES only: see where it is spawned.
#[derive(Component)]
struct ShadowLayerPad;

/// wgpu's GL code guesses a texture's kind from its layer count and logs an ERROR for each bind group whose guess is
/// wrong: here the empty point-light shadow cube (nothing reads it), several times per frame. It is the only message
/// of that module itself; the modules below it (shader compiler, EGL, queue) stay on.
const LOG_FILTER: &str = if cfg!(feature = "gles") {
    ",wgpu_hal::gles=off,wgpu_hal::gles::adapter=warn,wgpu_hal::gles::command=warn,wgpu_hal::gles::device=warn,\
     wgpu_hal::gles::egl=warn,wgpu_hal::gles::queue=warn"
} else {
    ""
};
#[derive(Component)]
struct SkyDome;
#[derive(Component)]
struct Hud;
#[derive(Component)]
struct Flower;

#[derive(Default)]
struct HudState {
    timer: f32,
    frames: u32,
}

// ---------------------------------------------------------------------------------------------
// Materials

/// Flowers: StandardMaterial + a custom vertex stage (sway, per-instance tint from MeshTag).
#[derive(Asset, AsBindGroup, Reflect, Debug, Clone, Default)]
struct FlowerExt {}

impl MaterialExtension for FlowerExt {
    fn vertex_shader() -> ShaderRef {
        "embedded://lantern_bevy/flower.wesl".into()
    }
}

type FlowerMaterial = ExtendedMaterial<StandardMaterial, FlowerExt>;

#[derive(Asset, AsBindGroup, TypePath, Debug, Clone)]
struct SkyMaterial {
    #[uniform(0)]
    horizon: Vec4,
    #[uniform(0)]
    zenith: Vec4,
    #[uniform(0)]
    up: Vec4,
}

impl Material for SkyMaterial {
    fn fragment_shader() -> ShaderRef {
        "embedded://lantern_bevy/sky.wesl".into()
    }
    fn enable_prepass() -> bool {
        false
    }
    fn enable_shadows() -> bool {
        false
    }
}

// ---------------------------------------------------------------------------------------------

/// The renderer of this build. Desktop without `gles`: Bevy's default (Metal on macOS).
fn wgpu_settings() -> WgpuSettings {
    if cfg!(feature = "gles") {
        // OpenGL ES at the level of WebGL2, asked for explicitly, so that the path does not depend on what a driver
        // claims: no storage buffers (per-instance data in uniform buffers), no compute (no GPU preprocessing,
        // culling or clustering), no optional features. Two limits of that preset are raised: the texture size
        // (a phone screen can be wider than 2048) and the uniform block size (more instances per draw call);
        // both are capped by what the adapter reports.
        let mut limits = bevy::render::settings::WgpuLimits::downlevel_webgl2_defaults();
        limits.max_texture_dimension_1d = 8192;
        limits.max_texture_dimension_2d = 8192;
        limits.max_uniform_buffer_binding_size = 64 << 10;
        WgpuSettings {
            backends: Some(Backends::GL),
            disabled_features: Some(bevy::render::settings::WgpuFeatures::all()),
            constrained_limits: Some(limits),
            ..default()
        }
    } else if cfg!(target_os = "android") {
        WgpuSettings { backends: Some(Backends::VULKAN), ..default() }
    } else {
        WgpuSettings::default()
    }
}

pub fn run() {
    PROCESS_START.get_or_init(Instant::now);
    if std::env::args().any(|a| a == "--noise-check") {
        print!("{}", noise::vectors_text());
        return;
    }
    study::install_panic_hook();
    #[cfg(target_os = "android")]
    if let Some(app) = bevy::android::ANDROID_APP.get() {
        use bevy::android::android_activity::WindowManagerFlags as F;
        app.set_window_flags(F::KEEP_SCREEN_ON | F::FULLSCREEN, F::empty());
    }

    let window = Window {
        title: "Lantern Planet mini (Bevy)".into(),
        #[cfg(not(target_os = "android"))]
        resolution: WindowResolution::new(1280, 720).with_scale_factor_override(1.0),
        // V-sync off: Mailbox, else Immediate, else Fifo. Bevy logs the fallback for this mode (not for AutoNoVsync),
        // so the result can say which one the screen really got.
        present_mode: PresentMode::Mailbox,
        resizable: false,
        ..default()
    };

    let shared = Shared::default();
    let mut app = App::new();
    app.add_plugins(
        DefaultPlugins
            .set(WindowPlugin { primary_window: Some(window), ..default() })
            .set(LogPlugin {
                custom_layer: study::log_layer,
                filter: format!("{}{LOG_FILTER}", bevy::log::DEFAULT_FILTER),
                ..default()
            })
            .set(RenderPlugin { render_creation: wgpu_settings().into(), ..default() }),
    );
    // The shaders are compiled into the binary (no assets folder to package on Android).
    // Registered before the material plugins, which request their shaders while they build.
    embedded_asset!(app, "flower.wesl");
    embedded_asset!(app, "sky.wesl");
    app.add_plugins(MaterialPlugin::<FlowerMaterial>::default())
    .add_plugins(MaterialPlugin::<SkyMaterial>::default())
    .insert_resource(ClearColor(hex(0xBFE3EE)))
    .insert_resource(GlobalAmbientLight { color: Color::WHITE, brightness: 300.0, ..default() })
    .insert_resource(DirectionalLightShadowMap { size: 2048 })
    // Draw every frame, also in the moments when Android says that the window has no focus.
    .insert_resource(WinitSettings::continuous())
    .insert_resource(shared.clone())
    .init_resource::<AppliedGen>()
    .init_resource::<Chunks>()
    .init_resource::<Bench>()
    .add_systems(Startup, (setup_world, setup_scene).chain())
    .add_systems(First, frame_clock)
    .add_systems(
        Update,
        (keeper_and_camera, dig_driver, poll_meshes, sun_and_sky, hud, shots).chain(),
    );
    if cfg!(feature = "gles") {
        // In the same frame in which the asset server delivers the shader (PreUpdate), before the render world sees it.
        app.add_systems(PostUpdate, no_point_shadow_lookup.before(bevy::asset::AssetEventSystems));
    }
    let render_app = app.sub_app_mut(RenderApp);
    render_app
        .insert_resource(shared)
        .init_resource::<RenderApplied>()
        .add_systems(ExtractSchedule, extract_applied)
        .add_systems(Render, after_render.after(RenderSystems::Render))
        .add_systems(Render, count_opaque_phase.in_set(RenderSystems::Render).before(after_render));

    app.run();
}

/// GLES: Bevy's PBR shader always contains the lookup into the point-light shadow cubes. In GLSL that one call needs
/// GL_EXT_texture_shadow_lod; on a driver without it the shader does not compile and nothing is drawn. No point light
/// of this scene casts a shadow, so the function (never reached) becomes a constant and the call disappears.
fn no_point_shadow_lookup(mut shaders: ResMut<Assets<Shader>>, mut done: Local<bool>) {
    const HEAD: &str =
        "fn sample_shadow_cubemap_hardware(light_local: vec3<f32>, depth: f32, light_id: u32) -> f32 {";
    if *done {
        return;
    }
    let Some(id) = shaders.iter().find(|(_, s)| s.path.ends_with("render/shadow_sampling.wesl")).map(|(id, _)| id)
    else {
        return;
    };
    *done = true;
    let mut shader = shaders.get_mut(id).unwrap();
    let source = shader.source.as_str().to_string();
    let Some((before, rest)) = source.split_once(HEAD) else {
        error!("shadow_sampling.wesl has changed; the point-light shadow lookup stays in");
        return;
    };
    let Some((_, after)) = rest.split_once("\n}\n") else { return };
    *shader = Shader::from_wesl(format!("{before}{HEAD}\n    return 1.0;\n}}\n{after}"), shader.path.clone());
}

// ---------------------------------------------------------------------------------------------
// Startup

fn terrain_palette() -> Palette {
    Palette { grass: lin(0x6FAE4E), soil: lin(0x8A5A3C), stone: lin(0x6E7684) }
}

fn build_chunk_mesh(data: MeshData) -> (Option<Mesh>, usize) {
    let tris = data.triangles();
    if tris == 0 {
        return (None, 0);
    }
    let mut mesh = Mesh::new(PrimitiveTopology::TriangleList, RenderAssetUsages::RENDER_WORLD);
    mesh.insert_attribute(Mesh::ATTRIBUTE_POSITION, data.positions);
    mesh.insert_attribute(Mesh::ATTRIBUTE_NORMAL, data.normals);
    mesh.insert_attribute(Mesh::ATTRIBUTE_COLOR, data.colors);
    (Some(mesh), tris)
}

fn spawn_mesh_task(chunks: &mut Chunks, grid: &[f32], ci: usize, dig_id: u32) {
    let sub = mesher::copy_sub(grid, ci);
    chunks.version[ci] += 1;
    let version = chunks.version[ci];
    let task = AsyncComputeTaskPool::get().spawn(async move {
        let data = mesher::mesh_chunk(&sub, ci, &terrain_palette());
        build_chunk_mesh(data)
    });
    *chunks.remaining.entry(dig_id).or_insert(0) += 1;
    chunks.pending.push(PendingMesh { ci, version, dig_id, task });
}

fn setup_world(mut commands: Commands, mut bench: ResMut<Bench>, mut chunks: ResMut<Chunks>) {
    // Density grid: 128 x-slabs filled in parallel on Bevy's compute pool.
    let t0 = Instant::now();
    let mut grid = vec![0f32; mesher::N * mesher::N * mesher::N];
    ComputeTaskPool::get().scope(|s| {
        for (x, slab) in grid.chunks_mut(mesher::N * mesher::N).enumerate() {
            s.spawn(async move { mesher::fill_slab(x, slab) });
        }
    });
    bench.grid_ms = t0.elapsed().as_secs_f64() * 1000.0;

    // Mesh every chunk that contains the surface, off the main thread.
    let total = mesher::CHUNKS.pow(3);
    chunks.version = vec![0; total];
    chunks.applied_version = vec![0; total];
    bench.world_mesh_start = Some(Instant::now());
    for ci in 0..total {
        if mesher::chunk_has_surface(&grid, ci) {
            spawn_mesh_task(&mut chunks, &grid, ci, 0);
        }
    }
    info!(
        "grid {:.1} ms, {} surface chunks queued",
        bench.grid_ms,
        chunks.remaining.get(&0).copied().unwrap_or(0)
    );
    commands.insert_resource(Grid(grid));
}

fn surface_radius(grid: &[f32], dir: Vec3) -> f32 {
    // A ray from the origin: march outward until the density turns to air, then interpolate (as godot/flowers.gd).
    let mut r = 40.0f32;
    let mut prev = mesher::sample(grid, (dir * r).into());
    while r < 60.0 {
        let nr = r + 0.1;
        let d = mesher::sample(grid, (dir * nr).into());
        if d <= 0.0 {
            return r + 0.1 * prev / (prev - d);
        }
        prev = d;
        r = nr;
    }
    PLANET_R
}

fn ground_snap(grid: &[f32], up: Vec3) -> Vec3 {
    // March the density along -up in 0.1 m steps from above the highest terrain.
    let mut r = 58.0f32;
    while r > 0.0 {
        if mesher::sample(grid, (up * r).into()) > 0.0 {
            return up * r;
        }
        r -= 0.1;
    }
    Vec3::ZERO
}

/// The mesh of godot/flowers.gd: stem 60 + leaves 12 + centre 16 + petals 72 = 160 triangles, 0.4 m stem, flat shaded.
fn flower_mesh() -> Mesh {
    use std::f32::consts::{PI, TAU};
    const STEM_H: f32 = 0.4;
    let mut pos: Vec<[f32; 3]> = Vec::new();
    let mut nrm: Vec<[f32; 3]> = Vec::new();
    let mut col: Vec<[f32; 4]> = Vec::new();
    // Godot's front faces are clockwise, Bevy's counter-clockwise: the last two corners swap, the normal stays.
    let mut tri = |a: Vec3, b: Vec3, d: Vec3, color: [f32; 4]| {
        let n = (d - a).cross(b - a).normalize_or_zero();
        for p in [a, d, b] {
            pos.push(p.into());
            nrm.push(n.into());
            col.push(color);
        }
    };
    let green = lin(0x3E7D3A);
    let yellow = lin(0xF7D154);
    let white = [1.0; 4]; // the vertex shader puts the tint here
    // Stem: 6 sides, 5 segments.
    let (sides, segs, sr) = (6, 5, 0.018f32);
    for s in 0..segs {
        let (y0, y1) = (STEM_H * s as f32 / segs as f32, STEM_H * (s + 1) as f32 / segs as f32);
        for k in 0..sides {
            let a0 = TAU * k as f32 / sides as f32;
            let a1 = TAU * (k + 1) as f32 / sides as f32;
            let at = |a: f32, y: f32| Vec3::new(a.cos() * sr, y, a.sin() * sr);
            tri(at(a0, y0), at(a0, y1), at(a1, y1), green);
            tri(at(a0, y0), at(a1, y1), at(a1, y0), green);
        }
    }
    // Two leaves, 6 triangles each.
    let up = |y: f32| Vec3::new(0.0, y, 0.0);
    for l in 0..2 {
        let ang = PI * l as f32 + 0.6;
        let dir = Vec3::new(ang.cos(), 0.0, ang.sin());
        let side = Vec3::new(-dir.z, 0.0, dir.x);
        let base = up(0.12);
        let pts = [
            base,
            base + dir * 0.05 + side * 0.025 + up(0.02),
            base + dir * 0.1 + side * 0.03 + up(0.05),
            base + dir * 0.16 + up(0.08),
            base + dir * 0.1 - side * 0.03 + up(0.05),
            base + dir * 0.05 - side * 0.025 + up(0.02),
        ];
        let mid = base + dir * 0.08 + up(0.04);
        for k in 0..6 {
            tri(mid, pts[k], pts[(k + 1) % 6], green);
        }
    }
    // Centre: an 8-sided bicone.
    for k in 0..8 {
        let a0 = TAU * k as f32 / 8.0;
        let a1 = TAU * (k + 1) as f32 / 8.0;
        let p0 = Vec3::new(a0.cos() * 0.035, STEM_H + 0.005, a0.sin() * 0.035);
        let p1 = Vec3::new(a1.cos() * 0.035, STEM_H + 0.005, a1.sin() * 0.035);
        tri(up(STEM_H + 0.03), p1, p0, yellow);
        tri(up(STEM_H - 0.02), p0, p1, yellow);
    }
    // 6 petals, each a fan of 12 triangles over half an ellipse.
    for p in 0..6 {
        let ang = TAU * p as f32 / 6.0;
        let dir = Vec3::new(ang.cos(), 0.0, ang.sin());
        let side = Vec3::new(-dir.z, 0.0, dir.x);
        let root = up(STEM_H) + dir * 0.02;
        let rim = |k: i32| {
            let t = k as f32 / 12.0;
            let along = 0.13 * (t * PI).sin();
            root + dir * along + side * (0.04 * (t * PI).cos()) + up(0.3 * along)
        };
        for k in 0..12 {
            tri(root, rim(k), rim(k + 1), white);
        }
    }
    let mut mesh = Mesh::new(PrimitiveTopology::TriangleList, RenderAssetUsages::RENDER_WORLD);
    mesh.insert_attribute(Mesh::ATTRIBUTE_POSITION, pos);
    mesh.insert_attribute(Mesh::ATTRIBUTE_NORMAL, nrm);
    mesh.insert_attribute(Mesh::ATTRIBUTE_COLOR, col);
    mesh
}

/// Matte: Bevy has one lit material (PBR), so roughness 1, metallic 0 and no specular reflectance.
fn matte(color: Color) -> StandardMaterial {
    StandardMaterial {
        base_color: color,
        perceptual_roughness: 1.0,
        metallic: 0.0,
        reflectance: 0.0,
        ..default()
    }
}

fn mesh_triangles(m: &Mesh) -> usize {
    m.indices().map_or(m.count_vertices(), |i| i.len()) / 3
}

#[allow(clippy::too_many_arguments)]
fn setup_scene(
    mut commands: Commands,
    grid: Res<Grid>,
    mut bench: ResMut<Bench>,
    mut meshes: ResMut<Assets<Mesh>>,
    mut std_mats: ResMut<Assets<StandardMaterial>>,
    mut flower_mats: ResMut<Assets<FlowerMaterial>>,
    mut sky_mats: ResMut<Assets<SkyMaterial>>,
    mut images: ResMut<Assets<Image>>,
) {
    // Debug aid for a locked screen: OFFSCREEN=1 renders into a 1280x720 image instead of the window.
    let offscreen = std::env::var("OFFSCREEN").is_ok().then(|| {
        images.add(Image::new_target_texture(
            1280,
            720,
            bevy::render::render_resource::TextureFormat::Rgba8UnormSrgb,
            None,
        ))
    });
    commands.insert_resource(Offscreen(offscreen.clone()));
    commands.insert_resource(TerrainAssets {
        material: std_mats.add(matte(Color::WHITE)),
    });

    // Camera: 60 degrees vertical, MSAA off, distance fog.
    commands.spawn((
        MainCam,
        Camera3d::default(),
        Projection::Perspective(PerspectiveProjection {
            fov: 60f32.to_radians(),
            near: 0.1,
            far: 1200.0,
            ..default()
        }),
        Msaa::Off,
        Tonemapping::None,
        DebandDither::Disabled,
        ShadowFilteringMethod::Hardware2x2,
        DistanceFog {
            color: hex(0xBFE3EE),
            falloff: FogFalloff::Linear { start: 35.0, end: 140.0 },
            ..default()
        },
        Transform::from_xyz(0.0, 60.0, 10.0).looking_at(Vec3::ZERO, Vec3::Y),
    ));
    if let Some(img) = offscreen {
        commands.queue(move |w: &mut World| {
            let mut q = w.query_filtered::<Entity, With<MainCam>>();
            let e = q.single(w).unwrap();
            w.entity_mut(e).insert(bevy::camera::RenderTarget::Image(img.into()));
        });
    }

    // Sun: one cascade, 2048 x 2048, 50 m shadow distance. Bevy fits the orthographic box to the part of the camera's
    // view that is nearer than that; it has no setting for a fixed box around an object.
    commands.spawn((
        Sun,
        DirectionalLight { illuminance: SUN_LUX, shadow_maps_enabled: SHADOWS, ..default() },
        CascadeShadowConfigBuilder { num_cascades: 1, maximum_distance: 50.0, ..default() }.build(),
        Transform::default().looking_to(-Vec3::Y, Vec3::Z),
    ));

    // GLES: a shadow map with one layer becomes a plain GL_TEXTURE_2D inside wgpu, but Bevy's shader reads an array
    // texture, so the sun's shadow would be lost. This light (no brightness, 0.2 m range, at the camera) has no other
    // purpose than to give the map a second layer. Cost: one more shadow pass, which clears its layer and draws
    // nothing. Off at night together with the sun.
    if cfg!(feature = "gles") && SHADOWS {
        let pad = (
            ShadowLayerPad,
            SpotLight { intensity: 0.0, range: 0.2, shadow_maps_enabled: true, ..default() },
            Transform::from_xyz(0.0, 0.0, -0.3),
        );
        commands.queue(move |w: &mut World| {
            let cam = w.query_filtered::<Entity, With<MainCam>>().single(w).unwrap();
            w.entity_mut(cam).with_child(pad);
        });
    }

    // Sky dome.
    let mut sky_mesh = Sphere::new(1.0).mesh().uv(32, 16);
    sky_mesh.invert_winding().expect("sky winding");
    commands.spawn((
        SkyDome,
        Mesh3d(meshes.add(sky_mesh)),
        MeshMaterial3d(sky_mats.add(SkyMaterial {
            horizon: Vec4::from_array(lin(0xBFE3EE)),
            zenith: Vec4::from_array(lin(0x4A9BE0)),
            up: Vec4::new(0.0, 1.0, 0.0, 0.0),
        })),
        Transform::from_scale(Vec3::splat(900.0)),
        NotShadowCaster,
        NotShadowReceiver,
        NoFrustumCulling,
    ));

    // Keeper: cone body, head, lantern with a point light.
    let body = std_mats.add(matte(hex(0xA32E52)));
    let head = std_mats.add(matte(hex(0xF2D2B6)));
    let lantern = std_mats.add(StandardMaterial { emissive: hex(0xFFD27A).to_linear(), ..matte(hex(0xFFD27A)) });
    let cone = Cone { radius: 0.35, height: 0.9 }.mesh().resolution(12).build();
    let ball = Sphere::new(0.22).mesh().uv(16, 10);
    let lamp = Sphere::new(0.08).mesh().uv(10, 6);
    bench.keeper_tris = [&cone, &ball, &lamp].map(mesh_triangles).iter().sum();
    commands
        .spawn((Keeper, Transform::default(), Visibility::default()))
        .with_children(|k| {
            k.spawn((
                Mesh3d(meshes.add(cone)),
                MeshMaterial3d(body),
                Transform::from_xyz(0.0, 0.45, 0.0),
            ));
            k.spawn((
                Mesh3d(meshes.add(ball)),
                MeshMaterial3d(head),
                Transform::from_xyz(0.0, 1.05, 0.0),
            ));
            k.spawn((
                Mesh3d(meshes.add(lamp)),
                MeshMaterial3d(lantern),
                Transform::from_xyz(0.32, 0.7, -0.25),
                NotShadowCaster,
                PointLight {
                    color: hex(0xFFD6A0),
                    range: 6.0,
                    intensity: 20_000.0,
                    shadow_maps_enabled: false,
                    ..default()
                },
            ));
        });

    // 2,000 flowers: one mesh, one material, a MeshTag each -> Bevy's automatic instancing.
    let fm = flower_mesh();
    bench.flower_tris = mesh_triangles(&fm);
    let fmesh = meshes.add(fm);
    let fmat = flower_mats.add(ExtendedMaterial {
        base: StandardMaterial {
            // Leaves and petals are single sheets, seen from both sides (Godot: cull_disabled).
            double_sided: true,
            cull_mode: None,
            ..matte(Color::WHITE)
        },
        extension: FlowerExt {},
    });
    for i in 0..2000i32 {
        let u = noise::hash3(i, 0, 0, 7) as f32;
        let v = noise::hash3(i, 1, 0, 7) as f32;
        let z = 2.0 * u - 1.0;
        let a = std::f32::consts::TAU * v;
        let s = (1.0 - z * z).max(0.0).sqrt();
        let dir = Vec3::new(s * a.cos(), z, s * a.sin());
        let tint = (noise::hash3(i, 2, 0, 7) * 4.0).floor() as u32;
        // The hash has 24 bits, so the phase fits exactly.
        let phase = (noise::hash3(i, 3, 0, 7) * 16777216.0) as u32;
        let r = surface_radius(&grid.0, dir);
        let side = dir.cross(if dir.z.abs() < 0.9 { Vec3::Z } else { Vec3::X }).normalize();
        let basis = Mat3::from_cols(side, dir, side.cross(dir));
        let mut flower = commands.spawn((
            Flower,
            Mesh3d(fmesh.clone()),
            MeshMaterial3d(fmat.clone()),
            MeshTag::new(tint | (phase << 2)),
            Transform::from_translation(dir * r).with_rotation(Quat::from_mat3(&basis)),
            NotShadowCaster,
        ));
        if cfg!(feature = "allflowers") {
            flower.insert(NoFrustumCulling);
        }
    }

    // HUD: a text line top left, a "Dig" button bottom right (does nothing in the bench).
    commands.spawn((
        Hud,
        Text::new("fps -- | -- ms | -- MB"),
        TextFont::from_font_size(18.0),
        TextColor(Color::WHITE),
        Node { position_type: PositionType::Absolute, left: px(8.0), top: px(6.0), ..default() },
    ));
    commands
        .spawn((
            Node {
                position_type: PositionType::Absolute,
                right: px(16.0),
                bottom: px(16.0),
                width: px(96.0),
                height: px(48.0),
                justify_content: JustifyContent::Center,
                align_items: AlignItems::Center,
                ..default()
            },
            BackgroundColor(hex(0xA32E52)),
        ))
        .with_children(|b| {
            b.spawn((Text::new("Dig"), TextFont::from_font_size(20.0), TextColor(Color::WHITE)));
        });
}

// ---------------------------------------------------------------------------------------------
// Per-frame

/// Runs first in every frame: the frame times, the dig latencies, the scene clock and the end of a minute.
fn frame_clock(
    mut bench: ResMut<Bench>,
    mut chunks: ResMut<Chunks>,
    shared: Res<Shared>,
    mut lifecycle: MessageReader<AppLifecycle>,
    mut exit: MessageWriter<AppExit>,
) {
    let now = Instant::now();
    let bench = &mut *bench;
    bench.frame += 1;
    let (ready, drawn_dig) = {
        let s = shared.0.lock().unwrap();
        (s.world_ready, s.drawn_dig)
    };
    let mut last = bench.last_frame.replace(now);

    // Android took the window away (WillSuspend) or gave it back. No frame runs in between: the scene clock stands
    // still for that time and the gap is not a frame time.
    if let Some(at) = bench.paused_at.take() {
        if let Some(c) = &mut bench.clock0 {
            *c += now - at;
        }
        last = None;
    }
    for l in lifecycle.read() {
        study::line(&format!("STUDY_LIFECYCLE {l:?} minute {} t {:.2}", bench.minute, bench.t));
        if matches!(l, AppLifecycle::Suspended) {
            bench.paused_at = Some(now);
            bench.suspends += 1;
        }
    }

    // Dig latency: from just before the carve to the start of the first frame after the frame that drew the meshes.
    let done: Vec<u32> = chunks.dig_started.keys().copied().filter(|id| *id <= drawn_dig).collect();
    for id in done {
        let (start, frame) = chunks.dig_started.remove(&id).unwrap();
        bench.dig_ms.push((now - start).as_secs_f64() * 1000.0);
        bench.dig_frames.push(bench.frame - frame);
    }

    let Some(ready) = ready else { return };
    let clock0 = match bench.clock0 {
        Some(c) => c,
        None => {
            bench.minute = 1;
            bench.day = true;
            bench.clock0 = Some(ready);
            ready
        }
    };

    // The time since the last frame start belongs to the frame that started then (its scene time and day flag).
    if let Some(last) = last
        && (bench.minute > 1 || bench.t >= WARMUP_SECONDS)
    {
        let dt = (now - last).as_secs_f32() * 1000.0;
        bench.all_ms.push(dt);
        if bench.day { &mut bench.day_ms } else { &mut bench.night_ms }.push(dt);
        if (20.0..36.0).contains(&bench.t) {
            bench.dig_window_ms.push(dt);
        }
    }

    bench.t = now.saturating_duration_since(clock0).as_secs_f32();
    const MARKS: [u32; 3] = [6, 28, 50];
    while bench.minute == 1 && bench.marks < MARKS.len() && bench.t >= MARKS[bench.marks] as f32 {
        study::line(&format!("STUDY_T {}", MARKS[bench.marks]));
        bench.marks += 1;
    }

    if bench.t >= MINUTE_SECONDS {
        let json = result_json(bench, &chunks, &shared);
        study::emit_result(bench.minute, &json);
        // Desktop checks only: MINUTES=n (default 1), then quit. On Android the scene never quits by itself.
        if cfg!(not(target_os = "android")) {
            if let Ok(path) = std::env::var("BENCH_OUT") {
                std::fs::write(&path, format!("{json}\n")).expect("cannot write BENCH_OUT");
            }
            let minutes = std::env::var("MINUTES").ok().and_then(|v| v.parse().ok()).unwrap_or(1);
            if bench.minute >= minutes {
                exit.write(AppExit::Success);
            }
        }
        // The scene starts again: clock 0, the same digs, the keeper from its start.
        bench.minute += 1;
        bench.clock0 = Some(now);
        bench.t = 0.0;
        bench.next_dig = 0;
        bench.dig_chunks = 0;
        for v in [&mut bench.all_ms, &mut bench.day_ms, &mut bench.night_ms, &mut bench.dig_window_ms] {
            v.clear();
        }
        bench.dig_ms.clear();
        bench.dig_frames.clear();
    }
}

fn dig_driver(mut bench: ResMut<Bench>, mut grid: ResMut<Grid>, mut chunks: ResMut<Chunks>) {
    while bench.next_dig < 60 && bench.t >= 20.0 + 0.25 * bench.next_dig as f32 {
        let k = bench.next_dig;
        bench.next_dig += 1;
        let start = Instant::now(); // the carve is part of the latency
        chunks.last_dig_id += 1;
        let dig_id = chunks.last_dig_id;
        let frame = bench.frame;
        chunks.dig_started.insert(dig_id, (start, frame));
        let c = Vec3::new(0.0, 50.0, 0.0).lerp(Vec3::new(0.0, 20.0, 12.0), k as f32 / 59.0);
        let lo = (c - Vec3::splat(3.0)).ceil();
        let hi = (c + Vec3::splat(3.0)).floor();
        let h = mesher::HALF as f32;
        let n = mesher::N as i32;
        let lo_i = [(lo.x + h) as i32, (lo.y + h) as i32, (lo.z + h) as i32].map(|v| v.clamp(0, n - 1));
        let hi_i = [(hi.x + h) as i32, (hi.y + h) as i32, (hi.z + h) as i32].map(|v| v.clamp(0, n - 1));
        for x in lo_i[0]..=hi_i[0] {
            for y in lo_i[1]..=hi_i[1] {
                for z in lo_i[2]..=hi_i[2] {
                    let q = Vec3::new(x as f32 - h, y as f32 - h, z as f32 - h);
                    let dist = q.distance(c);
                    if dist <= 3.0 {
                        let i = mesher::idx(x as usize, y as usize, z as usize);
                        grid.0[i] = grid.0[i].min(dist - 2.0);
                    }
                }
            }
        }
        // Re-mesh every chunk whose point range [c0 - 1, c0 + 16] overlaps the changed points.
        let mut touched = 0;
        for ci in 0..mesher::CHUNKS.pow(3) {
            let o = mesher::chunk_origin(ci);
            let hit = (0..3).all(|a| (o[a] as i32 - 1) <= hi_i[a] && (o[a] as i32 + 16) >= lo_i[a]);
            if hit {
                spawn_mesh_task(&mut chunks, &grid.0, ci, dig_id);
                touched += 1;
            }
        }
        bench.dig_chunks += touched;
    }
}

fn poll_meshes(
    mut commands: Commands,
    mut chunks: ResMut<Chunks>,
    mut bench: ResMut<Bench>,
    mut applied: ResMut<AppliedGen>,
    mut meshes: ResMut<Assets<Mesh>>,
    terrain: Res<TerrainAssets>,
) {
    let chunks = &mut *chunks;
    let mut pending = std::mem::take(&mut chunks.pending);
    let mut finished_gens = Vec::new();
    let mut finished_digs = false;
    pending.retain_mut(|p| {
        let Some((mesh, tris)) = check_ready(&mut p.task) else {
            return true;
        };
        if p.version >= chunks.applied_version[p.ci] {
            chunks.applied_version[p.ci] = p.version;
            match mesh {
                Some(mesh) => {
                    let handle = meshes.add(mesh);
                    chunks.tris.insert(p.ci, tris);
                    if let Some(&e) = chunks.entity.get(&p.ci) {
                        commands.entity(e).insert(Mesh3d(handle));
                    } else {
                        let e = commands
                            .spawn((Mesh3d(handle), MeshMaterial3d(terrain.material.clone()), Transform::IDENTITY))
                            .id();
                        chunks.entity.insert(p.ci, e);
                    }
                }
                None => {
                    chunks.tris.remove(&p.ci);
                    if let Some(e) = chunks.entity.remove(&p.ci) {
                        commands.entity(e).despawn();
                    }
                }
            }
        }
        let left = chunks.remaining.get_mut(&p.dig_id).unwrap();
        *left -= 1;
        if *left == 0 {
            finished_gens.push(p.dig_id);
        }
        false
    });
    chunks.pending = pending;
    for dig_id in finished_gens {
        chunks.remaining.remove(&dig_id);
        if dig_id == 0 {
            let ms = bench.world_mesh_start.unwrap().elapsed().as_secs_f64() * 1000.0;
            bench.world_mesh_ms = Some(ms);
            bench.chunks_meshed = chunks.entity.len();
            applied.world = true;
            info!(
                "world meshed: {} chunks, {} triangles, {:.1} ms (grid {:.1} ms)",
                bench.chunks_meshed,
                chunks.tris.values().sum::<usize>(),
                ms,
                bench.grid_ms
            );
        } else {
            finished_digs = true;
        }
    }
    if finished_digs {
        // Everything up to here is on its way to the screen: the oldest dig that still waits for a mesh, minus one.
        applied.dig_id = chunks.remaining.keys().copied().min().map_or(chunks.last_dig_id, |oldest| oldest - 1);
    }
}

fn keeper_frame(t: f32) -> (Vec3, Vec3) {
    let walk = if t < 20.0 {
        3.0 * (t - 20.0)
    } else if t < 35.0 {
        0.0
    } else {
        3.0 * (t - 35.0)
    };
    let th = walk / PLANET_R;
    (Vec3::new(th.sin(), th.cos(), 0.0), Vec3::new(th.cos(), -th.sin(), 0.0))
}

fn keeper_and_camera(
    bench: Res<Bench>,
    grid: Res<Grid>,
    mut ground: Local<Vec3>,
    mut keeper: Query<&mut Transform, (With<Keeper>, Without<MainCam>)>,
    mut cam: Query<&mut Transform, (With<MainCam>, Without<Keeper>)>,
) {
    let (up, fwd) = keeper_frame(bench.t);
    // While it stands (20-35 s) the keeper keeps the last spot it walked to, as in the Godot port: the tunnel starts
    // right under it, and snapping there would drop keeper and camera into the shaft.
    if !(20.0..35.0).contains(&bench.t) {
        *ground = ground_snap(&grid.0, up);
    }
    let pos = *ground;
    if let Ok(mut k) = keeper.single_mut() {
        *k = Transform::from_translation(pos).looking_to(fwd, up);
    }
    if let Ok(mut c) = cam.single_mut() {
        let eye = pos - fwd * 6.0 + up * 2.5;
        *c = Transform::from_translation(eye).looking_at(pos + up * 1.05, up);
    }
}

#[allow(clippy::type_complexity)]
fn sun_and_sky(
    mut bench: ResMut<Bench>,
    mut sun: Query<(&mut Transform, &mut Visibility), With<Sun>>,
    mut pad: Query<&mut Visibility, (With<ShadowLayerPad>, Without<Sun>)>,
    mut sky: Query<(&mut Transform, &MeshMaterial3d<SkyMaterial>), (With<SkyDome>, Without<Sun>, Without<MainCam>)>,
    mut cam: Query<(&Transform, &mut DistanceFog), (With<MainCam>, Without<Sun>, Without<SkyDome>)>,
    mut sky_mats: ResMut<Assets<SkyMaterial>>,
    mut ambient: ResMut<GlobalAmbientLight>,
) {
    let a = std::f32::consts::TAU * bench.t / 60.0;
    let sun_dir = Vec3::new(-a.sin(), a.cos(), 0.0);
    let (up, _) = keeper_frame(bench.t);
    let e = sun_dir.dot(up);
    let night = 1.0 - ((e + 0.2) / 0.35).clamp(0.0, 1.0);
    let night = night * night * (3.0 - 2.0 * night);
    let mix = |d: u32, n: u32| Vec4::from_array(lin(d)).lerp(Vec4::from_array(lin(n)), night);
    let horizon = mix(0xBFE3EE, 0x232F63);
    let zenith = mix(0x4A9BE0, 0x0A0F2E);
    // By night the light is hidden: Bevy then does not extract it, so there is no light and no shadow pass.
    bench.day = e > 0.001;
    if let Ok((mut tf, mut visibility)) = sun.single_mut() {
        *tf = Transform::default().looking_to(-sun_dir, Vec3::Z);
        let wanted = if bench.day { Visibility::Inherited } else { Visibility::Hidden };
        visibility.set_if_neq(wanted);
        for mut v in &mut pad {
            v.set_if_neq(wanted);
        }
    }
    ambient.brightness = 300.0 + (150.0 - 300.0) * night;
    if let Ok((cam_tf, mut fog)) = cam.single_mut() {
        fog.color = Color::LinearRgba(LinearRgba::from_vec4(horizon));
        if let Ok((mut tf, handle)) = sky.single_mut() {
            tf.translation = cam_tf.translation;
            if let Some(mut m) = sky_mats.get_mut(&handle.0) {
                m.horizon = horizon;
                m.zenith = zenith;
                m.up = up.extend(0.0);
            }
        }
    }
}

/// Resident set size of this process in MB: mach task_info on Apple, /proc/self/statm on Android/Linux.
/// (sysinfo 0.39 returned 0 for the own process on macOS 26, so it is read directly.)
fn read_rss_mb() -> f64 {
    #[cfg(target_vendor = "apple")]
    {
        #[allow(deprecated)]
        unsafe {
            let mut info: libc::mach_task_basic_info = std::mem::zeroed();
            let mut count = (std::mem::size_of::<libc::mach_task_basic_info>() / std::mem::size_of::<libc::natural_t>())
                as libc::mach_msg_type_number_t;
            let kr = libc::task_info(
                libc::mach_task_self(),
                libc::MACH_TASK_BASIC_INFO,
                &mut info as *mut _ as libc::task_info_t,
                &mut count,
            );
            if kr == 0 { info.resident_size as f64 / (1024.0 * 1024.0) } else { 0.0 }
        }
    }
    #[cfg(not(target_vendor = "apple"))]
    {
        let statm = std::fs::read_to_string("/proc/self/statm").unwrap_or_default();
        let pages: f64 = statm.split_whitespace().nth(1).and_then(|v| v.parse().ok()).unwrap_or(0.0);
        let page = unsafe { libc::sysconf(libc::_SC_PAGESIZE) } as f64;
        pages * page / (1024.0 * 1024.0)
    }
}

fn hud(
    time: Res<Time<Real>>,
    mut bench: ResMut<Bench>,
    mut text: Query<&mut Text, With<Hud>>,
    mut state: Local<Option<HudState>>,
) {
    let st = state.get_or_insert_with(HudState::default);
    st.timer += time.delta_secs();
    st.frames += 1;
    if st.timer < 0.25 {
        return;
    }
    let mb = read_rss_mb();
    bench.mem_peak_mb = bench.mem_peak_mb.max(mb);
    let fps = st.frames as f32 / st.timer;
    if let Ok(mut t) = text.single_mut() {
        t.0 = format!("fps {:.0} | {:.2} ms | {:.0} MB", fps, 1000.0 / fps, mb);
    }
    st.timer = 0.0;
    st.frames = 0;
}

/// Debug aid: `SHOTS=5,25 SHOT_DIR=/tmp` saves window screenshots at those bench seconds.
fn shots(mut commands: Commands, bench: Res<Bench>, off: Res<Offscreen>, mut next: Local<usize>) {
    let Ok(list) = std::env::var("SHOTS") else { return };
    let times: Vec<f32> = list.split(',').filter_map(|v| v.trim().parse().ok()).collect();
    if bench.minute == 1 && *next < times.len() && bench.t >= times[*next] {
        let dir = std::env::var("SHOT_DIR").unwrap_or_else(|_| ".".into());
        let path = format!("{dir}/bevy_t{:02}.png", times[*next] as u32);
        let shot = match &off.0 {
            Some(img) => Screenshot::image(img.clone()),
            None => Screenshot::primary_window(),
        };
        commands.spawn(shot).observe(save_to_disk(path));
        *next += 1;
    }
}

/// Nearest-rank percentiles, the same rule as the Godot port.
fn stats(ms: &[f32]) -> String {
    let mut s = ms.to_vec();
    s.sort_by(f32::total_cmp);
    let p = |q: f64| {
        let rank = (q * s.len() as f64).ceil() as usize;
        s.get(rank.clamp(1, s.len().max(1)) - 1).copied().unwrap_or(0.0)
    };
    format!("{{\"p50\":{:.3},\"p95\":{:.3},\"p99\":{:.3},\"max\":{:.3}}}", p(0.5), p(0.95), p(0.99), p(1.0))
}

fn json_str(s: &str) -> String {
    let clean: String = s.chars().map(|c| if c.is_control() { ' ' } else { c }).collect();
    format!("\"{}\"", clean.replace('\\', "\\\\").replace('"', "\\\""))
}

fn result_json(b: &Bench, chunks: &Chunks, shared: &Shared) -> String {
    let s = shared.0.lock().unwrap();
    let terrain: usize = chunks.tris.values().sum();
    let flowers = 2000 * b.flower_tris;
    let n = b.dig_ms.len();
    let avg = |sum: f64| sum / n.max(1) as f64;
    let present = study::PRESENT_MODE.lock().unwrap().clone().unwrap_or("PresentMode Mailbox requested and available".into());
    let notes = format!(
        "Bevy default features. V-sync: asked for off. {present}. Material: Bevy's PBR with roughness 1, metallic 0, \
         reflectance 0 (its diffuse term is Burley, not Lambert). Meshing on AsyncComputeTaskPool, density grid on ComputeTaskPool. \
         Shadow box: one cascade fitted to the camera view up to 50 m, not a fixed 50 m box; Hardware2x2 filter. \
         Frustum culling per entity is on (Bevy default), {}. Pipelined rendering is on (Bevy default). \
         triangles = terrain + 2,000 flowers, at the end of the minute. world_build_ms = meshing only. \
         Opaque pass, most at once: {} multi-draw sets, {} batchable bins, {} unbatchable. {} re-meshed chunks in this minute's digs. \
         App suspended {} times.{}",
        if cfg!(feature = "allflowers") { "but not for the flowers" } else { "flowers included" },
        s.opaque_phase.0, s.opaque_phase.1, s.opaque_phase.2, b.dig_chunks, b.suspends,
        if cfg!(feature = "gles") && SHADOWS {
            " By day one more, empty 2048 x 2048 shadow pass runs: wgpu's GL backend needs a second layer in the shadow map."
        } else {
            ""
        }
    );
    format!(
        "{{\"engine\":\"bevy\",\"version\":\"{BEVY_VERSION}\",\"variant\":\"{api}-{}\",\"build\":\"release\",\"api\":\"{api}\",\
         \"minute\":{},\"frames\":{},\"seconds\":{:.2},\"size\":[{},{}],\"all\":{},\"day\":{},\"night\":{},\"dig\":{},\
         \"dig_latency\":{{\"avg_ms\":{:.3},\"max_ms\":{:.3},\"avg_frames\":{:.3},\"n\":{n}}},\
         \"triangles\":{},\"triangles_world\":{terrain},\"triangles_flowers\":{flowers},\"triangles_keeper\":{},\
         \"world_build_ms\":{:.1},\"density_ms\":{:.1},\"chunks_meshed\":{},\"shadows\":{SHADOWS},\"mem_mb_peak\":{:.1},\
         \"renderer\":{},\"notes\":{}}}",
        if SHADOWS { "shadows" } else { "noshadows" },
        b.minute,
        b.all_ms.len(),
        b.all_ms.iter().map(|v| *v as f64).sum::<f64>() / 1000.0,
        s.size.0,
        s.size.1,
        stats(&b.all_ms),
        stats(&b.day_ms),
        stats(&b.night_ms),
        stats(&b.dig_window_ms),
        avg(b.dig_ms.iter().sum()),
        b.dig_ms.iter().cloned().fold(0.0, f64::max),
        avg(b.dig_frames.iter().sum::<u64>() as f64),
        terrain + flowers,
        b.keeper_tris,
        b.world_mesh_ms.unwrap_or(-1.0),
        b.grid_ms,
        b.chunks_meshed,
        b.mem_peak_mb,
        json_str(&s.renderer),
        json_str(&notes),
        api = s.api,
    )
}

#[bevy_main]
pub fn main() {
    run();
}

#[cfg(test)]
mod tests {
    #[test]
    fn flower_has_160_triangles() {
        assert_eq!(super::mesh_triangles(&super::flower_mesh()), 160);
    }

    #[test]
    fn percentiles_are_nearest_rank() {
        let v: Vec<f32> = (1..=100).map(|x| x as f32).collect();
        assert_eq!(super::stats(&v), r#"{"p50":50.000,"p95":95.000,"p99":99.000,"max":100.000}"#);
        assert_eq!(super::stats(&[]), r#"{"p50":0.000,"p95":0.000,"p99":0.000,"max":0.000}"#);
    }

    #[test]
    fn rss_is_readable() {
        let mb = super::read_rss_mb();
        println!("rss {mb} MB");
        assert!(mb > 1.0);
    }
}
