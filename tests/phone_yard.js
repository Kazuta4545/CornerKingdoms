const {open,errors}=require('./phone_lib.js');
const port=+process.argv[2], d=process.argv[3], waitTotal=+process.argv[4];
(async()=>{
  const g=await open(port);
  await g.p.evaluate(()=>{window.__f=[];const l=t=>{window.__f.push(t);requestAnimationFrame(l)};requestAnimationFrame(l);});
  const probe = async (label, ms) => { await g.p.evaluate(()=>{window.__f.length=0}); await g.p.waitForTimeout(ms);
    const r = await g.p.evaluate(()=>{const f=window.__f;const dl=[];for(let i=1;i<f.length;i++)dl.push(f[i]-f[i-1]);dl.sort((a,b)=>a-b);
      return {n:f.length,mean:dl.reduce((a,b)=>a+b,0)/dl.length,p50:dl[Math.floor(dl.length/2)],p95:dl[Math.floor(dl.length*0.95)],max:dl[dl.length-1]}});
    console.log('FRAME', label, JSON.stringify(r)); };
  await probe('title/empty', 8000);
  // The start screen comes up before any map: tap Start game (a new game on a
  // random map). The page prints the button's spot in canvas px.
  const start = g.logs.filter(([t, m]) => m.startsWith('start_screen: start ')).pop();
  if (start) {
    const [sx, sy, sw, sh] = start[1].slice('start_screen: start '.length).trim().split(' ').map(Number);
    await g.tap(sx + sw / 2, sy + sh / 2, 4000);
  } else console.log('START: the page never printed start_screen: start');
  await g.tap(120,90,1500); await g.tap(36,234,1000);
  await g.tap(47,234,500); await g.tap(185,130,900);   // House
  await g.tap(70,234,500); await g.tap(185,172,900);   // Farm
  await g.tap(91,234,500); await g.tap(55,105,900);    // Storehouse
  await g.tap(114,234,500); await g.tap(128,150,900);  // Woodcutter
  await g.tap(235,80,1000);                             // People
  await g.tap(222,57,500); await g.tap(222,81,500);     // + Farmer, + Woodcutter
  await g.shot(d+'/people_assigned.png');
  await g.tap(222,26,800);                              // x
  await g.p.keyboard.press('Escape'); await g.p.waitForTimeout(500);
  await probe('after build, villagers working', 15000);
  await g.shot(d+'/t015.png');
  let t=15;
  for (const target of [30,60,120,180,240,300,330]) { if (target>waitTotal) break; await g.p.waitForTimeout((target-t)*1000); t=target; await g.shot(d+`/t${String(t).padStart(3,'0')}.png`); }
  await probe('late, piles drawn', 10000);
  await g.shot(d+'/final.png');
  await g.p.screenshot({path:d+'/final_full.png'});
  const errs=errors(g.logs); console.log('ERRORS',errs.length,JSON.stringify(errs));
  console.log('LOG', g.logs.length, 'entries; warnings:', g.logs.filter(([t])=>t==='warning').length);
  await g.b.close();
})();
