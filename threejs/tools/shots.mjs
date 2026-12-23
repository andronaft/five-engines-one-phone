// Screenshots of the production build at chosen bench times (for the article), Chrome, 1280x720, vsync on.
// usage: node tools/shots.mjs 5 15 28 45
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { chromium } from 'playwright';
const here = path.dirname(new URL(import.meta.url).pathname), dist = path.resolve(here, '../dist');
const server = http.createServer(async (req, res) => {
  const p = path.join(dist, new URL(req.url, 'http://x').pathname.replace(/\/$/, '/index.html'));
  try { const b = await readFile(p); res.writeHead(200, { 'Content-Type': p.endsWith('.js') ? 'text/javascript' : 'text/html' }); res.end(b); }
  catch { res.writeHead(404); res.end(); }
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const browser = await chromium.launch({ channel: 'chrome', headless: false });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);
const t0 = Date.now();
for (const s of process.argv.slice(2).map(Number)) {
  await page.waitForTimeout(Math.max(0, s * 1000 - (Date.now() - t0)));
  await page.screenshot({ path: path.resolve(here, `../out/shot-t${s}.png`) });
}
await browser.close(); server.close();
