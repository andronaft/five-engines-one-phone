-- run: luajit tools/test_noise.lua (from defold/); compares with common/vectors.txt
package.path = "./?.lua;" .. package.path
local noise = require("main.noise")
local ok, r = noise.self_test()
for _, v in ipairs(r) do print(string.format("%-24s got %.9f expected %.9f diff %.2e", v[1], v[2], v[3], math.abs(v[2] - v[3]))) end
-- extra: wide random check against big inputs
print(ok and "NOISE OK" or "NOISE MISMATCH")
os.exit(ok and 0 or 1)
