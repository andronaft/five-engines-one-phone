-- The voxel planet: density grid, surface nets meshing, digging. Pure Lua (LuaJIT), no engine calls,
-- so it also runs in plain luajit (tools/bench_world.lua).
local noise = require("main.noise")
local sqrt, floor, max, min, abs = math.sqrt, math.floor, math.max, math.min, math.abs

local M = {}

local N = 128          -- points per axis
local HALF = 64        -- grid index i = coordinate i - 64
local CS = 16          -- points per chunk axis
local NC = N / CS      -- 8 chunks per axis
local SY, SZ = N, N * N
M.N, M.CS, M.NC = N, CS, NC

local D = {}           -- density, 1-based flat: 1 + i + N*j + N*N*k
M.D = D

-- Fill the grid. Noise is only evaluated where |r - 50| <= 5: |2.5*fbm| <= 2.5, so outside that shell the
-- sign is already decided, and every edge the surface crosses has both ends inside the shell (edges are 1 m),
-- so no mesh vertex changes. Points outside the shell keep 50 - r (without the noise term).
function M.fill_density()
	local evaluated = 0
	local fbm = noise.fbm_cached
	for k = 0, N - 1 do
		local z = k - HALF
		for j = 0, N - 1 do
			local y = j - HALF
			local base = 1 + N * j + SZ * k
			for i = 0, N - 1 do
				local x = i - HALF
				local r = sqrt(x * x + y * y + z * z)
				local d = 50 - r
				if d <= 5 and d >= -5 then
					d = d + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08)
					evaluated = evaluated + 1
				end
				D[base + i] = d
			end
		end
	end
	return evaluated
end

-- trilinear density at a world point (outside the grid = air)
local function sample(x, y, z)
	local gx, gy, gz = x + HALF, y + HALF, z + HALF
	if gx < 0 or gy < 0 or gz < 0 or gx >= N - 1 or gy >= N - 1 or gz >= N - 1 then return -1 end
	local i, j, k = floor(gx), floor(gy), floor(gz)
	local fx, fy, fz = gx - i, gy - j, gz - k
	local b = 1 + i + N * j + SZ * k
	local c000, c100 = D[b], D[b + 1]
	local c010, c110 = D[b + SY], D[b + SY + 1]
	local c001, c101 = D[b + SZ], D[b + SZ + 1]
	local c011, c111 = D[b + SZ + SY], D[b + SZ + SY + 1]
	local x00 = c000 + (c100 - c000) * fx
	local x10 = c010 + (c110 - c010) * fx
	local x01 = c001 + (c101 - c001) * fx
	local x11 = c011 + (c111 - c011) * fx
	local y0 = x00 + (x10 - x00) * fy
	local y1 = x01 + (x11 - x01) * fy
	return y0 + (y1 - y0) * fz
end
M.sample = sample

-- march from radius 58 inwards along dir in 0.1 m steps until the density is solid; returns the radius
function M.surface_radius(dx, dy, dz)
	local r = 58
	while r > 0 do
		if sample(dx * r, dy * r, dz * r) > 0 then return r end
		r = r - 0.1
	end
	return 0
end

-- the 12 cell edges as pairs of corner offsets (corner c = ox + 2*oy + 4*oz)
local EDGES = { {0,1},{2,3},{4,5},{6,7}, {0,2},{1,3},{4,6},{5,7}, {0,4},{1,5},{2,6},{3,7} }
local COFF = {}
for c = 0, 7 do COFF[c] = { c % 2, floor(c / 2) % 2, floor(c / 4) } end

-- surface nets vertex of cell (i,j,k) (cell spans points i..i+1); returns x,y,z or nil
local cd = {}
local function cell_vertex(i, j, k)
	local b = 1 + i + N * j + SZ * k
	cd[0] = D[b]; cd[1] = D[b + 1]; cd[2] = D[b + SY]; cd[3] = D[b + SY + 1]
	cd[4] = D[b + SZ]; cd[5] = D[b + SZ + 1]; cd[6] = D[b + SZ + SY]; cd[7] = D[b + SZ + SY + 1]
	local sx, sy, sz, n = 0, 0, 0, 0
	for e = 1, 12 do
		local ed = EDGES[e]
		local a, c = ed[1], ed[2]
		local da, dc = cd[a], cd[c]
		if (da > 0) ~= (dc > 0) then
			local t = da / (da - dc)
			local oa, oc = COFF[a], COFF[c]
			sx = sx + oa[1] + (oc[1] - oa[1]) * t
			sy = sy + oa[2] + (oc[2] - oa[2]) * t
			sz = sz + oa[3] + (oc[3] - oa[3]) * t
			n = n + 1
		end
	end
	if n == 0 then return nil end
	return i - HALF + sx / n, j - HALF + sy / n, k - HALF + sz / n
end

-- colours by radius, sRGB hex -> linear
local function linear(...)
	local c = { ... }
	for i = 1, 3 do local v = c[i] / 255; c[i] = v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
	return c
end
local GRASS, SOIL, STONE = linear(0x6F, 0xAE, 0x4E), linear(0x8A, 0x5A, 0x3C), linear(0x6E, 0x76, 0x84)

-- Mesh one chunk into flat arrays: pos (x,y,z...), nrm, col (r,g,b...). Returns vertex count and the AABB.
-- Edges are owned by their lower point; a chunk owns points cx*16 .. cx*16+15.
-- out = { pos = {}, nrm = {}, col = {} } is reused between calls.
function M.mesh_chunk(cx, cy, cz, out)
	local pos, nrm, col = out.pos, out.nrm, out.col
	local cache = out.cache
	for key in pairs(cache) do cache[key] = nil end
	local nv = 0
	local minx, miny, minz, maxx, maxy, maxz = 1e9, 1e9, 1e9, -1e9, -1e9, -1e9
	local vx, vy, vz = out.vx, out.vy, out.vz -- 4 quad corners

	local function getv(i, j, k)
		local key = 1 + i + N * j + SZ * k
		local c = cache[key]
		if c == nil then
			local x, y, z = cell_vertex(i, j, k)
			if x then c = { x, y, z } else c = false end
			cache[key] = c
		end
		return c
	end

	local function emit(x, y, z, nx, ny, nz)
		local o = nv * 3
		pos[o + 1] = x; pos[o + 2] = y; pos[o + 3] = z
		nrm[o + 1] = nx; nrm[o + 2] = ny; nrm[o + 3] = nz
		local r = sqrt(x * x + y * y + z * z)
		local cc = r > 49 and GRASS or (r >= 45 and SOIL or STONE)
		col[o + 1] = cc[1]; col[o + 2] = cc[2]; col[o + 3] = cc[3]
		nv = nv + 1
		if x < minx then minx = x end; if x > maxx then maxx = x end
		if y < miny then miny = y end; if y > maxy then maxy = y end
		if z < minz then minz = z end; if z > maxz then maxz = z end
	end

	local function tri(a, b, c)
		local ax, ay, az = vx[a], vy[a], vz[a]
		local ux, uy, uz = vx[b] - ax, vy[b] - ay, vz[b] - az
		local wx, wy, wz = vx[c] - ax, vy[c] - ay, vz[c] - az
		local nx, ny, nz = uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx
		local l = sqrt(nx * nx + ny * ny + nz * nz)
		-- a dig centre on a grid point sets some densities to exactly 0, and neighbouring cells then share one vertex:
		-- such zero-area triangles are kept (they draw nothing), so the count is the same as in the other ports
		if l < 1e-12 then nx, ny, nz = 0, 0, 0 else nx, ny, nz = nx / l, ny / l, nz / l end
		emit(ax, ay, az, nx, ny, nz)
		emit(vx[b], vy[b], vz[b], nx, ny, nz)
		emit(vx[c], vy[c], vz[c], nx, ny, nz)
	end

	-- Both windings split the quad along the same diagonal (corner 1 - corner 3), as the other ports do. Round 1 turned
	-- the corner list round instead (4, 3, 2, 1), which split half of the quads along the other diagonal.
	local i0, j0, k0 = cx * CS, cy * CS, cz * CS
	for k = k0, k0 + CS - 1 do
		for j = j0, j0 + CS - 1 do
			for i = i0, i0 + CS - 1 do
				local b = 1 + i + N * j + SZ * k
				local d0 = D[b]
				local s0 = d0 > 0
				-- axis x: cells vary in (y, z)
				if i < N - 1 and j >= 1 and k >= 1 and j <= N - 2 and k <= N - 2 then
					if s0 ~= (D[b + 1] > 0) then
						local c1, c2, c3, c4 = getv(i, j - 1, k - 1), getv(i, j, k - 1), getv(i, j, k), getv(i, j - 1, k)
						if c1 and c2 and c3 and c4 then
							if s0 then
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c2[1], c2[2], c2[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c4[1], c4[2], c4[3]
							else
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c4[1], c4[2], c4[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c2[1], c2[2], c2[3]
							end
							tri(1, 2, 3); tri(1, 3, 4)
						end
					end
				end
				-- axis y: cells vary in (z, x)
				if j < N - 1 and k >= 1 and i >= 1 and k <= N - 2 and i <= N - 2 then
					if s0 ~= (D[b + SY] > 0) then
						local c1, c2, c3, c4 = getv(i - 1, j, k - 1), getv(i - 1, j, k), getv(i, j, k), getv(i, j, k - 1)
						if c1 and c2 and c3 and c4 then
							if s0 then
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c2[1], c2[2], c2[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c4[1], c4[2], c4[3]
							else
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c4[1], c4[2], c4[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c2[1], c2[2], c2[3]
							end
							tri(1, 2, 3); tri(1, 3, 4)
						end
					end
				end
				-- axis z: cells vary in (x, y)
				if k < N - 1 and i >= 1 and j >= 1 and i <= N - 2 and j <= N - 2 then
					if s0 ~= (D[b + SZ] > 0) then
						local c1, c2, c3, c4 = getv(i - 1, j - 1, k), getv(i, j - 1, k), getv(i, j, k), getv(i - 1, j, k)
						if c1 and c2 and c3 and c4 then
							if s0 then
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c2[1], c2[2], c2[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c4[1], c4[2], c4[3]
							else
								vx[1], vy[1], vz[1] = c1[1], c1[2], c1[3]; vx[2], vy[2], vz[2] = c4[1], c4[2], c4[3]
								vx[3], vy[3], vz[3] = c3[1], c3[2], c3[3]; vx[4], vy[4], vz[4] = c2[1], c2[2], c2[3]
							end
							tri(1, 2, 3); tri(1, 3, 4)
						end
					end
				end
			end
		end
	end
	return nv, minx, miny, minz, maxx, maxy, maxz
end

function M.new_mesh_out()
	return { pos = {}, nrm = {}, col = {}, cache = {}, vx = {}, vy = {}, vz = {} }
end

-- Carve a sphere of radius 2 at c: density = min(density, |q - c| - 2) for points within 3 m.
-- Returns the list of chunk ids (1-based: 1 + cx + 8*cy + 64*cz) to re-mesh.
-- A changed point changes the vertices of cells around it and the quads of edges next to those cells,
-- so chunks are taken over the changed box grown by 2 points.
function M.dig(cx, cy, cz)
	local i0 = max(0, floor(cx - 3) + HALF); local i1 = min(N - 1, floor(cx + 3) + 1 + HALF)
	local j0 = max(0, floor(cy - 3) + HALF); local j1 = min(N - 1, floor(cy + 3) + 1 + HALF)
	local k0 = max(0, floor(cz - 3) + HALF); local k1 = min(N - 1, floor(cz + 3) + 1 + HALF)
	for k = k0, k1 do
		local z = k - HALF - cz
		for j = j0, j1 do
			local y = j - HALF - cy
			for i = i0, i1 do
				local x = i - HALF - cx
				local dist = sqrt(x * x + y * y + z * z)
				if dist <= 3 then
					local b = 1 + i + N * j + SZ * k
					local v = dist - 2
					if v < D[b] then D[b] = v end
				end
			end
		end
	end
	local list = {}
	local a0, a1 = floor(max(0, i0 - 2) / CS), floor(min(N - 1, i1 + 2) / CS)
	local b0, b1 = floor(max(0, j0 - 2) / CS), floor(min(N - 1, j1 + 2) / CS)
	local c0, c1 = floor(max(0, k0 - 2) / CS), floor(min(N - 1, k1 + 2) / CS)
	for z = c0, c1 do for y = b0, b1 do for x = a0, a1 do
		list[#list + 1] = 1 + x + NC * y + NC * NC * z
	end end end
	return list
end

function M.chunk_coords(id)
	local n = id - 1
	return n % NC, floor(n / NC) % NC, floor(n / (NC * NC))
end

return M
