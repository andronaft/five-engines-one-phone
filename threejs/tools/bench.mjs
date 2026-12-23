// Desktop bench: serves dist/ (with COOP/COEP), opens it in the installed Google Chrome (headed, real GPU)
// through Playwright, waits for the 60 s in-page bench, samples the RSS of Chrome's process tree, writes JSON.
// usage: node tools/bench.mjs <out.json> [vsync|novsync]
import http from 'node:http';
import { readFile, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { chromium } from 'playwright';

const out = process.argv[2];
const mode = process.argv[3] || 'novsync';
const dist = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../dist');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };
const server = http.createServer(async (req, res) => {
  const p = path.join(dist, decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/\/$/, '/index.html'));
  try {
    const body = await readFile(p);
    res.writeHead(200, { 'Content-Type': types[path.extname(p)] || 'application/octet-stream',
      'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' });
    res.end(body);
  } catch { res.writeHead(404); res.end(); }
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const url = `http://127.0.0.1:${server.address().port}/index.html`;

const args = ['--enable-blink-features=ForceEagerMeasureMemory', '--enable-precise-memory-info'];
if (mode === 'novsync') args.push('--disable-gpu-vsync', '--disable-frame-rate-limit');
const tLaunch = Date.now();
const bserver = await chromium.launchServer({ channel: 'chrome', headless: false, args });
const rootPid = bserver.process()?.pid;
const browser = await chromium.connect(bserver.wsEndpoint());
const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });

function treeRssMB() {
  if (!rootPid) return NaN;
  const rows = execFileSync('ps', ['-A', '-o', 'pid=,ppid=,rss=']).toString().trim().split('\n').map((l) => l.trim().split(/\s+/).map(Number));
  const kids = new Map();
  for (const [pid, ppid] of rows) { if (!kids.has(ppid)) kids.set(ppid, []); kids.get(ppid).push(pid); }
  const rss = new Map(rows.map(([pid, , r]) => [pid, r]));
  let total = 0; const stack = [rootPid];
  while (stack.length) { const p = stack.pop(); total += rss.get(p) || 0; stack.push(...(kids.get(p) || [])); }
  return total / 1024;
}

let firstFrameWall = 0;
const log = [];
page.on('console', (m) => {
  const t = m.text();
  if (t.startsWith('FIRST_FRAME') && !firstFrameWall) firstFrameWall = Date.now();
  if (!t.startsWith('BENCH_RESULT')) { log.push(t); console.log('[page]', t); }
});
page.on('pageerror', (e) => console.log('[pageerror]', e.message));
const tGoto = Date.now();
await page.goto(url);
let rssPeak = 0, rssEnd = 0;
const sampler = setInterval(() => { const r = treeRssMB(); rssEnd = r; if (r > rssPeak) rssPeak = r; }, 500);
await page.waitForFunction(() => window.__BENCH, null, { timeout: 120000, polling: 500 });
clearInterval(sampler);
rssEnd = treeRssMB(); rssPeak = Math.max(rssPeak, rssEnd);
const r = await page.evaluate(() => window.__BENCH);
const framesList = await page.evaluate(() => window.__FRAMES);
const uasm = await page.evaluate(async () => {
  if (!crossOriginIsolated || !performance.measureUserAgentSpecificMemory) return null;
  const m = await Promise.race([performance.measureUserAgentSpecificMemory(), new Promise((res) => setTimeout(() => res(null), 20000))]);
  return m ? m.bytes / 1048576 : null;
});
await page.screenshot({ path: path.resolve(path.dirname(new URL(import.meta.url).pathname), `../out/screenshot-macos-chrome${mode === 'vsync' ? '-vsync' : ''}.png`) });
const chromeVer = browser.version();
await browser.close();
await bserver.close();
server.close();

const hw = (k) => { try { return execFileSync('sysctl', ['-n', k]).toString().trim(); } catch { return '?'; } };
r.platform = 'macos-chrome';
r.device = `${hw('hw.model')} ${hw('machdep.cpu.brand_string')}, ${Math.round(Number(hw('hw.memsize')) / 2 ** 30)} GB, macOS ${execFileSync('sw_vers', ['-productVersion']).toString().trim()}, Chrome ${chromeVer}`;
r.vsync = mode === 'vsync' ? 'on (requestAnimationFrame follows the display)' : 'off: --disable-gpu-vsync --disable-frame-rate-limit';
r.mem_mb_js_heap = r.mem_mb;
r.mem_mb = { peak: +rssPeak.toFixed(1), end: +rssEnd.toFixed(1), source: 'RSS sum of the whole Chrome process tree (browser, GPU, renderer, utility), sampled every 0.5 s' };
r.mem_mb_uasm_end = uasm === null ? null : +uasm.toFixed(1);
r.startup_ms_wall = { launch_to_first_frame: firstFrameWall - tLaunch, goto_to_first_frame: firstFrameWall - tGoto };
r.notes = [
  'startup_ms = performance.now() after the first render() call returns (from the navigation start of the page, not browser launch); startup_ms_wall has the browser-launch and page-load figures.',
  'frame_ms = deltas between requestAnimationFrame timestamps.',
  mode === 'vsync' ? 'rAF is locked to the display refresh in this run.' : 'Chrome was started with --disable-gpu-vsync --disable-frame-rate-limit, so rAF is not held to the display.',
  'draw_calls = max per-frame renderer.info.render.calls after warm-up, including the shadow-map pass.',
  'Meshing and density generation run in Web Workers (typed arrays transferred).',
  'mem_mb_js_heap is performance.memory (JS heap only); mem_mb_uasm_end is performance.measureUserAgentSpecificMemory() at the end.',
].join(' ');
await writeFile(out, JSON.stringify(r, null, 2) + '\n');
const framesOut = path.resolve(path.dirname(new URL(import.meta.url).pathname), `../out/frames-macos-chrome${mode === 'vsync' ? '-vsync' : ''}.json`);
await import('node:fs').then((fs) => fs.mkdirSync(path.dirname(framesOut), { recursive: true }));
await writeFile(framesOut, JSON.stringify(framesList) + '\n');
console.log(JSON.stringify(r, null, 2));
