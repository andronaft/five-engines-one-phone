// Runs the web build (WebGL2, the engine's OpenGL ES code path) in headless Chrome and saves pictures at the STUDY_T marks.
// usage: node tools/shots.mjs <shadows|noshadows> [seconds to run] [more seconds to shoot, e.g. 14,44]   (after ./build_v2.sh web)
// -> out/v2/shots/<variant>_t<second>.png and out/v2/shots/<variant>.log. Uses playwright-core from ../threejs.
import { createRequire } from 'module';
import http from 'http'; import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
const here = path.dirname(fileURLToPath(import.meta.url));
const { chromium } = createRequire(path.join(here, '../../threejs/package.json'))('playwright-core');
const variant = process.argv[2] ?? 'shadows', seconds = Number(process.argv[3] ?? 63);
const root = path.join(here, `../out/v2/web-${variant}/LanternDefold`), out = path.join(here, '../out/v2/shots');
fs.mkdirSync(out, { recursive: true });
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json' };
const server = http.createServer((q, r) => {
  const f = path.join(root, decodeURIComponent(q.url.split('?')[0]).replace(/\/$/, '/index.html'));
  if (!f.startsWith(root) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { 'content-type': types[path.extname(f)] ?? 'application/octet-stream' }); fs.createReadStream(f).pipe(r);
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.on('listening', ok));
const browser = await chromium.launch({ channel: 'chrome', headless: true, args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const log = fs.createWriteStream(path.join(out, `${variant}.log`));
page.on('pageerror', (e) => log.write(`PAGEERROR ${e}\n`));
const extra = (process.argv[4] ?? '').split(',').filter(Boolean);
let shots = Promise.resolve();
const shoot = (t) => { shots = shots.then(() => page.screenshot({ path: path.join(out, `${variant}_t${t}.png`) })); };
page.on('console', (m) => {
  const s = m.text(); log.write(s + '\n');
  if (/^STUDY_|ERROR|WARNING/.test(s)) console.log(s.slice(0, 1000));
  const t = /^STUDY_T (\d+)/.exec(s);
  if (t) shoot(t[1]);
  if (/^STUDY_WORLD_READY/.test(s)) for (const e of extra) setTimeout(() => shoot(e), e * 1000);
});
await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);
await page.waitForTimeout(seconds * 1000);
await shots; await browser.close(); server.close(); log.end();
