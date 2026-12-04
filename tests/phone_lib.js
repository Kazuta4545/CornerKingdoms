const { chromium, devices } = require('playwright');
const SC = 4/3, OX = 24.33, OY = 161.67;
exports.open = async (port) => {
  const b = await chromium.launch({args:['--use-gl=swiftshader','--enable-webgl','--ignore-gpu-blocklist','--enable-unsafe-swiftshader']});
  const ctx = await b.newContext({...devices['iPhone 13']});
  const p = await ctx.newPage();
  const logs=[]; p.on('console',m=>logs.push([m.type(),m.text()])); p.on('pageerror',e=>logs.push(['pageerror',e.message]));
  await p.goto(`http://127.0.0.1:${port}/index.html`);
  await p.waitForTimeout(8000);
  const tap = async (gx,gy,wait=600) => { await p.touchscreen.tap(OX+gx*SC, OY+gy*SC); await p.waitForTimeout(wait); };
  const shot = async (file) => { await p.screenshot({path:file, clip:{x:OX,y:OY,width:256*SC,height:256*SC}}); };
  return {b,p,logs,tap,shot,SC,OX,OY};
};
exports.errors = (logs) => logs.filter(([t,m])=>t==='error'||t==='pageerror');
