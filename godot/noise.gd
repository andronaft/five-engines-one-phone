# The shared noise from common/noise.md (hash, value noise, fbm, density).
# GDScript ints are 64-bit and floats are doubles, so the port follows noise_ref.py step by step.
class_name PlanetNoise
extends RefCounted


static func i32(x: int) -> int:
	x &= 0xFFFFFFFF
	return x - 0x100000000 if (x & 0x80000000) != 0 else x


static func hash3(ix: int, iy: int, iz: int, seed: int) -> float:
	var h := i32(i32(ix * 374761393) + i32(iy * 668265263))
	h = i32(h + i32(iz * 2147483647))
	h = i32(h + i32(seed * 144665))
	h = i32((h ^ (h >> 13)) * 1274126177)
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


static func fade(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


static func value_noise(x: float, y: float, z: float, seed: int) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var iz := floori(z)
	var fx := fade(x - ix)
	var fy := fade(y - iy)
	var fz := fade(z - iz)
	var c000 := hash3(ix, iy, iz, seed)
	var c100 := hash3(ix + 1, iy, iz, seed)
	var c010 := hash3(ix, iy + 1, iz, seed)
	var c110 := hash3(ix + 1, iy + 1, iz, seed)
	var c001 := hash3(ix, iy, iz + 1, seed)
	var c101 := hash3(ix + 1, iy, iz + 1, seed)
	var c011 := hash3(ix, iy + 1, iz + 1, seed)
	var c111 := hash3(ix + 1, iy + 1, iz + 1, seed)
	var x00 := c000 + (c100 - c000) * fx
	var x10 := c010 + (c110 - c010) * fx
	var x01 := c001 + (c101 - c001) * fx
	var x11 := c011 + (c111 - c011) * fx
	var y0 := x00 + (x10 - x00) * fy
	var y1 := x01 + (x11 - x01) * fy
	return 2.0 * (y0 + (y1 - y0) * fz) - 1.0


static func fbm(x: float, y: float, z: float) -> float:
	return (value_noise(x, y, z, 1) + 0.5 * value_noise(2.0 * x, 2.0 * y, 2.0 * z, 2)) / 1.5


static func density(x: float, y: float, z: float) -> float:
	return (50.0 - sqrt(x * x + y * y + z * z)) + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08)


static func print_vectors() -> void:
	print("VECTOR hash(0,0,0,1) = %.9f" % hash3(0, 0, 0, 1))
	print("VECTOR hash(1,2,3,1) = %.9f" % hash3(1, 2, 3, 1))
	print("VECTOR hash(-5,7,-11,7) = %.9f" % hash3(-5, 7, -11, 7))
	print("VECTOR fbm(10.5,20.25,-3.75) = %.9f" % fbm(10.5, 20.25, -3.75))
	print("VECTOR density(0,50,0) = %.9f" % density(0, 50, 0))
	print("VECTOR density(12,-30,25) = %.9f" % density(12, -30, 25))
