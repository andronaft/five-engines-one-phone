// 2,000 flowers: one shared mesh, one InstancedMesh draw call, sway in the vertex shader.
// SPEC_V2: the mesh is the one of godot/flowers.gd at scale 1.0, built the same way: stem (6 sides x 5 segments = 60
// triangles), 2 leaves (6 each = 12), a bicone centre (16), 6 petals (12 each = 72): 160 triangles, unshared vertices,
// flat normals. Heights in metres as modelled (stem 0.4 m).
import * as THREE from 'three';
import { hash3 } from './noise';
import type { World } from './world';

const TAU = Math.PI * 2;
const STEM_H = 0.4;
// The Godot port's tint list (flowers.gd TINTS) and part colours.
const TINTS = [0xf2c14e, 0xe86a92, 0x9b7be0, 0xf5f1e8];
const GREEN = new THREE.Color(0x3e7d3a), YELLOW = new THREE.Color(0xf7d154), WHITE = new THREE.Color(1, 1, 1);

export function flowerGeometry(): THREE.BufferGeometry {
  const pos: number[] = [], nrm: number[] = [], col: number[] = [], mask: number[] = [];
  const V = (x: number, y: number, z: number) => new THREE.Vector3(x, y, z);
  const e1 = new THREE.Vector3(), e2 = new THREE.Vector3(), n = new THREE.Vector3();
  // Same call shape as Godot's _tri. Godot treats clockwise as front and takes n = (c - a) x (b - a); three.js wants
  // counter-clockwise, so the vertices are written as a, c, b and the normal stays the same.
  const tri = (a: THREE.Vector3, b: THREE.Vector3, c: THREE.Vector3, color: THREE.Color, tint: number) => {
    e1.subVectors(c, a); e2.subVectors(b, a); n.crossVectors(e1, e2).normalize();
    for (const p of [a, c, b]) {
      pos.push(p.x, p.y, p.z); nrm.push(n.x, n.y, n.z); col.push(color.r, color.g, color.b); mask.push(tint);
    }
  };
  // Stem
  const sides = 6, segs = 5, sr = 0.018;
  for (let s = 0; s < segs; s++) {
    const y0 = (STEM_H * s) / segs, y1 = (STEM_H * (s + 1)) / segs;
    for (let k = 0; k < sides; k++) {
      const a0 = (TAU * k) / sides, a1 = (TAU * (k + 1)) / sides;
      const p00 = V(Math.cos(a0) * sr, y0, Math.sin(a0) * sr), p01 = V(Math.cos(a1) * sr, y0, Math.sin(a1) * sr);
      const p10 = V(Math.cos(a0) * sr, y1, Math.sin(a0) * sr), p11 = V(Math.cos(a1) * sr, y1, Math.sin(a1) * sr);
      tri(p00, p10, p11, GREEN, 0);
      tri(p00, p11, p01, GREEN, 0);
    }
  }
  // Leaves
  for (let l = 0; l < 2; l++) {
    const ang = Math.PI * l + 0.6;
    const dir = V(Math.cos(ang), 0, Math.sin(ang)), side = V(-dir.z, 0, dir.x), base = V(0, 0.12, 0);
    const at = (d: number, sd: number, y: number) => base.clone().addScaledVector(dir, d).addScaledVector(side, sd).add(V(0, y, 0));
    const pts = [base, at(0.05, 0.025, 0.02), at(0.1, 0.03, 0.05), at(0.16, 0, 0.08), at(0.1, -0.03, 0.05), at(0.05, -0.025, 0.02)];
    const mid = at(0.08, 0, 0.04);
    for (let k = 0; k < 6; k++) tri(mid, pts[k], pts[(k + 1) % 6], GREEN, 0);
  }
  // Centre: an 8-sided bicone
  const top = V(0, STEM_H + 0.03, 0), bot = V(0, STEM_H - 0.02, 0);
  for (let k = 0; k < 8; k++) {
    const a0 = (TAU * k) / 8, a1 = (TAU * (k + 1)) / 8;
    const p0 = V(Math.cos(a0) * 0.035, STEM_H + 0.005, Math.sin(a0) * 0.035);
    const p1 = V(Math.cos(a1) * 0.035, STEM_H + 0.005, Math.sin(a1) * 0.035);
    tri(top, p1, p0, YELLOW, 0);
    tri(bot, p0, p1, YELLOW, 0);
  }
  // Petals: a fan of 12 triangles each, tinted per instance
  for (let p = 0; p < 6; p++) {
    const ang = (TAU * p) / 6;
    const dir = V(Math.cos(ang), 0, Math.sin(ang)), side = V(-dir.z, 0, dir.x);
    const root = V(0, STEM_H, 0).addScaledVector(dir, 0.02);
    const rim: THREE.Vector3[] = [];
    for (let k = 0; k < 13; k++) {
      const t = k / 12, along = 0.13 * Math.sin(t * Math.PI);
      rim.push(root.clone().addScaledVector(dir, along).addScaledVector(side, 0.04 * Math.cos(t * Math.PI)).add(V(0, 0.3 * along, 0)));
    }
    for (let k = 0; k < 12; k++) tri(root, rim[k], rim[k + 1], WHITE, 1);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nrm, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.setAttribute('aTintMask', new THREE.Float32BufferAttribute(mask, 1));
  return g;
}

// A ray from the origin as in flowers.gd: march outward from r = 40 in 0.1 m steps until the density turns to air.
function surfaceRadius(world: World, d: THREE.Vector3): number {
  let r = 40;
  let prev = world.sample(d.x * r, d.y * r, d.z * r);
  while (r < 60) {
    const r2 = r + 0.1;
    const v = world.sample(d.x * r2, d.y * r2, d.z * r2);
    if (v <= 0) return r + (0.1 * prev) / (prev - v);
    prev = v; r = r2;
  }
  return 50;
}

export function makeFlowers(world: World, count: number, uTime: { value: number }, culled = false) {
  const geo = flowerGeometry();
  const tint = new Float32Array(count * 3), phase = new Float32Array(count);
  const mat = new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide });
  mat.onBeforeCompile = (s) => {
    s.uniforms.uTime = uTime;
    s.vertexShader = s.vertexShader
      .replace('#include <common>', '#include <common>\nuniform float uTime;\nattribute float aTintMask;\nattribute vec3 aTint;\nattribute float aPhase;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed.x += 0.05 * transformed.y * sin(uTime * 2.0 + aPhase);')
      .replace('#include <color_vertex>', '#include <color_vertex>\nvColor.rgb = mix(vColor.rgb, aTint, aTintMask);');
  };
  const mesh = new THREE.InstancedMesh(geo, mat, count);
  const m = new THREE.Matrix4(), up = new THREE.Vector3(), side = new THREE.Vector3(), fwd = new THREE.Vector3(), c = new THREE.Color();
  for (let i = 0; i < count; i++) {
    const u = hash3(i, 0, 0, 7), v = hash3(i, 1, 0, 7);
    const z = 2 * u - 1, a = TAU * v, s = Math.sqrt(1 - z * z);
    up.set(s * Math.cos(a), z, s * Math.sin(a));
    const r = surfaceRadius(world, up);
    // Godot: Basis(side, up, fwd), side = up x (0,0,1) (or x (1,0,0) near the pole), fwd = side x up
    if (Math.abs(up.z) < 0.9) side.crossVectors(up, new THREE.Vector3(0, 0, 1)); else side.crossVectors(up, new THREE.Vector3(1, 0, 0));
    side.normalize();
    fwd.crossVectors(side, up);
    m.makeBasis(side, up, fwd).setPosition(up.x * r, up.y * r, up.z * r);
    mesh.setMatrixAt(i, m);
    c.setHex(TINTS[Math.floor(hash3(i, 2, 0, 7) * 4)]);
    tint[i * 3] = c.r; tint[i * 3 + 1] = c.g; tint[i * 3 + 2] = c.b;
    phase[i] = hash3(i, 3, 0, 7) * TAU;
  }
  geo.setAttribute('aTint', new THREE.InstancedBufferAttribute(tint, 3));
  geo.setAttribute('aPhase', new THREE.InstancedBufferAttribute(phase, 1));
  mesh.receiveShadow = true;
  mesh.castShadow = false; // flowers receive only (SPEC_V2)
  mesh.frustumCulled = false;
  const trisPerFlower = geo.getAttribute('position').count / 3;
  if (!culled) return { mesh, trisPerFlower };

  // Round 3c: one InstancedMesh per patch of ground, so that three.js skips the patches out of view.
  const lists = new Map<number, number[]>(), p = new THREE.Vector3();
  for (let i = 0; i < count; i++) {
    mesh.getMatrixAt(i, m);
    const k = patch(p.setFromMatrixPosition(m));
    if (!lists.has(k)) lists.set(k, []);
    lists.get(k)!.push(i);
  }
  const group = new THREE.Group();
  for (const list of lists.values()) {
    const g = new THREE.BufferGeometry();
    for (const name of ['position', 'normal', 'color', 'aTintMask']) g.setAttribute(name, geo.getAttribute(name));
    g.setAttribute('aTint', new THREE.InstancedBufferAttribute(new Float32Array(list.flatMap((i) => [tint[i * 3], tint[i * 3 + 1], tint[i * 3 + 2]])), 3));
    g.setAttribute('aPhase', new THREE.InstancedBufferAttribute(new Float32Array(list.map((i) => phase[i])), 1));
    const part = new THREE.InstancedMesh(g, mat, list.length);
    list.forEach((i, k) => { mesh.getMatrixAt(i, m); part.setMatrixAt(k, m); });
    part.computeBoundingSphere();
    part.boundingSphere!.radius += 0.1; // the sway moves the vertices in the shader
    part.receiveShadow = true;
    part.castShadow = false;
    group.add(part);
  }
  return { mesh: group, trisPerFlower };
}

// 96 patches: the six faces of a cube around the planet, 4 x 4 on each (as godot/flowers.gd _patch).
function patch(v: THREE.Vector3): number {
  const p = [v.x, v.y, v.z], a = p.map(Math.abs);
  const axis = a[0] >= a[1] && a[0] >= a[2] ? 0 : a[1] >= a[2] ? 1 : 2;
  const t = (k: number) => Math.min(3, Math.max(0, Math.floor((p[(axis + k) % 3] / a[axis] + 1) * 2)));
  return ((axis * 2 + (p[axis] < 0 ? 1 : 0)) * 4 + t(1)) * 4 + t(2);
}
