// Round-2 desktop check in the installed Google Chrome (headed, real GPU), 1280x720, vsync as Chrome has it.
// usage: node tools/run_v2.mjs <distDir> <outPrefix> [shots]
//   timing run (default): waits for the minute-1 STUDY_RESULT parts, joins them, writes <outPrefix>.json. Nothing else runs.
//   "shots": a separate run that takes screenshots at STUDY_T 6, 28, 50 (<outPrefix>-t6.png ...); writes no timings.
import http from 'node:http';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { chromium } from 'playwright';

const dist = path.resolve(process.argv[2]);
const outPrefix = path.resolve(process.argv[3]);
const shots = process.argv[4] === 'shots';
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };
const server = http.createServer(async (req, res) => {
  const p = path.join(dist, decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/\/$/, '/index.html'));
  try { const b = await readFile(p); res.writeHead(200, { 'Content-Type': types[path.extname(p)] || 'application/octet-stream' }); res.end(b); }
  catch { res.writeHead(404); res.end(); }
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const browser = await chromium.launch({ channel: 'chrome', headless: false, args: ['--enable-precise-memory-info'] });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
const parts = [];
let total = 0, resolveDone;
const done = new Promise((r) => { resolveDone = r; });
const timeout = setTimeout(() => { console.log('TIMEOUT'); resolveDone(); }, 150000);
page.on('console', async (m) => {
  const t = m.text();
  if (!t.startsWith('STUDY_') && !t.startsWith('FIRST') && !t.startsWith('DENSITY')) return;
  if (t.length > 900) console.log('LINE TOO LONG', t.length);
  const mt = /^STUDY_T (\d+)/.exec(t);
  if (mt && shots) { await page.screenshot({ path: `${outPrefix}-t${mt[1]}.png` }); if (mt[1] === '50') resolveDone(); }
  const mr = /^STUDY_RESULT (\d+) (\d+)\/(\d+) (.*)$/.exec(t);
  if (mr && mr[1] === '1' && !shots) { parts[Number(mr[2]) - 1] = mr[4]; total = Number(mr[3]); if (parts.filter(Boolean).length === total) resolveDone(); }
  if (!t.startsWith('STUDY_RESULT')) console.log('[page]', t);
});
page.on('pageerror', (e) => console.log('[pageerror]', e.message));
await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);
await done;
clearTimeout(timeout);
if (!shots && total) {
  const r = JSON.parse(parts.join(''));
  r.platform = 'macos-chrome'; r.chrome = browser.version();
  await writeFile(`${outPrefix}.json`, JSON.stringify(r, null, 2) + '\n');
  console.log(JSON.stringify(r, null, 2));
}
await browser.close(); server.close();
