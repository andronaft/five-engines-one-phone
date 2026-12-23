"""Writes assets/flower.gltf: exactly the mesh of godot/flowers.gd at scale 1.0 (160 flat-shaded triangles:
stem 60, 2 leaves 12, centre 16, 6 petals 72). texcoord0.x marks the part for the shader:
0 = green (stem, leaves), 0.5 = yellow centre, 1 = petal (instance tint).
Godot's front face is clockwise, glTF's is counter-clockwise, so every triangle (a, b, d) is written as (a, d, b);
its normal is Godot's: (d - a) x (b - a).
Run: python3 tools/gen_flower.py (from defold/)."""
import base64, json, math, struct

TAU = 2 * math.pi
STEM_H = 0.4
P, N, U = [], [], []

def add(a, b): return tuple(x + y for x, y in zip(a, b))
def sub(a, b): return tuple(x - y for x, y in zip(a, b))
def mul(a, s): return tuple(x * s for x in a)

def tri(a, b, d, u):
    w, v = sub(d, a), sub(b, a)
    n = (w[1] * v[2] - w[2] * v[1], w[2] * v[0] - w[0] * v[2], w[0] * v[1] - w[1] * v[0])
    l = math.sqrt(sum(c * c for c in n))
    n = mul(n, 1 / l) if l > 0 else (0.0, 0.0, 0.0)
    for p in (a, d, b):
        P.append(p); N.append(n); U.append((u, 0.0))

# stem: 6 sides, 5 segments (60 triangles)
SIDES, SEGS, SR = 6, 5, 0.018
for s in range(SEGS):
    y0, y1 = STEM_H * s / SEGS, STEM_H * (s + 1) / SEGS
    for k in range(SIDES):
        a0, a1 = TAU * k / SIDES, TAU * (k + 1) / SIDES
        p00, p01 = (math.cos(a0) * SR, y0, math.sin(a0) * SR), (math.cos(a1) * SR, y0, math.sin(a1) * SR)
        p10, p11 = (math.cos(a0) * SR, y1, math.sin(a0) * SR), (math.cos(a1) * SR, y1, math.sin(a1) * SR)
        tri(p00, p10, p11, 0.0)
        tri(p00, p11, p01, 0.0)
# 2 leaves, 6 triangles each
for l in range(2):
    ang = math.pi * l + 0.6
    d = (math.cos(ang), 0, math.sin(ang)); side = (-d[2], 0, d[0]); base = (0, 0.12, 0)
    def at(along, across, up): return add(add(add(base, mul(d, along)), mul(side, across)), (0, up, 0))
    pts = [base, at(0.05, 0.025, 0.02), at(0.1, 0.03, 0.05), at(0.16, 0, 0.08), at(0.1, -0.03, 0.05), at(0.05, -0.025, 0.02)]
    mid = at(0.08, 0, 0.04)
    for k in range(6):
        tri(mid, pts[k], pts[(k + 1) % 6], 0.0)
# centre: an 8-sided bicone (16 triangles)
top, bot = (0, STEM_H + 0.03, 0), (0, STEM_H - 0.02, 0)
for k in range(8):
    a0, a1 = TAU * k / 8, TAU * (k + 1) / 8
    p0 = (math.cos(a0) * 0.035, STEM_H + 0.005, math.sin(a0) * 0.035)
    p1 = (math.cos(a1) * 0.035, STEM_H + 0.005, math.sin(a1) * 0.035)
    tri(top, p1, p0, 0.5)
    tri(bot, p0, p1, 0.5)
# 6 petals, each a fan of 12 triangles
for p in range(6):
    ang = TAU * p / 6
    d = (math.cos(ang), 0, math.sin(ang)); side = (-d[2], 0, d[0])
    root = add((0, STEM_H, 0), mul(d, 0.02))
    rim = []
    for k in range(13):
        t = k / 12
        along = 0.13 * math.sin(t * math.pi)
        rim.append(add(add(add(root, mul(d, along)), mul(side, 0.04 * math.cos(t * math.pi))), (0, 0.3 * along, 0)))
    for k in range(12):
        tri(root, rim[k], rim[k + 1], 1.0)

n = len(P)
assert n == 160 * 3, n
pb = b"".join(struct.pack("<3f", *p) for p in P)
nb = b"".join(struct.pack("<3f", *p) for p in N)
ub = b"".join(struct.pack("<2f", *p) for p in U)
ib = b"".join(struct.pack("<H", i) for i in range(n))
data = pb + nb + ub + ib
F = [struct.unpack("<3f", struct.pack("<3f", *p)) for p in P]
mins = [min(p[i] for p in F) for i in range(3)]; maxs = [max(p[i] for p in F) for i in range(3)]
o1, o2, o3 = len(pb), len(pb) + len(nb), len(pb) + len(nb) + len(ub)
g = {
    "asset": {"version": "2.0", "generator": "engine-study-3d tools/gen_flower.py"},
    "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "flower"}],
    "materials": [{"name": "flower"}],
    "meshes": [{"name": "flower", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
    "buffers": [{"byteLength": len(data), "uri": "data:application/octet-stream;base64," + base64.b64encode(data).decode()}],
    "bufferViews": [
        {"buffer": 0, "byteOffset": 0, "byteLength": len(pb), "target": 34962},
        {"buffer": 0, "byteOffset": o1, "byteLength": len(nb), "target": 34962},
        {"buffer": 0, "byteOffset": o2, "byteLength": len(ub), "target": 34962},
        {"buffer": 0, "byteOffset": o3, "byteLength": len(ib), "target": 34963},
    ],
    "accessors": [
        {"bufferView": 0, "componentType": 5126, "count": n, "type": "VEC3", "min": mins, "max": maxs},
        {"bufferView": 1, "componentType": 5126, "count": n, "type": "VEC3"},
        {"bufferView": 2, "componentType": 5126, "count": n, "type": "VEC2"},
        {"bufferView": 3, "componentType": 5123, "count": n, "type": "SCALAR"},
    ],
}
json.dump(g, open("assets/flower.gltf", "w"))
print("flower: %d vertices, %d triangles, height %.4f m" % (n, n // 3, maxs[1]))
