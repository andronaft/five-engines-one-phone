"""Reference implementation of common/noise.md (prints the test vectors)."""
import math

def i32(x):
    x &= 0xFFFFFFFF
    return x - 0x100000000 if x & 0x80000000 else x

def hash3(ix, iy, iz, seed):
    h = i32(i32(ix * 374761393) + i32(iy * 668265263))
    h = i32(h + i32(iz * 2147483647))
    h = i32(h + i32(seed * 144665))
    h = i32((h ^ (h >> 13)) * 1274126177)
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF) / 16777216.0

def fade(t):
    return t * t * (3 - 2 * t)

def value_noise(x, y, z, seed):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = fade(x - ix), fade(y - iy), fade(z - iz)
    def c(a, b, d):
        return hash3(ix + a, iy + b, iz + d, seed)
    x00 = c(0, 0, 0) + (c(1, 0, 0) - c(0, 0, 0)) * fx
    x10 = c(0, 1, 0) + (c(1, 1, 0) - c(0, 1, 0)) * fx
    x01 = c(0, 0, 1) + (c(1, 0, 1) - c(0, 0, 1)) * fx
    x11 = c(0, 1, 1) + (c(1, 1, 1) - c(0, 1, 1)) * fx
    y0 = x00 + (x10 - x00) * fy
    y1 = x01 + (x11 - x01) * fy
    return 2 * (y0 + (y1 - y0) * fz) - 1

def fbm(x, y, z):
    return (value_noise(x, y, z, 1) + 0.5 * value_noise(2 * x, 2 * y, 2 * z, 2)) / 1.5

def density(x, y, z):
    return (50 - math.sqrt(x * x + y * y + z * z)) + 2.5 * fbm(x * 0.08, y * 0.08, z * 0.08)

if __name__ == "__main__":
    print("hash(0,0,0,1) = %.9f" % hash3(0, 0, 0, 1))
    print("hash(1,2,3,1) = %.9f" % hash3(1, 2, 3, 1))
    print("hash(-5,7,-11,7) = %.9f" % hash3(-5, 7, -11, 7))
    print("fbm(10.5,20.25,-3.75) = %.9f" % fbm(10.5, 20.25, -3.75))
    print("density(0,50,0) = %.9f" % density(0, 50, 0))
    print("density(12,-30,25) = %.9f" % density(12, -30, 25))
