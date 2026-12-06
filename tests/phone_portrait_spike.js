// Step 1 spike (portrait phone layout): does the web build switch its canvas
// between 256 x 256 and 256 x N at runtime when the page turns?
// Playwright Chromium, iPhone 13 preset (390 x 664 page, dpr 3, touch).
// Upright -> sideways -> upright -> sideways -> upright, a screenshot after each,
// the canvas size and every "phone_canvas:" console line printed, every console
// error listed. tests/phone_portrait_spike.py reads the shots back.
//   node tests/phone_portrait_spike.js <port> <shot dir>
const { chromium, devices } = require('playwright');
const fs = require('fs');
const path = require('path');
const [port, dir] = [+process.argv[2], process.argv[3]];
fs.mkdirSync(dir, { recursive: true });

(async () => {
  const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader'] });
  const ctx = await b.newContext({ ...devices['iPhone 13'] });
  const p = await ctx.newPage();
  const logs = [];
  p.on('console', (m) => logs.push([m.type(), m.text()]));
  p.on('pageerror', (e) => logs.push(['pageerror', e.message]));
  await p.goto(`http://127.0.0.1:${port}/index.html`);
  await p.waitForTimeout(8000);

  const info = () => p.evaluate(() => {
    const c = document.querySelector('canvas');
    const r = c.getBoundingClientRect();
    return { dpr: window.devicePixelRatio, inner: [innerWidth, innerHeight],
      canvas_px: [c.width, c.height], css: [r.width, r.height], touch: navigator.maxTouchPoints };
  });
  const steps = [
    ['1_upright', 390, 664], ['2_sideways', 844, 340], ['3_upright', 390, 664],
    ['4_sideways', 844, 340], ['5_upright', 390, 664],
  ];
  const out = [];
  for (const [name, w, h] of steps) {
    if (name !== '1_upright') {
      await p.setViewportSize({ width: w, height: h });
      await p.waitForTimeout(2500);
    }
    const file = path.join(dir, name + '.png');
    await p.screenshot({ path: file });
    const i = await info();
    out.push({ name, file, ...i });
    console.log(name, JSON.stringify(i));
  }
  console.log('--- game console lines (phone_canvas) ---');
  for (const [t, m] of logs) if (m.includes('phone_canvas')) console.log(t, m);
  const errs = logs.filter(([t]) => t === 'error' || t === 'pageerror');
  console.log('--- console errors:', errs.length, '---');
  for (const [t, m] of errs) console.log(t, m);
  fs.writeFileSync(path.join(dir, 'result.json'), JSON.stringify({ out, errors: errs, logs }, null, 1));
  await b.close();
  process.exit(errs.length ? 1 : 0);
})();
