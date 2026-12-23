// Checks src/noise.ts against common/vectors.txt (run: node tools/check_vectors.ts).
import { readFileSync } from 'node:fs';
import { hash3, fbm, density } from '../src/noise.ts';

const ours: Record<string, number> = {
  'hash(0,0,0,1)': hash3(0, 0, 0, 1),
  'hash(1,2,3,1)': hash3(1, 2, 3, 1),
  'hash(-5,7,-11,7)': hash3(-5, 7, -11, 7),
  'fbm(10.5,20.25,-3.75)': fbm(10.5, 20.25, -3.75),
  'density(0,50,0)': density(0, 50, 0),
  'density(12,-30,25)': density(12, -30, 25),
};
const lines = readFileSync(new URL('../../common/vectors.txt', import.meta.url), 'utf8').trim().split('\n');
let fail = 0;
for (const line of lines) {
  const [k, v] = line.split(' = ');
  const d = Math.abs(ours[k] - Number(v));
  const ok = d <= 1e-6;
  if (!ok) fail++;
  console.log(`${ok ? 'OK  ' : 'FAIL'} ${k}: ref ${v}, ours ${ours[k].toFixed(9)}, |diff| ${d.toExponential(2)}`);
}
process.exit(fail ? 1 : 0);
