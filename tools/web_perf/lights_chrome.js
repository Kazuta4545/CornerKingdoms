// Dusk B-lights web check: open the lights_web web export in headless Chrome
// (software WebGL through SwiftShader) and print its WEBPERF line.
// usage: node lights_chrome.js <url> [out png]
// (Playwright comes from the main CornerKingdoms repo's node_modules, read-only:
// the same way the light probe ran, ck-qa/logs/dusk-probe/chrome.js.)
const { chromium } = require('C:/Users/jamie/Documents/Projects for Deepseek/CornerKingdoms/node_modules/playwright');
(async () => {
  const url = process.argv[2];
  const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await (await browser.newContext({ viewport: { width: 512, height: 512 } })).newPage();
  const errors = [];
  let got = null;
  page.on('console', m => {
    const t = m.text();
    if (t.startsWith('WEBPERF ')) { console.log(t); got = JSON.parse(t.slice(8)); }
    if (m.type() === 'error') errors.push(t);
  });
  page.on('pageerror', e => errors.push('pageerror: ' + e));
  page.goto(url);
  const t0 = Date.now();
  while (!got && Date.now() - t0 < 1500000) await page.waitForTimeout(1000);
  const renderer = await page.evaluate(() => { const c = document.createElement('canvas'); const g = c.getContext('webgl2'); if (!g) return 'no webgl2'; const d = g.getExtension('WEBGL_debug_renderer_info'); return d ? g.getParameter(d.UNMASKED_RENDERER_WEBGL) : g.getParameter(g.RENDERER); });
  // the budget: Simple at most 1.6x the no-lights row
  let ratio = null;
  if (got && got.rows) {
    const off = got.rows.find(r => r.row === 'off');
    const sim = got.rows.find(r => r.row === 'simple');
    if (off && sim && off.gap_mean > 0) ratio = +(sim.gap_mean / off.gap_mean).toFixed(3);
  }
  console.log('CHROME ' + JSON.stringify({ renderer, secs: Math.round((Date.now() - t0) / 1000), got: !!got, ratio,
    pass: ratio !== null && ratio <= 1.6, errors: errors.slice(0, 10) }));
  if (process.argv[3]) await page.screenshot({ path: process.argv[3] });
  await browser.close();
})();
