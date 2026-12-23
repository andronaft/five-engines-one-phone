-- Port of common/noise.md (the reference is common/noise_ref.py).
-- LuaJIT numbers are doubles: a 32-bit wrapped multiply of two large ints would lose bits above 2^53,
-- so the second multiply is split into 16-bit halves.
local bit = require("bit")
local band, bxor, arshift, rshift, lshift, tobit = bit.band, bit.bxor, bit.arshift, bit.rshift, bit.lshift, bit.tobit
local floor = math.floor

local M = {}

local function mul32(a, b)
	-- (a * b) mod 2^32 as a signed int; a, b signed 32-bit
	local alo = band(a, 0xffff)
	local ahi = rshift(a, 16) -- logical: the high 16 bits as 0..65535
	return tobit(alo * b + lshift(tobit(ahi * b), 16))
end

-- the first products stay below 2^51 for |ix|, |iy|, |iz| < 2^20, where tobit wraps exactly
local function hash(ix, iy, iz, seed)
	local h = tobit(tobit(ix * 374761393) + tobit(iy * 668265263))
	h = tobit(h + tobit(iz * 2147483647))
	h = tobit(h + tobit(seed * 144665))
	h = mul32(bxor(h, arshift(h, 13)), 1274126177)
	h = bxor(h, arshift(h, 16))
	return band(h, 0xFFFFFF) / 16777216.0
end
M.hash = hash

local function fade(t) return t * t * (3 - 2 * t) end

local function value_noise(x, y, z, seed)
	local ix, iy, iz = floor(x), floor(y), floor(z)
	local fx, fy, fz = fade(x - ix), fade(y - iy), fade(z - iz)
	local c000 = hash(ix, iy, iz, seed)
	local c100 = hash(ix + 1, iy, iz, seed)
	local c010 = hash(ix, iy + 1, iz, seed)
	local c110 = hash(ix + 1, iy + 1, iz, seed)
	local c001 = hash(ix, iy, iz + 1, seed)
	local c101 = hash(ix + 1, iy, iz + 1, seed)
	local c011 = hash(ix, iy + 1, iz + 1, seed)
	local c111 = hash(ix + 1, iy + 1, iz + 1, seed)
	local x00 = c000 + (c100 - c000) * fx
	local x10 = c010 + (c110 - c010) * fx
	local x01 = c001 + (c101 - c001) * fx
	local x11 = c011 + (c111 - c011) * fx
	local y0 = x00 + (x10 - x00) * fy
	local y1 = x01 + (x11 - x01) * fy
	return 2 * (y0 + (y1 - y0) * fz) - 1
end
M.value_noise = value_noise

local function fbm(x, y, z)
	return (value_noise(x, y, z, 1) + 0.5 * value_noise(2 * x, 2 * y, 2 * z, 2)) / 1.5
end
M.fbm = fbm

function M.density(x, y, z)
	return (50 - math.sqrt(x * x + y * y + z * z)) + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08)
end

-- Cached lattice hash. Defold replaces LuaJIT's built-in `bit` library with its own C module, so every bit.*
-- call is a plain C call that the JIT cannot compile (measured: 2M bit.bxor = 40 ms in the engine vs 0.8 ms in
-- stock LuaJIT; 2M hash() = 470 ms vs 3.8 ms). The planet only touches a few thousand lattice corners, so
-- each corner is hashed once and kept in a table. Same values, exactly.
local caches = {}
local function hash_c(ix, iy, iz, seed)
	local c = caches[seed]
	if not c then c = {}; caches[seed] = c end
	local key = (ix + 1024) + 2048 * (iy + 1024) + 4194304 * (iz + 1024)
	local v = c[key]
	if v == nil then v = hash(ix, iy, iz, seed); c[key] = v end
	return v
end

local function value_noise_c(x, y, z, seed)
	local ix, iy, iz = floor(x), floor(y), floor(z)
	local fx, fy, fz = fade(x - ix), fade(y - iy), fade(z - iz)
	local c000 = hash_c(ix, iy, iz, seed)
	local c100 = hash_c(ix + 1, iy, iz, seed)
	local c010 = hash_c(ix, iy + 1, iz, seed)
	local c110 = hash_c(ix + 1, iy + 1, iz, seed)
	local c001 = hash_c(ix, iy, iz + 1, seed)
	local c101 = hash_c(ix + 1, iy, iz + 1, seed)
	local c011 = hash_c(ix, iy + 1, iz + 1, seed)
	local c111 = hash_c(ix + 1, iy + 1, iz + 1, seed)
	local x00 = c000 + (c100 - c000) * fx
	local x10 = c010 + (c110 - c010) * fx
	local x01 = c001 + (c101 - c001) * fx
	local x11 = c011 + (c111 - c011) * fx
	local y0 = x00 + (x10 - x00) * fy
	local y1 = x01 + (x11 - x01) * fy
	return 2 * (y0 + (y1 - y0) * fz) - 1
end

-- fbm through the lattice cache (for |coordinates| < 1024)
function M.fbm_cached(x, y, z)
	return (value_noise_c(x, y, z, 1) + 0.5 * value_noise_c(2 * x, 2 * y, 2 * z, 2)) / 1.5
end

-- returns a list of {name, got, expected} for common/vectors.txt
function M.self_test()
	local r = {
		{ "hash(0,0,0,1)", hash(0, 0, 0, 1), 0.694157004 },
		{ "hash(1,2,3,1)", hash(1, 2, 3, 1), 0.543899357 },
		{ "hash(-5,7,-11,7)", hash(-5, 7, -11, 7), 0.110685527 },
		{ "fbm(10.5,20.25,-3.75)", fbm(10.5, 20.25, -3.75), -0.176155150 },
		{ "density(0,50,0)", M.density(0, 50, 0), 1.932211717 },
		{ "density(12,-30,25)", M.density(12, -30, 25), 8.849573033 },
		{ "fbm_cached(10.5,20.25,-3.75)", M.fbm_cached(10.5, 20.25, -3.75), -0.176155150 },
	}
	local ok = true
	for _, v in ipairs(r) do
		if math.abs(v[2] - v[3]) > 1e-6 then ok = false end
	end
	return ok, r
end

return M
