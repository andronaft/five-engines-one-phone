-- run from defold/: luajit tools/bench_world.lua  (meshing speed and counts without the engine)
package.path = "./?.lua;" .. package.path
local world = require("main.world")
local clock = os.clock
local t0 = clock()
local ev = world.fill_density()
local t1 = clock()
local out = world.new_mesh_out()
local chunks, verts = 0, 0
for id = 1, 512 do
	local cx, cy, cz = world.chunk_coords(id)
	local nv = world.mesh_chunk(cx, cy, cz, out)
	if nv > 0 then chunks = chunks + 1; verts = verts + nv end
end
local t2 = clock()
print(string.format("density %.0f ms (noise at %d points), mesh %.0f ms, chunks %d, triangles %d", (t1 - t0) * 1000, ev, (t2 - t1) * 1000, chunks, verts / 3))
-- digs
local tot, mx, nch = 0, 0, 0
for d = 0, 59 do
	local f = d / 59
	local ta = clock()
	local list = world.dig(0, 50 - 30 * f, 12 * f)
	for _, id in ipairs(list) do local cx, cy, cz = world.chunk_coords(id); world.mesh_chunk(cx, cy, cz, out) end
	local dt = clock() - ta
	tot = tot + dt; if dt > mx then mx = dt end; nch = nch + #list
end
print(string.format("dig+remesh avg %.1f ms max %.1f ms, chunks per dig %.1f", tot / 60 * 1000, mx * 1000, nch / 60))
