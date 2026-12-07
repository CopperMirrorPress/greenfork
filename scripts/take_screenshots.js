// Retakes the website's app screenshots (site/img/shots) using fictional restaurants only.
// Run with the site served on localhost:8765:  node scripts/take_screenshots.js
const { chromium } = require('playwright');
const FAKE=require('./screenshot_examples.js'); const OUT='/home/claude/greenfork-app/site/img/shots/';
const future=new Date(Date.now()+5*864e5); future.setHours(19,0,0,0);
const plan={token:'demo123',title:'Birthday dinner',restaurant_id:'fern-and-furrow',starts_at:future.toISOString(),note:'For Sam! Coffee after?',is_owner:false,me:null,host:'Maya',
  members:[{id:'a',name:'Maya',status:'in'},{id:'b',name:'Jordan',status:'in'},{id:'c',name:'Priya',status:'maybe'},{id:'d',name:'Leo',status:'in'}],
  stops:[{restaurant_id:'copperleaf-cafe',added_by:'Jordan'}],checked_in:false};
const errs=[];
async function page(b){ const c=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:2}); const p=await c.newPage();
  p.on('pageerror',e=>errs.push('PAGEERR '+e.message));
  await p.route('**/rest/v1/**', async route=>{ const u=route.request().url();
    if(u.includes('/rest/v1/restaurants')) return route.fulfill({contentType:'application/json',body:JSON.stringify(FAKE.map(r=>({...r,total:Object.values(r.s).reduce((a,b)=>a+b,0)})).sort((a,b)=>b.total-a.total))});
    if(u.includes('/rest/v1/recs')) return route.fulfill({contentType:'application/json',body:'[]'});
    if(u.includes('get_plan')) return route.fulfill({contentType:'application/json',body:JSON.stringify(plan)});
    if(u.includes('listing_social')) return route.fulfill({contentType:'application/json',body:JSON.stringify({went:31,lived_up:28,rated:30,plans:42})});
    if(u.includes('/rpc/')) return route.fulfill({contentType:'application/json',body:'null'});
    return route.continue(); });
  await p.addInitScript(s=>{ try{ localStorage.setItem('greenfork_v1',s);}catch(e){} }, JSON.stringify({skipped:true,location:'Dallas, TX',saved:['fern-and-furrow','copperleaf-cafe','bramble-street-bakery','tidewell-fish-house'],prefs:{footprint:true,sourcing:true,neighborhood:true,workplace:true,certified:true,feeds:true},bookings:[]}));
  return p; }
(async()=>{ const b=await chromium.launch();
  let p=await page(b); await p.goto('http://localhost:8765/app/'); await p.waitForTimeout(3500); await p.screenshot({path:OUT+'home.png'});
  p=await page(b); await p.goto('http://localhost:8765/r/fern-and-furrow'); await p.waitForTimeout(3500); await p.screenshot({path:OUT+'detail.png'});
  p=await page(b); await p.goto('http://localhost:8765/app/?go=saved'); await p.waitForTimeout(3500); await p.screenshot({path:OUT+'saved.png'});
  p=await page(b); await p.goto('http://localhost:8765/p/demo123'); await p.waitForTimeout(3500); await p.screenshot({path:OUT+'plan.png'});
  console.log(errs.join('\n')||'no errors'); await b.close(); })();
