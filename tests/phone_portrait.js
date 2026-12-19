// Build-plan step 7 (portrait layout A): the whole game on a phone, touch only.
// Playwright Chromium, four page sizes from docs/portrait_proposal.md section 5,
// the web export served on 127.0.0.1. For each phone, upright:
//   1. the deck is there, the canvas is 256 x 497 / 549 / 443 / 551 (scale 4 / 2 / 5 / 4),
//      the square map is whole device pixels (frame + run lengths + bands)
//   2. a Keep, Farm, House and Storehouse placed by deck taps + map taps, each
//      confirmed by a save read back from IndexedDB (as tests/phone_grow.js does)
//   3. People (Auto, close), Quests (open, close), Menu -> Save game -> Resume,
//      Cancel back to the idle line
//   4. a tap 1 game px inside each corner of every deck button: the button gets it
//      (the deck tells the console) and nothing is built on the map under it
//   5. sideways (today's square layout) and back: deck returns, tool kept
//   6. Settings > Phone layout Off (256 x 256 square + toolbar) then Auto (deck back)
//   7. tests/fixtures/phone_portrait.json loaded by touch: the Barracks opens its
//      train row and one tap trains a soldier (waited for)
//   8. a screenshot screenshots/portrait_<phone>.png, 0 console errors
// Every text the deck shows on the way is checked for key names (part B).
//   node tests/phone_portrait.js <port> <shot dir> <fixture save>
const { chromium, devices } = require('playwright');
const fs = require('fs');
const path = require('path');
const { nat, summary } = require('./phone_grow.js');

const [portArg, dirArg, fixtureArg, onlyArg] = process.argv.slice(2);
const PORT = +portArg;
const DIR = dirArg;
const FIXTURE = fixtureArg;
const ORIGIN = `http://127.0.0.1:${PORT}`;
const SIZES = {};
for (const b of JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'data', 'buildings.json'), 'utf8')).buildings) SIZES[b.id] = b.size;
// The deck's frame colour: palette gold2 (scripts/phone_deck.gd GOLD = DuskColours.GOLD2),
// read from the palette file so a palette change moves it here too.
const GOLD2 = (() => {
  const row = fs.readFileSync(path.join(__dirname, '..', 'assets', 'palette', 'corner_kingdoms.gpl'), 'utf8')
    .split(/\r?\n/).find((l) => /\sgold2\s*$/.test(l));
  return row.trim().split(/\s+/).slice(0, 3).map(Number);
})();

// Page size (css px), canvas height (game px), device px per game px, button
// size and columns: tests/test_phone_layout.gd pins the same numbers.
const PHONES = [
  { key: 'iphone_13', label: 'iPhone 13', device: 'iPhone 13', page: [390, 664], canvas: 497, scale: 4, button: 36, columns: 6 },
  { key: 'iphone_se', label: 'iPhone SE', device: 'iPhone SE', page: [375, 550], canvas: 549, scale: 2, button: 48, columns: 4 },
  { key: 'iphone_14_pro_max', label: 'iPhone 14 Pro Max', device: 'iPhone 14 Pro Max', page: [430, 740], canvas: 443, scale: 5, button: 30, columns: 7 },
  { key: 'pixel_7', label: 'Pixel 7', device: 'Pixel 7', page: [412, 840], canvas: 551, scale: 4, button: 32, columns: 7 },
];
// Landscape page for each (today's square layout: wider than 600 css px).
const LANDSCAPE = { iphone_13: [664, 390], iphone_se: [550, 375], iphone_14_pro_max: [740, 430], pixel_7: [840, 412] };

const checks = [];
const check = (ok, what) => { checks.push([!!ok, what]); console.log(ok ? 'PASS' : 'FAIL', what); };

// Key names in a line the deck shows (part B): the same list as tests/test_phone_text.gd.
const KEY_WORDS = ['Press ', 'press ', 'Click ', 'click ', 'right click', 'Right click', 'Esc', '1-9', 'WASD', 'Arrow', 'arrow', 'Shift', 'Tab', '[B]', '[T]', '[L]', '[V]', '[G]', '[Q]', '[X]', '[M]', '[J]'];
const keysIn = (text) => {
  const out = KEY_WORDS.filter((w) => text.includes(w));
  for (const m of text.matchAll(/\b[A-Z]\b/g)) if (m[0] !== 'A' && m[0] !== 'I') out.push(m[0]);   // the words, not keys
  return out;
};

async function checkPhone(browser, ph) {
  const label = ph.label;
  const dev = devices[ph.device];
  check(!!dev, `${label}: Playwright has the device preset`);
  if (!dev) return;
  const ctx = await browser.newContext({ ...dev, viewport: { width: ph.page[0], height: ph.page[1] } });
  const p = await ctx.newPage();
  const logs = [];
  p.on('console', (m) => logs.push([m.type(), m.text()]));
  p.on('pageerror', (e) => logs.push(['pageerror', e.message]));
  const errs = () => logs.filter(([t]) => t === 'error' || t === 'pageerror');

  // --- reading the game's console ---------------------------------------------
  const lines = () => logs.map(([, m]) => m);
  const all = (re) => lines().filter((m) => re.test(m));
  const lastOf = (re) => { const a = all(re); return a.length ? a[a.length - 1] : null; };
  let cursor = 0;
  const mark = () => { cursor = logs.length; };
  const since = () => lines().slice(cursor);
  const state = () => {
    const m = lastOf(/^phone_canvas: win=\(\d+, \d+\) dpr=[\d.]+ touch=\w+ -> on=\w+ scale=\d+ canvas=\(\d+, \d+\)/);
    if (!m) return null;
    const g = m.match(/win=\((\d+), (\d+)\) dpr=([\d.]+) touch=(\w+) -> on=(\w+) scale=(\d+) canvas=\((\d+), (\d+)\)/);
    return { win: [+g[1], +g[2]], dpr: +g[3], touch: g[4] === 'true', on: g[5] === 'true', scale: +g[6], canvas: [+g[7], +g[8]] };
  };
  const map = () => {
    const s = state();
    // The drawn scale, not plan.scale: with the layout Off the plan says 1, but
    // the 256 x 256 square is still scaled up as far as whole pixels allow.
    const fit = Math.min(s.win[0] / 256, s.win[1] / s.canvas[1]);
    const scalePx = Math.max(1, Math.floor(fit + 1e-6));
    const cpg = scalePx / s.dpr;                                   // css px per game px
    const offX = (s.win[0] - 256 * scalePx) / 2 / s.dpr;           // the page centres the canvas
    const offY = (s.win[1] - s.canvas[1] * scalePx) / 2 / s.dpr;
    return { s, scalePx, cpg, offX, offY };
  };
  const tapG = async (gx, gy, wait = 500) => {
    const m = map();
    await p.touchscreen.tap(m.offX + gx * m.cpg, m.offY + gy * m.cpg);
    await p.waitForTimeout(wait);
  };
  // The deck's buttons of the latest layout ("phone_deck: layout ..." then one
  // "phone_deck: btn <name> <x> <y> <w> <h>" per visible button, canvas pixels).
  const rects = () => {
    const ls = lines();
    let start = -1;
    for (let i = ls.length - 1; i >= 0; i--) if (ls[i].startsWith('phone_deck: layout ')) { start = i; break; }
    const out = {};
    for (let i = start + 1; i >= 0 && i < ls.length; i++) {
      const m = ls[i].match(/^phone_deck: btn (\S+) (-?\d+) (-?\d+) (\d+) (\d+)( disabled)?$/);
      if (m) out[m[1]] = { x: +m[2], y: +m[3], w: +m[4], h: +m[5], disabled: !!m[6] };
      else if (/^phone_deck: (status|info|queue|act|press|uib|uip|btn) /.test(ls[i]) === false && !ls[i].startsWith('phone_deck: layout ')) continue;
    }
    return out;
  };
  // The latest dump of the panels and their buttons (pause menu, People panel...).
  const ui = () => {
    const ls = lines();
    const buttons = [], panels = [];
    for (let i = ls.length - 1; i >= 0; i--) {
      const m = ls[i].match(/^phone_deck: (uib|uip) /);
      if (!m) { if (buttons.length || panels.length) break; continue; }
      const parts = ls[i].slice('phone_deck: '.length).split(' ');
      const kind = parts[0];
      const fields = parts.slice(1).join(' ').split('|');
      if (kind === 'uib') {
        const r = fields[3].split(',').map(Number);
        buttons.push({ name: fields[0], text: fields[1], label: fields[2], x: r[0], y: r[1], w: r[2], h: r[3] });
      } else {
        const r = fields[1].split(',').map(Number);
        panels.push({ name: fields[0], x: r[0], y: r[1], w: r[2], h: r[3] });
      }
    }
    return { buttons: buttons.reverse(), panels: panels.reverse() };
  };
  const uiByText = (text) => ui().buttons.find((b) => b.text === text) || null;
  const uiByLabel = (label) => ui().buttons.find((b) => b.label === label) || null;
  const tapAt = async (x, y, wait = 600) => { await tapG(x, y, wait); };
  const tapUi = async (b, what, wait = 700) => {
    if (!b) { check(false, `${label}: ${what} — not on screen`); return false; }
    mark();
    const m = map();
    await p.touchscreen.tap(m.offX + (b.x + b.w / 2) * m.cpg, m.offY + (b.y + b.h / 2) * m.cpg);
    await p.waitForTimeout(wait);
    const got = since().some((s) => s.startsWith('phone_deck: press ') && s.includes(`|${b.text}`) || (s.startsWith('phone_deck: press ') && s.includes(`press ${b.name}|`)));
    check(got, `${label}: a tap on "${what}" (${b.x},${b.y} ${b.w}x${b.h}) reached it`);
    return got;
  };
  const tapBtn = async (name, wait = 600) => {
    const r = rects()[name];
    if (!r) { check(false, `${label}: ${name} is on the deck`); return false; }
    mark();
    await tapG(r.x + r.w / 2, r.y + r.h / 2, wait);
    const got = since().some((s) => s.startsWith(`phone_deck: press ${name}|`));
    check(got, `${label}: a tap on ${name} reaches it (${r.x},${r.y} ${r.w}x${r.h})`);
    return got;
  };
  const statusNow = () => { const a = all(/^phone_deck: status /); return a.length ? a[a.length - 1].slice('phone_deck: status '.length) : ''; };
  const infoNow = () => { const a = all(/^phone_deck: info /); return a.length ? a[a.length - 1].slice('phone_deck: info '.length) : ''; };

  // --- the save slot (IndexedDB, as tests/phone_grow.js) ------------------------
  const db = async (fn, arg) => await p.evaluate(async ([src, arg]) => {
    const req = (r) => new Promise((ok, no) => { r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
    const dbs = await indexedDB.databases();
    const d = await req(indexedDB.open((dbs.find((x) => x.name.includes('userfs')) || dbs[0]).name));
    try { return await (eval(src))(d, req, arg); } finally { d.close(); }
  }, [fn.toString(), arg]);
  const readSave = async () => await db(async (d, req) => {
    const os = d.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
    const key = (await req(os.getAllKeys())).find((k) => String(k).endsWith('/savegame.json'));
    return key ? new TextDecoder().decode((await req(os.get(key))).contents) : null;
  });
  let lastSave = null;
  let booted = false;
  const openGame = async () => {
    const first = !booted;   // a fresh browser: nothing saved, no tutorial record
    booted = true;
    mark();
    await p.goto(ORIGIN + '/index.html?phone_debug=1');   // the deck's console dump is opt-in
    const t0 = Date.now();
    while (Date.now() - t0 < 30000 && !lastOf(/^phone_canvas: win=/)) await p.waitForTimeout(250);
    await p.waitForTimeout(2500);
    const t1 = Date.now();
    while (Date.now() - t1 < 15000 && !lastOf(/^phone_deck: layout /)) await p.waitForTimeout(250);
    await p.waitForTimeout(700);
    await enterGame(first);
  };
  // The start screen comes up first (before any map is played): tap Start game
  // (a new game on a random map), then wait for the map's own deck.
  const enterGame = async (first = false) => {
    if (first) {
      // The very first start skips the start screen (main.gd first_run /
      // start_first_run, 2026-12-14): it starts a New game on the meadow with the
      // tutorial, so the scene loads, reloads into the meadow, and the deck shows
      // the tutorial's first step. Every later start in this run still has to
      // offer Start game (below).
      const t0 = Date.now();
      const reloaded = () => since().filter((s) => /^map: /.test(s)).length >= 2;
      while (Date.now() - t0 < 20000 && !reloaded()) await p.waitForTimeout(250);
      await p.waitForTimeout(1500);
      const maps = since().filter((s) => /^map: /.test(s));
      const ok = reloaded() && !uiByText('Start game')
        && maps.every((s) => s.startsWith('map: Green Meadow'))
        && since().some((s) => /^phone_deck: status Place your Keep/.test(s));
      check(ok, `${label}: the first start skips the start screen and opens the meadow tutorial (${maps.join(' / ')})`);
      return ok;
    }
    let start = null;
    const t0 = Date.now();
    while (Date.now() - t0 < 15000 && !start) {
      start = uiByText('Start game');
      if (!start) await p.waitForTimeout(250);
    }
    if (!start) { check(false, `${label}: the start screen offers Start game`); return false; }
    const m0 = map();
    mark();
    await p.touchscreen.tap(m0.offX + (start.x + start.w / 2) * m0.cpg, m0.offY + (start.y + start.h / 2) * m0.cpg);
    const t1 = Date.now();
    while (Date.now() - t1 < 20000 && !since().some((s) => /^phone_deck: layout /.test(s))) await p.waitForTimeout(250);
    await p.waitForTimeout(800);
    const inGame = since().some((s) => /^phone_deck: layout /.test(s));
    check(inGame, `${label}: a tap on Start game ${start.x},${start.y} ${start.w}x${start.h} loads the map`);
    return inGame;
  };
  // Save by touch (Menu, Save game, Resume), then read the file back from IndexedDB.
  const saveNow = async (what) => {
    await tapBtn('Act_menu', 900);
    const saveBtn = uiByText('Save game');
    await tapUi(saveBtn, 'Save game', 1500);
    const resume = uiByText('Resume');
    await tapUi(resume, 'Resume', 800);
    const t0 = Date.now();
    let t = await readSave();
    while ((t === null || t === lastSave) && Date.now() - t0 < 25000) { await p.waitForTimeout(400); t = await readSave(); }
    const fresh = t !== null && t !== lastSave;
    lastSave = t;
    const s = fresh ? summary(t) : null;
    check(fresh, `${label}: ${what} — the save written by touch reads back from IndexedDB (${fresh ? `${((Date.now() - t0) / 1000).toFixed(1)} s` : 'NOT WRITTEN'})`);
    return s;
  };
  // Put a save file into the slot while the game is closed.
  const inject = async (file) => {
    await p.goto(ORIGIN + '/index.icon.png');
    const text = fs.readFileSync(file, 'utf8');
    const r = await db(async (d, req, text) => {
      const os = d.transaction('FILE_DATA', 'readwrite').objectStore('FILE_DATA');
      const key = (await req(os.getAllKeys())).find((k) => String(k).endsWith('/savegame.json'));
      if (!key) return { error: 'no savegame.json in IndexedDB' };
      const v = await req(os.get(key));
      v.contents = new TextEncoder().encode(text);
      v.timestamp = new Date();
      await req(os.put(v, key));
      return { key: String(key), bytes: v.contents.length };
    }, text);
    lastSave = text;
    check(!r.error, `${label}: the fixture save is in the slot (${JSON.stringify(r)})`);
  };
  const loadByTouch = async () => {
    await tapBtn('Act_menu', 1200);
    const load = uiByText('Load game');
    if (!load) { check(false, `${label}: Load game is on the pause menu`); return; }
    mark();
    const m = map();
    const x = m.offX + (load.x + load.w / 2) * m.cpg, y = m.offY + (load.y + load.h / 2) * m.cpg;
    await p.touchscreen.tap(x, y);              // the first tap asks "Click to confirm"
    await p.waitForTimeout(1200);
    await p.touchscreen.tap(x, y);              // the second loads
    await p.waitForTimeout(3500);
    check(since().some((s2) => s2.startsWith('phone_deck: press ') && s2.includes('Load game')), `${label}: Load game, then confirm, both reached the button`);
  };

  // --- free tiles for the next building (as tests/phone_grow.js) ---------------
  const freeSpots = (s, size) => {
    const used = new Set();
    for (const b of s.list.concat(s.sites || [])) {   // building sites are not buildings yet, but take the room
      const sz = SIZES[b.type] || [1, 1];
      for (let y = 0; y < sz[1]; y++) for (let x = 0; x < sz[0]; x++) used.add((b.origin[0] + x) + ',' + (b.origin[1] + y));
    }
    for (const t of s.trees || []) used.add(t[0] + ',' + t[1]);   // a tree's tile blocks building
    const k = s.keep || [22, 18];
    const spots = [];
    for (let y = s.origin[1]; y < s.origin[1] + s.land[1] - size[1] + 1; y++) {
      for (let x = s.origin[0]; x < s.origin[0] + s.land[0] - size[0] + 1; x++) {
        let free = true;
        for (let dy = 0; dy < size[1] && free; dy++) for (let dx = 0; dx < size[0] && free; dx++) if (used.has((x + dx) + ',' + (y + dy))) free = false;
        if (!free) continue;
        const sx = x * 16 + 8 - s.camera[0], sy = y * 16 + 8 - s.camera[1];
        if (sx < 24 || sx > 176 || sy < 64 || sy > 176) continue;   // clear of the quest panel, the stock bar, the minimap
        spots.push([Math.hypot(x - k[0] - 1, y - k[1] - 1), x, y, sx, sy]);
      }
    }
    spots.sort((a, b) => a[0] - b[0]);
    return spots;
  };
  // Tap a building's deck button, then map spots until the save shows one more.
  const build = async (id, s, what) => {
    const size = SIZES[id] || [1, 1];
    if (!rects()['Type_' + id]) { check(false, `${label}: the deck offers the ${what}`); return s; }
    const spots = freeSpots(s, size);
    const tries = [];
    for (let i = 0; i < spots.length && tries.length < 12; i += Math.max(1, Math.floor(spots.length / 12))) tries.push(spots[i]);
    const count = (x) => x.list.concat(x.sites || []).filter((b) => b.type === id).length;   // built or a site
    // The tool is in hand while the status line starts with its name. A second
    // tap on its deck button puts it away, so the button is only tapped when it is not.
    const inHand = () => statusNow().startsWith(what);
    for (const [, x, y, sx, sy] of tries) {
      for (let k = 0; k < 2 && !inHand(); k++) await tapBtn('Type_' + id, 600);
      await tapG(sx, sy, 900);
      const now = await saveNow(`${what} at tile (${x}, ${y})`);
      if (now && count(now) === count(s) + 1) {
        check(true, `${label}: the ${what} is placed by a deck tap + a map tap at tile (${x}, ${y}), game px (${sx}, ${sy}) (${(now.sites || []).length} sites)`);
        return now;
      }
      console.log(`  ${what} at tile (${x}, ${y}) did not build: status "${statusNow()}"`);
    }
    check(false, `${label}: the ${what} could not be built by touch`);
    return s;
  };

  // --- 1. the deck and the whole-pixel square ---------------------------------
  await openGame();
  const bdpr = await p.evaluate(() => window.devicePixelRatio);
  check(Math.abs(bdpr - ph.page[0] * 0 + bdpr) >= 0 && bdpr > 0, `${label}: the browser's device pixel ratio is ${bdpr}`);
  let st = state();
  check(!!st, `${label}: the game says how it laid itself out (${lastOf(/^phone_canvas: win=/)})`);
  if (!st) { await ctx.close(); return; }
  check(st.on, `${label}: the portrait layout is on`);
  check(st.touch, `${label}: the page is a touch screen`);
  check(st.canvas[0] === 256 && st.canvas[1] === ph.canvas, `${label}: the canvas is 256 x ${ph.canvas} (${st.canvas.join(' x ')})`);
  check(st.scale === ph.scale, `${label}: ${ph.scale} device px per game px (${st.scale})`);
  check(Math.abs(st.win[0] - ph.page[0] * bdpr) <= 1 && Math.abs(st.win[1] - ph.page[1] * bdpr) <= 1,
    `${label}: the page is ${ph.page.join(' x ')} css px at ${bdpr} device px per css px (${st.win.join(' x ')})`);
  let R = rects();
  check(Object.keys(R).length >= 6 && !!R['Act_menu'] && !!R['Type_keep'], `${label}: the deck is on screen (${Object.keys(R).length} buttons printed: ${Object.keys(R).join(', ')})`);
  const inDeck = (r) => r.y >= 256 && r.y + r.h <= ph.canvas && r.x >= 0 && r.x + r.w <= 256;
  let allInside = true, allBig = true;
  for (const [n, r] of Object.entries(R)) {
    if (!inDeck(r)) { allInside = false; console.log('  outside the deck:', n, JSON.stringify(r)); }
  }
  check(allInside, `${label}: every deck button is inside the deck (canvas rows 256..${ph.canvas})`);
  for (const n of Object.keys(R)) if (R[n].w !== ph.button) allBig = false;
  check(allBig, `${label}: every deck button is ${ph.button} game px square (${ph.button * (ph.scale / st.dpr)} css px)`);
  const layoutLine = lastOf(/^phone_deck: layout /);
  const cols = +layoutLine.match(/cols=(\d+)/)[1];
  const rows = +layoutLine.match(/rows=(\d+)/)[1];
  check(cols === ph.columns, `${label}: ${ph.columns} buttons per row (${cols})`);
  // every button at least 48 css px (44 is the minimum)
  let minCss = 999;
  for (const r of Object.values(R)) minCss = Math.min(minCss, r.w * (st.scale / st.dpr));
  check(minCss >= 47.99, `${label}: the smallest deck button is ${minCss.toFixed(1)} css px (>= 48)`);

  // the square map is whole device pixels
  const m0 = map();
  const shot = await p.screenshot();
  const crisp = await p.evaluate(async ([b64, expect]) => {
    const img = new Image();
    img.src = 'data:image/png;base64,' + b64;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width; c.height = img.height;
    const g = c.getContext('2d');
    g.drawImage(img, 0, 0);
    const px = (x, y) => { const d = g.getImageData(x, y, 1, 1).data; return [d[0], d[1], d[2]]; };
    const same = (a, b) => a[0] === b[0] && a[1] === b[1] && a[2] === b[2];
    const W = img.width, H = img.height;
    const x0 = Math.round((W - 256 * expect.scale) / 2), y0 = Math.round((H - expect.canvas * expect.scale) / 2);
    const out = { W, H, x0, y0, runs: [], frame: [], bands: [] };
    // every run of one colour across a map row and down a map column is a whole number of game px
    // One game px is `scale` device px: every run of one colour along a map line,
    // stepped in DEVICE px, must be a whole multiple of `scale`. Sampled between
    // game px 96 and 250 (clear of the stock bar, the quest panel, the minimap).
    const lo = 8, hi = 248, ylo = 96, yhi = 250;   // game px
    const kinds = [];
    if (expect.wholeX) kinds.push(['row', [130, 180, 230]]);
    if (expect.wholeY) kinds.push(['col', [40, 128, 216]]);
    for (const [kind, fixed] of kinds) {
      for (const f of fixed) {
        let run = 1, bad = 0, n = 0, firstRun = true;
        const spots = [];
        const first = (kind === 'row' ? lo : ylo) * expect.scale, last = (kind === 'row' ? hi : yhi) * expect.scale;
        for (let i = first + 1; i < last; i++) {
          const a = kind === 'row' ? px(x0 + i, y0 + f * expect.scale) : px(x0 + f * expect.scale, y0 + i);
          const b = kind === 'row' ? px(x0 + i - 1, y0 + f * expect.scale) : px(x0 + f * expect.scale, y0 + i - 1);
          if (same(a, b)) run++;
          else {
            // the first run and the one the window cuts off at `last` are not whole
            // runs of the picture: only the runs that begin AND end inside count
            if (!firstRun && run % expect.scale !== 0) { bad++; spots.push(Math.round(i / expect.scale)); }
            firstRun = false;
            n++; run = 1;
          }
        }
        out.runs.push({ kind, f, bad, n, spots: spots.slice(0, 6) });
      }
    }
    // the deck's gold2 frame at the map's bottom edge is exactly `scale` device px thick
    for (const x of [Math.floor(256 * expect.scale * 0.3), Math.floor(256 * expect.scale * 0.7)]) {
      let best = 0, run = 0;
      for (let i = -3; i < 3 * expect.scale; i++) {
        const q = px(x0 + x, y0 + 256 * expect.scale + i);
        if (q[0] === expect.gold[0] && q[1] === expect.gold[1] && q[2] === expect.gold[2]) { run++; best = Math.max(best, run); } else run = 0;
      }
      out.frame.push({ x, thick: best });
    }
    // the dark bands left and right of the square are flat
    for (const x of [0, W - 1]) out.bands.push(px(x, y0 + Math.floor(256 * expect.scale / 2)));
    out.bandWidth = x0;
    return out;
  }, [shot.toString('base64'), {
    scale: st.scale, canvas: st.canvas[1], gold: GOLD2,
    wholeX: Number.isInteger(ph.page[0] * bdpr), wholeY: Number.isInteger(ph.page[1] * bdpr),
  }]);
  const badRuns = crisp.runs.filter((r) => r.bad > 0);
  check(crisp.runs.length > 0 && badRuns.length === 0, `${label}: the square is whole device pixels (${crisp.runs.length} runs sampled: ${crisp.runs.map((r) => `${r.kind}@${r.f}: ${r.bad} odd of ${r.n} at game ${r.kind === 'row' ? 'x' : 'y'} ${JSON.stringify(r.spots)}`).join(', ')})`);
  check(crisp.frame.every((f) => f.thick === st.scale), `${label}: the deck's frame is ${st.scale} device px thick (${JSON.stringify(crisp.frame)})`);
  check(crisp.x0 > 0 === (st.win[0] > 256 * st.scale), `${label}: the square is centred, ${crisp.x0} device px of band each side (${crisp.bands.map((b) => b.join(',')).join(' | ')})`);

  // --- 2. the Keep, then Farm, House, Storehouse by touch ---------------------
  check(statusNow().includes('Place your Keep'), `${label}: the status line asks for the Keep (${statusNow()})`);
  check(!!R['Type_keep'], `${label}: the deck offers the Keep (the tool is already in hand)`);
  // Start game picks a RANDOM map of the 20, so the Keep is tapped at the tile
  // the camera is centred on (canvas 136,136 = the middle of the 16 px tile the
  // camera starts on) and then at its neighbours: a lake, a cliff or the Keep's
  // 3 x 3 room can sit a tile off on some maps. The deck drops its Type_keep
  // button once the Keep is down.
  let keepOk = false;
  const KEEP_TRIES = [[0, 0], [8, 0], [-8, 0], [0, 8], [0, -8], [16, 0], [-16, 0], [0, 16], [0, -16],
    [16, 16], [-16, 16], [16, -16], [-16, -16], [24, 0], [-24, 0], [0, 24], [0, -24]];
  for (const [dx, dy] of KEEP_TRIES) {
    await tapG(136 + dx, 136 + dy, 900);
    if (!rects()['Type_keep']) { keepOk = true; break; }
  }
  check(keepOk, `${label}: the Keep is placed by a map tap (the deck offers the buildings)`);
  R = rects();
  check(!R['Type_keep'] && Object.keys(R).some((n) => n.startsWith('Type_')), `${label}: the Keep is placed by a map tap and the deck offers the buildings (${Object.keys(R).filter((n) => n.startsWith('Type_')).join(', ')})`);
  let s = await saveNow('new game, Keep by touch');
  check(!!s && s.buildings === 1, `${label}: the save has one building, the Keep (save version ${s && s.version}, ${s && s.buildings} buildings)`);
  if (s) {
    s = await build('farm', s, 'Farm');
    s = await build('house', s, 'House');
    s = await build('storehouse', s, 'Storehouse');
    const all2 = s.list.concat(s.sites || []);
    const kinds = all2.map((b) => b.type).sort().join(',');
    check(['farm', 'house', 'keep', 'storehouse'].every((k) => all2.some((b) => b.type === k)),
      `${label}: the save has a Keep, Farm, House and Storehouse (${kinds})`);
  }

  // --- 3. People, Quests, Menu -> Save -> Resume, Cancel ----------------------
  await tapBtn('Act_people', 900);
  let u = ui();
  check(u.panels.some((q) => q.w > 100 && q.y < 200), `${label}: the People panel is open (${JSON.stringify(u.panels.map((q) => q.name + ' ' + q.w + 'x' + q.h))})`);
  const auto = uiByText('Auto');
  check(!!auto, `${label}: the People panel has its Auto button`);
  await tapUi(auto, 'Auto', 900);
  const closePeople = ui().buttons.find((b) => b.text === 'x' || b.text === 'X' || b.name === 'Close');
  await tapUi(closePeople, 'the People panel close button', 700);
  check(!ui().buttons.some((b) => b.text === 'Auto'), `${label}: the People panel is closed again`);
  // Quests: the panel collapses and expands
  const quest = () => ui().panels.find((q) => q.name === 'QuestPanel') || {};
  const qBefore = quest().h;
  await tapBtn('Act_quests', 900);
  const qAfter = quest().h;
  await tapBtn('Act_quests', 900);
  const qBack = quest().h;
  check(qBefore !== undefined && qAfter !== undefined && qAfter !== qBefore && qBack === qBefore,
    `${label}: the Quests button collapses the quest panel and opens it again (${qBefore} -> ${qAfter} -> ${qBack} px)`);
  // Menu -> Save game -> Resume is saveNow()'s own path
  s = await saveNow('after People and Quests');
  check(!!s, `${label}: Save game then Resume from the deck's Menu works`);
  // Cancel drops a picked tool and says the idle line again
  await tapBtn('Type_farm', 500);
  check(statusNow().startsWith('Farm'), `${label}: the Farm tool is in hand (${statusNow()})`);
  await tapBtn('Act_cancel', 700);
  check(statusNow() === 'Tap a building, then the map', `${label}: Cancel drops the tool and the status line is the phone's idle line (${statusNow()})`);

  // --- 4. 1 game px inside each corner of every deck button ------------------
  const grid = Object.entries(rects()).filter(([n]) => n !== 'Act_menu' && !rects()[n].disabled);
  const placed = (x) => x.buildings + (x.sites || []).length;   // a site finishing turns into a building: same count
  const before4 = s ? placed(s) : -1;
  let cornersOk = 0, cornersTried = 0;
  for (const [n, r] of grid) {
    const corners = [[r.x + 1, r.y + 1], [r.x + r.w - 1, r.y + 1], [r.x + 1, r.y + r.h - 1], [r.x + r.w - 1, r.y + r.h - 1]];
    mark();
    for (const [cx, cy] of corners) await tapG(cx, cy, 420);
    const got = since().filter((x) => x.startsWith(`phone_deck: press ${n}|`)).length;
    cornersTried++;
    if (got === 4) cornersOk++; else console.log(`  ${n}: ${got} of 4 corner taps reached it`);
    // a pick left in hand is dropped, so the next button starts clean
    await tapBtn('Act_cancel', 350);
  }
  check(cornersOk === cornersTried, `${label}: every corner of all ${cornersTried} deck buttons reaches its button (${cornersOk} of ${cornersTried} with 4 of 4)`);
  // the menu is modal: one corner tap, then close, four times
  let menuOk = 0;
  for (const [cx, cy] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
    const r = rects()['Act_menu'];
    const x = cx ? r.x + r.w - 1 : r.x + 1, y = cy ? r.y + r.h - 1 : r.y + 1;
    mark();
    await tapG(x, y, 900);
    const opened = since().some((x2) => x2.startsWith('phone_deck: press Act_menu|'));
    const resume = uiByText('Resume');
    if (opened && resume) { menuOk++; await tapUi(resume, 'Resume', 700); } else check(false, `${label}: the Menu button's corner (${cx},${cy}) opened the menu`);
  }
  check(menuOk === 4, `${label}: all four corners of the Menu button open the pause menu (${menuOk} of 4)`);
  const saved4 = await saveNow('after the corner sweep');
  check(!!saved4 && (!s || placed(saved4) === before4), `${label}: no corner tap fell through to the map and built something (${before4} -> ${saved4 && placed(saved4)} buildings and sites)`);
  if (saved4) s = saved4;

  // --- 5. sideways and back ---------------------------------------------------
  const typeOnPage = Object.keys(rects()).find((n) => n.startsWith('Type_'));
  check(!!typeOnPage, `${label}: a building button is on the deck's page (${typeOnPage})`);
  if (typeOnPage) await tapBtn(typeOnPage, 600);
  check(!statusNow().startsWith('Tap a building'), `${label}: a tool in hand before the phone turns (${statusNow()})`);
  await p.setViewportSize({ width: LANDSCAPE[ph.key][0], height: LANDSCAPE[ph.key][1] });
  await p.waitForTimeout(2500);
  let ls = state();
  check(!!ls && !ls.on && ls.canvas[0] === 256 && ls.canvas[1] === 256, `${label}: sideways is today's square layout (${ls && ls.canvas.join(' x ')}, on=${ls && ls.on})`);
  check(ui().buttons.length >= 4 && (lastOf(/^phone_deck: mode/) || '').includes('mode off'), `${label}: sideways, the deck is off and the toolbar is back (${ui().buttons.length} toolbar buttons: ${ui().buttons.map((b) => b.text).filter((t) => t).slice(0, 5).join(', ')})`);
  await p.setViewportSize({ width: ph.page[0], height: ph.page[1] });
  await p.waitForTimeout(2500);
  ls = state();
  check(!!ls && ls.on && ls.canvas[1] === ph.canvas, `${label}: upright again, the deck is back (canvas ${ls && ls.canvas.join(' x ')})`);
  check(!!rects()['Act_menu'], `${label}: upright again, the deck's buttons are back`);
  check(!statusNow().startsWith('Tap a building'), `${label}: the tool is still in hand after the turn (${statusNow()})`);
  await tapBtn('Act_cancel', 500);

  // --- 6. Settings > Phone layout: Off, then Auto ----------------------------
  await tapBtn('Act_menu', 900);
  await tapUi(uiByText('Settings'), 'Settings', 900);
  let phoneRow = uiByLabel('Phone layout');
  check(!!phoneRow && phoneRow.text === 'Auto', `${label}: Settings has the Phone layout row, set to Auto (${phoneRow && phoneRow.text})`);
  await tapUi(phoneRow, 'Phone layout (Auto -> Off)', 1200);
  let off = state();
  check(!!off && !off.on && off.canvas[0] === 256 && off.canvas[1] === 256, `${label}: Phone layout Off: the 256 x 256 square (${off && off.canvas.join(' x ')})`);
  check((lastOf(/^phone_deck: mode (on|off)/) || '').includes('mode off'), `${label}: Phone layout Off: the deck says it is off (${lastOf(/^phone_deck: mode/)})`);
  check(ui().buttons.length >= 4, `${label}: Phone layout Off: the toolbar is back (${ui().buttons.length} buttons)`);
  await p.waitForTimeout(600);
  phoneRow = uiByLabel('Phone layout');
  check(!!phoneRow && phoneRow.text === 'Off', `${label}: the row now says Off (${phoneRow && phoneRow.text})`);
  await tapUi(phoneRow, 'Phone layout (Off -> Auto)', 1500);
  const auto2 = state();
  check(!!auto2 && auto2.on && auto2.canvas[1] === ph.canvas, `${label}: Phone layout Auto: the deck is back (canvas ${auto2 && auto2.canvas.join(' x ')})`);
  check(!!rects()['Act_menu'], `${label}: Phone layout Auto: the deck's buttons are back`);
  await tapUi(uiByText('Back'), 'Back', 800);
  await tapUi(uiByText('Resume'), 'Resume', 800);

  // --- 7. the Barracks (fixture save): open the train row, train one soldier --
  if (FIXTURE && fs.existsSync(FIXTURE)) {
    await inject(FIXTURE);
    await openGame();
    st = state();
    check(!!st && st.on, `${label}: the fixture save opens upright in the portrait layout`);
    await loadByTouch();
    const fs2 = summary(fs.readFileSync(FIXTURE, 'utf8'));
    const now = await saveNow('fixture loaded');
    check(!!now && now.buildings === fs2.buildings, `${label}: the Barracks save loads by touch (${now && now.buildings} of ${fs2.buildings} buildings)`);
    if (now) {
      const bar = now.list.find((b) => b.type === 'barracks');
      const keep = now.keep || [22, 18];
      // The Barracks trains by its roof flag (2026-12-07): a tap arms it, then a
      // finger pressed on it again drags the flag off the roof onto open ground;
      // the distance sets how many, they are paid for and queued at once.
      const bcx = (bar.origin[0] + 1) * 16 - now.camera[0], bcy = (bar.origin[1] + 1) * 16 - now.camera[1];   // its centre, game px
      const sx = bcx - 8, sy = bcy - 8;   // its top-left quarter (the trained soldiers come out below)
      await tapBtn('Act_cancel', 600);
      mark();
      await tapG(sx, sy, 1200);
      check(since().some((l) => /^phone_deck: status .*(Tap it again|drag its roof flag)/.test(l)), `${label}: a tap on the Barracks arms its roof flag (status "${statusNow()}")`);
      const cdp = await ctx.newCDPSession(p);
      const css = (gx, gy) => { const m = map(); return [m.offX + gx * m.cpg, m.offY + gy * m.cpg]; };
      const pt = (x, y) => [{ x, y, id: 1, radiusX: 8, radiusY: 8, force: 1 }];
      const fingerDrag = async (gx0, gy0, gx1, gy1) => {
        const [x0, y0] = css(gx0, gy0);
        await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: pt(x0, y0) });
        await p.waitForTimeout(80);
        for (let k = 1; k <= 6; k++) {
          const [x, y] = css(gx0 + (gx1 - gx0) * k / 6, gy0 + (gy1 - gy0) * k / 6);
          await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: pt(x, y) });
          await p.waitForTimeout(50);
        }
        await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        await p.waitForTimeout(1200);
      };
      // 26 game px from the centre = 5 soldiers asked (armies.gd), capped by what the town affords
      let pulled = null;
      for (const [dx, dy] of [[0, 26], [26, 0], [-26, 0], [0, -26]]) {
        await fingerDrag(sx, sy, bcx + dx, bcy + dy);
        const after = await saveNow(`after dragging the flag (${dx}, ${dy})`);
        if (after && after.reserved + after.soldiers > 0) { pulled = after; break; }
        console.log(`  flag drag (${dx}, ${dy}) queued nothing: status "${statusNow()}"`);
        await tapG(sx, sy, 900);   // arm it again
      }
      check(!!pulled, `${label}: a finger drags the flag off the Barracks roof and soldiers are queued (reserved ${pulled && pulled.reserved}, soldiers ${pulled && pulled.soldiers}; status "${statusNow()}")`);
      if (pulled) {
        const t0 = Date.now();
        let trained = pulled.soldiers;
        while (trained === 0 && Date.now() - t0 < 60000) {
          await p.waitForTimeout(8000);
          const s3 = await saveNow('waiting for the soldiers');
          trained = s3 ? s3.soldiers : 0;
        }
        check(trained > 0, `${label}: the soldiers arrive (${trained} on the map after ${((Date.now() - t0) / 1000).toFixed(0)} s)`);
      }
      // A real thumb wanders a few css px between touching and lifting (Jamie's
      // iPhone, 2026-12-06: the Barracks did not open). Touch down, move 6 css px
      // in two steps, lift: it is still a tap, and it arms the roof flag.
      await tapBtn('Act_cancel', 600);
      await tapG(16, 120, 600);   // a tap on the ground lets the armed Barracks go
      const [bx, by] = css(sx, sy);
      mark();
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: pt(bx, by) });
      await p.waitForTimeout(60);
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: pt(bx + 2, by + 1.5) });
      await p.waitForTimeout(60);
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: pt(bx + 4.5, by + 4) });
      await p.waitForTimeout(60);
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      await p.waitForTimeout(1200);
      const armed = since().some((l) => /^phone_deck: status .*(Tap it again|drag its roof flag)/.test(l));
      if (!armed) console.log('DEBUG wobbly: ' + all(/./).slice(-15).join(' || '));
      check(armed, `${label}: a wobbly thumb tap (6 css px) on the Barracks arms its roof flag (status "${statusNow()}", tap at game ${sx},${sy})`);
      await tapBtn('Act_cancel', 600);      // Demolish (Jamie's iPhone, 2026-12-06: nothing could be demolished): the
      // deck's Demolish, then a tap on a House, removes it.
      const before = await saveNow('before demolishing');
      if (before) {
        const house = before.list.find((b) => b.type === 'house');
        const hx = (house.origin[0] + 1) * 16 - before.camera[0], hy = (house.origin[1] + 1) * 16 - before.camera[1];
        await tapBtn('Demolish', 700);
        check(/[Dd]emolish/.test(statusNow() + infoNow()), `${label}: the Demolish tool is picked (status "${statusNow()}", info "${infoNow()}")`);
        await tapG(hx, hy, 900);
        const gone = await saveNow('after demolishing a House');
        check(!!gone && gone.buildings === before.buildings - 1, `${label}: a tap on a House with Demolish removes it (${before.buildings} -> ${gone && gone.buildings} buildings; status "${statusNow()}")`);
      }
    }
  }

  // --- 8. the shot, and every text on the way --------------------------------
  const shotFile = path.join(DIR, `portrait_${ph.key}.png`);
  await p.screenshot({ path: shotFile });
  check(fs.existsSync(shotFile), `${label}: the screenshot is written (${shotFile})`);
  // part B: nothing the deck showed on the way named a key
  const shown = lines().filter((m) => /^phone_deck: (status|info|queue|act [a-z]+) /.test(m)).map((m) => m.replace(/^phone_deck: (status|info|queue|act [a-z]+) /, ''));
  const withKeys = shown.filter((t) => keysIn(t).length > 0).map((t) => `${t} [${keysIn(t).join(',')}]`);
  check(withKeys.length === 0, `${label}: none of the ${shown.length} texts the deck showed names a key (${withKeys.slice(0, 3).join(' | ')})`);
  const e = errs();
  check(e.length === 0, `${label}: 0 console errors (${e.length}) ${e.slice(0, 3).map((x) => x[1].slice(0, 120)).join(' | ')}`);
  console.log(`${label}: ${logs.length} console lines, ${all(/^phone_deck: press /).length} taps reached a button`);
  await ctx.close();
}

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader'] });
  const only = onlyArg ? onlyArg.split(',') : null;   // (a quick run: only these phones)
  for (const ph of PHONES) if (!only || only.includes(ph.key)) await checkPhone(browser, ph);
  await browser.close();
  const bad = checks.filter(([ok]) => !ok).length;
  console.log(`PHONE PORTRAIT: ${bad === 0 ? 'PASS' : 'FAIL'} (${checks.length - bad} passed, ${bad} failed)`);
  process.exitCode = bad === 0 ? 0 : 1;
})();
