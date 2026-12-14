// Phone check for the growing map chat (step 9): Playwright Chromium, the
// iPhone 13 preset (390 x 844 css, dpr 3, touch), touch only (taps, and a
// two-finger drag through the DevTools protocol), the web export served on
// 127.0.0.1. Saves are put straight into the game's IndexedDB (Godot's
// /userfs; written from a same-origin page while the game is closed, so no
// sync of the game can race the write), then loaded by touch from the pause
// menu. After every step the game is saved by touch (menu, Save game, Resume)
// and that save is read back from IndexedDB, so each step is checked on the
// game's own state (growth level, land size, buildings, camera), not only by
// eye on its shot:
//   1. a new game: the Keep by touch, Save (the save slot now exists)
//   2. tests/fixtures/v7_village_all_caves.json: an old (v7) village save with
//      every cave cleared -> after the Load the land grows at once (1/5, 72 x 60)
//   3. a House by touch (shop, House, a free tile, the shop icon closes the
//      shop; the next free tile is tried until the save shows one more
//      building), a two-finger scroll (the camera moves), a minimap tap on its
//      bottom-left pixel (the camera goes to the land's bottom-left corner)
//   4. a size-5 save with a big city (tests/grow_shot.gd writes one): Load
//      (5/5, 168 x 140, 311 buildings), scroll, minimap jumps to two corners
//      and back to the Keep, a House
// Then the shots: the toolbar strip's top edge (y = 208) is whole in each
// (nothing above it reaches down into the strip). Prints every console error
// (there must be none), the checks and PHONE: PASS / FAIL (the exit code too).
//   node tests/phone_grow.js <port> <shot dir> <v7 fixture> <size-5 save>
const { open, errors } = require('./phone_lib.js');
const fs = require('fs');
const path = require('path');
const [port, dir, fixture, big] = [+process.argv[2], process.argv[3], process.argv[4], process.argv[5]];
const ORIGIN = `http://127.0.0.1:${port}`;
const SIZES = {};
for (const b of JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'data', 'buildings.json'), 'utf8')).buildings) SIZES[b.id] = b.size;

// The save file's typed JSON (JSON.from_native): "s:" text, "i:" int, "f:"
// float, {"type": "Dictionary", "args": [key, value, ...]}, other types
// {"type", "args"} (Array, Vector2i, ...) -> their args.
const nat = (v) => {
  if (typeof v === 'string') {
    const i = v.indexOf(':');
    if (i < 0) return v;
    const p = v.slice(0, i), r = v.slice(i + 1);
    return p === 'i' ? parseInt(r, 10) : p === 'f' ? parseFloat(r) : r;
  }
  if (Array.isArray(v)) return v.map(nat);
  if (v && typeof v === 'object') {
    if (v.type === 'Dictionary') {
      const o = {};
      for (let i = 0; i + 1 < v.args.length; i += 2) o[nat(v.args[i])] = nat(v.args[i + 1]);
      return o;
    }
    return (v.args || []).map(nat);
  }
  return v;
};
// What a save says: version, growth level, the land (origin, size in tiles), buildings, camera.
const summary = (text) => {
  const j = JSON.parse(text);
  const s = nat(j.state);
  const g = s.growth || { level: 0, steps: [] };
  const level = g.level || 0;
  const b = level > 0 ? g.steps[level - 1].bounds : [0, 0, 48, 40];
  return { version: j.version, level, origin: [b[0], b[1]], land: [b[2], b[3]], buildings: s.buildings.length,
    houses: s.buildings.filter((x) => x.type === 'house').length, camera: s.camera,
    keep: (s.buildings.find((x) => x.type === 'keep') || {}).origin, list: s.buildings,
    trees: (s.trees || []).map((t) => t.tile), sites: (s.construction || []).map((c) => ({ type: c.target, origin: c.origin })), reserved: s.reserved || 0, soldiers: ((s.army && s.army.units) || []).filter((u) => u.side === 'player').length };
};
const short = (s) => s && JSON.stringify({ version: s.version, level: s.level, land: s.land.join('x'), buildings: s.buildings, houses: s.houses, camera: s.camera });
// The camera's range (top-left of the view, px) on that land: the view is 256 x 208 above the toolbar.
const camRange = (s) => {
  const lo = [s.origin[0] * 16, s.origin[1] * 16];
  return { lo, hi: [lo[0] + Math.max(s.land[0] * 16 - 256, 0), lo[1] + Math.max(s.land[1] * 16 - 208, 0)] };
};
const same = (a, b) => a && b && a[0] === b[0] && a[1] === b[1];
module.exports = { nat, summary, camRange };   // for a quick offline check of the decoder
if (require.main !== module) return;

const checks = [];
const check = (ok, what) => { checks.push([!!ok, what]); console.log(ok ? 'PASS' : 'FAIL', what); };

(async () => {
  const g = await open(port);
  const cdp = await g.p.context().newCDPSession(g.p);
  const at = (gx, gy) => ({ x: g.OX + gx * g.SC, y: g.OY + gy * g.SC });
  const twoFingers = async (gx, gy, dx, dy) => {   // a two-finger drag = scroll
    const a = at(gx, gy), b = at(gx + 24, gy);
    const pts = (f) => [{ x: a.x + dx * g.SC * f, y: a.y + dy * g.SC * f, id: 1 }, { x: b.x + dx * g.SC * f, y: b.y + dy * g.SC * f, id: 2 }];
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: pts(0) });
    for (let i = 1; i <= 12; i++) {
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: pts(i / 12) });
      await g.p.waitForTimeout(40);
    }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await g.p.waitForTimeout(800);
  };
  const MINI = { x: 206, y: 16 };   // the minimap picture's top-left pixel (box 204,14 52 x 44, border 2; 48 x 40 picture)
  const mini = async (px, py, wait = 1200) => { await g.tap(MINI.x + px + 0.5, MINI.y + py + 0.5, wait); };
  const menu = async () => { await g.tap(246, 215, 900); };            // the menu button (240..252, 211..220)
  // The pause menu's buttons on the web (72 x 16 each). There is no Exit button
  // in a browser, so the menu sits 10 px lower than in the desktop game;
  // tests/grow_shot.gd prints both layouts (desktop: Resume at y 47..63; web:
  // Resume 57..73, Save game 76..92, Load game 95..111), as the phone shot shows.
  const MENU = { resume: [128, 65], save: [128, 84], load: [128, 103] };
  const shop = async () => { await g.tap(36, 234, 900); };              // "Shop [B]" (4..68, 224..244; shown while the shop is closed)
  const house = async () => { await g.tap(48, 234, 700); };             // the House in the open shop (38..58, 224..244)
  // The small shop icon right of the status line opens and closes the shop
  // (closing drops the House tool); on the web it sits at 229..238 x 211..220.
  const closeShop = async () => { await g.tap(233.5, 215.5, 900); };
  const db = async (fn, arg) => await g.p.evaluate(async ([src, arg]) => {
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
  let lastSave = null;   // the save file's text as last read
  const openGame = async () => { await g.p.goto(ORIGIN + '/index.html'); await g.p.waitForTimeout(8000); await enterGame(); };
  // The start screen comes up before any map: tap Start game (a new game on a
  // random map). The page prints the button's spot in canvas px.
  const enterGame = async () => {
    let line = null;
    for (let i = 0; i < 20 && !line; i++) {
      line = g.logs.filter(([t, m]) => m.startsWith('start_screen: start ')).pop() || null;
      if (!line) await g.p.waitForTimeout(250);
    }
    if (!line) { console.log('START: the page never printed start_screen: start'); return false; }
    const [x, y, w, h] = line[1].slice('start_screen: start '.length).trim().split(' ').map(Number);
    await g.tap(x + w / 2, y + h / 2, 4000);
    return true;
  };
  // Put `file` into the save slot while the game is closed (a same-origin page: the game's icon).
  const inject = async (file) => {
    await g.p.goto(ORIGIN + '/index.icon.png');
    const r = await db(async (d, req, text) => {
      const os = d.transaction('FILE_DATA', 'readwrite').objectStore('FILE_DATA');
      const key = (await req(os.getAllKeys())).find((k) => String(k).endsWith('/savegame.json'));
      if (!key) return { error: 'no savegame.json in IndexedDB' };
      const v = await req(os.get(key));
      v.contents = new TextEncoder().encode(text);
      v.timestamp = new Date();
      await req(os.put(v, key));
      return { key: String(key), bytes: v.contents.length };
    }, fs.readFileSync(file, 'utf8'));
    console.log('INJECT', path.basename(file), JSON.stringify(r));
    lastSave = fs.readFileSync(file, 'utf8');   // the slot holds this now; a save by touch must differ from it
    return !r.error;
  };
  // Load by touch; `shotFile` 3 s after the load (the status line still shows the load's news).
  const loadByTouch = async (shotFile) => {
    await menu();
    await g.tap(MENU.load[0], MENU.load[1], 900);    // the first tap asks ("Click to confirm")
    await g.tap(MENU.load[0], MENU.load[1], 3000);   // the second loads
    await g.shot(dir + '/' + shotFile);
    await g.p.waitForTimeout(4000);
  };
  // Save by touch, then read the save back once it has reached IndexedDB (the
  // game writes the file, then syncs /userfs; at the 5th size the 116 KB save
  // can take a few seconds there in this software-rendered browser), up to 20 s.
  // `shotFile` is taken with the menu open (the "Saved" line).
  const saveNow = async (label, shotFile) => {
    await menu();
    const t0 = Date.now();
    await g.tap(MENU.save[0], MENU.save[1], 1500);
    if (shotFile) await g.shot(dir + '/' + shotFile);
    await g.tap(MENU.resume[0], MENU.resume[1], 1000);
    let t = await readSave();
    while ((t === null || t === lastSave) && Date.now() - t0 < 20000) {
      await g.p.waitForTimeout(500);
      t = await readSave();
    }
    const fresh = t !== null && t !== lastSave;
    lastSave = t;
    const s = fresh ? summary(t) : null;
    console.log('SAVE', label, fresh ? `(read back ${((Date.now() - t0) / 1000).toFixed(1)} s after the Save tap)` : '(NOT WRITTEN: no new save in IndexedDB)', short(s));
    return s;
  };
  // A House by touch on the nearest free 2 x 2 tiles to the Keep that are in
  // view (clear of the HUD); free = no building there in the save (trees,
  // water and rocks are not in the save, so the next spot is tried until the
  // save shows one more building).
  const buildHouse = async (s, shotFile, label) => {
    const used = new Set();
    for (const b of s.list) {
      const sz = SIZES[b.type] || [1, 1];
      for (let y = 0; y < sz[1]; y++) for (let x = 0; x < sz[0]; x++) used.add((b.origin[0] + x) + ',' + (b.origin[1] + y));
    }
    const k = s.keep || [22, 18];
    const spots = [];
    for (let y = s.origin[1]; y < s.origin[1] + s.land[1] - 1; y++) {
      for (let x = s.origin[0]; x < s.origin[0] + s.land[0] - 1; x++) {
        if ([[0, 0], [1, 0], [0, 1], [1, 1]].some(([dx, dy]) => used.has((x + dx) + ',' + (y + dy)))) continue;
        const sx = x * 16 + 8 - s.camera[0], sy = y * 16 + 8 - s.camera[1];
        if (sx < 16 || sx > 184 || sy < 64 || sy > 184) continue;   // clear of the quest panel, the minimap side and the toolbar
        spots.push([Math.hypot(x - k[0] - 1, y - k[1] - 1), x, y, sx, sy]);
      }
    }
    spots.sort((a, b) => a[0] - b[0]);
    let now = s;
    for (const [, x, y, sx, sy] of spots.slice(0, 10)) {
      await shop();
      await house();
      await g.tap(sx, sy, 1200);
      await closeShop();
      if (shotFile) await g.shot(dir + '/' + shotFile);
      now = await saveNow(`${label}: House tapped at tile (${x}, ${y}), game px (${sx}, ${sy})`);
      if (now && now.buildings === s.buildings + 1) return { ok: true, tile: [x, y], s: now };
    }
    return { ok: false, s: now };
  };

  // 1. A new game: the Keep by touch, then Save game.
  await enterGame();                     // the start screen comes first
  await g.tap(120, 90, 1500);
  let s = await saveNow('new game', 'phone_0_saved.png');
  check(s && s.version === 9 && s.level === 0 && s.land.join('x') === '48x40' && s.buildings === 1,
    `new game saved by touch (version ${s && s.version}, land ${s && s.land.join('x')}, ${s && s.buildings} building: the Keep)`);
  // 2. The old v7 save with every cave cleared: it grows when loaded.
  const fx = summary(fs.readFileSync(fixture, 'utf8'));
  check(await inject(fixture), 'the v7 save is in the save slot');
  await openGame();
  await loadByTouch('phone_1_v7_loaded_grows.png');
  s = await saveNow('v7 save loaded');
  check(s && s.version === 9 && s.level === 1 && s.land.join('x') === '72x60' && s.buildings === fx.buildings,
    `the v7 save (version ${fx.version}, ${fx.buildings} buildings) loaded by touch and the land grew at once: version ${s && s.version}, level ${s && s.level}, ${s && s.land.join('x')}, ${s && s.buildings} buildings`);
  // 3. A House, a two-finger scroll, a minimap jump.
  let r = await buildHouse(s, 'phone_2_built.png', 'level 1');
  check(r.ok, `a House built by touch on the grown land (tile ${r.tile}): ${s.buildings} -> ${r.s && r.s.buildings} buildings`);
  s = r.s;
  await twoFingers(150, 120, -90, -60);
  await g.shot(dir + '/phone_3_scrolled.png');
  let s2 = await saveNow('after a two-finger drag');
  check(s2 && !same(s2.camera, s.camera), `two-finger drag scrolls: camera ${s.camera} -> ${s2 && s2.camera}`);
  await mini(0, 39);                                // the minimap's bottom-left pixel
  await g.shot(dir + '/phone_4_minimap_jump.png');
  s = await saveNow('after the minimap tap (bottom-left)');
  let cr = camRange(s);
  check(s && same(s.camera, [cr.lo[0], cr.hi[1]]), `minimap tap (bottom-left pixel) jumps to the land's bottom-left corner: camera ${s && s.camera}, expected ${[cr.lo[0], cr.hi[1]]}`);
  // 4. The 5th size with a big city.
  const bg = summary(fs.readFileSync(big, 'utf8'));
  check(await inject(big), 'the size-5 save is in the save slot');
  await openGame();
  await loadByTouch('phone_5_size5_city.png');
  s = await saveNow('size-5 save loaded');
  check(s && s.level === 5 && s.land.join('x') === '168x140' && s.buildings === bg.buildings,
    `the size-5 city loaded by touch: level ${s && s.level}, ${s && s.land.join('x')}, ${s && s.buildings} buildings (saved: ${bg.buildings})`);
  await twoFingers(150, 120, 80, 60);
  await g.shot(dir + '/phone_6_size5_scrolled.png');
  s2 = await saveNow('size 5, after a two-finger drag');
  check(s2 && !same(s2.camera, s.camera), `size 5: two-finger drag scrolls: camera ${s.camera} -> ${s2 && s2.camera}`);
  cr = camRange(s2);
  await mini(47, 0);                                // the minimap's top-right pixel
  await g.shot(dir + '/phone_7_size5_corner_ne.png');
  s = await saveNow('size 5, minimap top-right');
  check(s && same(s.camera, [cr.hi[0], cr.lo[1]]), `size 5: minimap top-right pixel -> the top-right corner: camera ${s && s.camera}, expected ${[cr.hi[0], cr.lo[1]]}`);
  await mini(0, 39);                                // bottom-left pixel
  await g.shot(dir + '/phone_8_size5_corner_sw.png');
  s = await saveNow('size 5, minimap bottom-left');
  check(s && same(s.camera, [cr.lo[0], cr.hi[1]]), `size 5: minimap bottom-left pixel -> the bottom-left corner: camera ${s && s.camera}, expected ${[cr.lo[0], cr.hi[1]]}`);
  await mini(23, 19);                               // the Keep's pixel (tile 22,18 at 3.5 tiles per pixel)
  s = await saveNow('size 5, minimap on the Keep');
  const kc = [22 * 16 + 8 - 128, 18 * 16 + 8 - 104];
  check(s && same(s.camera, kc), `size 5: minimap tap on the Keep's pixel -> back to the city: camera ${s && s.camera}, expected ${kc}`);
  r = await buildHouse(s, 'phone_9_size5_built.png', 'size 5');
  check(r.ok, `size 5: a House built by touch in the big city (tile ${r.tile}): ${s.buildings} -> ${r.s && r.s.buildings} buildings`);
  await g.p.screenshot({ path: dir + '/phone_full_page.png' });
  // Nothing crosses y = 208 in the phone shots (the pause menu shot aside: a
  // modal, unchanged since 7e8c974): the toolbar strip's top edge, a dark line
  // at y = 208 and its gold border at y = 209, is whole in every shot, so no
  // label, panel, toast or hint above it reaches into the strip.
  const shots = fs.readdirSync(dir).filter((f) => /^phone_[1-9].*\.png$/.test(f)).sort();
  const pg = await g.p.context().newPage();
  for (const f of shots) {
    const row = await pg.evaluate(async (b64) => {
      const img = new Image();
      img.src = 'data:image/png;base64,' + b64;
      await img.decode();
      const c = document.createElement('canvas');
      c.width = img.width; c.height = img.height;
      const x = c.getContext('2d');
      x.drawImage(img, 0, 0);
      const sc = img.width / 256;
      const near = (gx, gy, rgb) => { const d = x.getImageData(Math.floor((gx + 0.5) * sc), Math.floor((gy + 0.5) * sc), 1, 1).data;
        return Math.abs(d[0] - rgb[0]) <= 8 && Math.abs(d[1] - rgb[1]) <= 8 && Math.abs(d[2] - rgb[2]) <= 8; };
      let dark = 0, gold = 0;
      for (let gx = 0; gx < 256; gx++) { dark += near(gx, 208, [26, 20, 32]); gold += near(gx, 209, [165, 112, 60]); }
      return { dark, gold };
    }, fs.readFileSync(path.join(dir, f)).toString('base64'));
    check(row.dark === 256 && row.gold >= 250, `${f}: the toolbar's top edge is whole (y 208: ${row.dark}/256 dark, y 209: ${row.gold}/256 gold), nothing crosses y = 208`);
  }
  await pg.close();
  const errs = errors(g.logs);
  check(errs.length === 0, `console errors: ${errs.length} ${JSON.stringify(errs)}`);
  console.log('LOG', g.logs.length, 'entries; warnings:', g.logs.filter(([t]) => t === 'warning').length);
  for (const [t, m] of g.logs.filter(([t]) => t === 'warning')) console.log('  warning:', m.slice(0, 160));
  const bad = checks.filter(([ok]) => !ok).length;
  console.log(`PHONE: ${bad === 0 ? 'PASS' : 'FAIL'} (${checks.length - bad} passed, ${bad} failed)`);
  await g.b.close();
  process.exitCode = bad === 0 ? 0 : 1;
})();
