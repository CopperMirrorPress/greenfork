#!/usr/bin/env python3
"""One-time patch: move the app to /app/ and add plans, invites, check-ins, sharing, perks and insights.
Usage: python3 scripts/patch_plans.py site/index.html site/app/index.html"""
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding='utf-8').read()

def rep(old, new, count=1):
    global s
    n = s.count(old)
    assert n == count, (n, old[:90])
    s = s.replace(old, new)

# ---------- paths: the app now lives at /app/ ----------
rep('<link rel="icon" href="img/mark.png">', '<link rel="icon" href="/img/mark.png">')
rep('<meta property="og:image" content="img/mark.png">', '<meta property="og:image" content="/img/mark.png">')
rep('<script src="config.js"></script>', '<script src="/config.js"></script>')
rep("map(f=>[f.split('.')[0],'img/'+f])", "map(f=>[f.split('.')[0],'/img/'+f])")
rep("const siteURL=()=>location.origin+location.pathname;", "const siteURL=()=>location.origin+'/app/';")

# ---------- nav: Want to go + Plans; Refer moves into Profile ----------
rep("const NAVS=[['home','Explore',SV.explore],['saved','Saved',SV.bm],['add','Add',SV.plus],['profile','Profile',SV.user],['refer','Refer',SV.share]];",
    "const NAVS=[['home','Explore',SV.explore],['saved','Want to go',SV.bm],['plans','Plans',SV.cal],['add','Add',SV.plus],['profile','Profile',SV.user]];")
rep("const TABS=['home','saved','add','profile','refer'];", "const TABS=['home','saved','plans','add','profile','refer'];")
rep(" trash:'<svg", " cal:'<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\"><rect x=\"3.5\" y=\"5\" width=\"17\" height=\"15.5\" rx=\"2.5\"/><path d=\"M3.5 10h17M8 3v4M16 3v4\"/></svg>',\n trash:'<svg")
rep('My Saved GreenForks</h1>', 'Want to Go</h1>')
rep("You haven't saved any restaurants yet. Tap the bookmark on any listing to keep it here.", "Places you want to try go here. Tap the bookmark on any listing to add it.")
rep("""<button class="btn" data-tab="saved">Saved GreenForks</button>""",
    """<button class="btn" data-tab="saved">Want to go</button><button class="btn ghost" data-tab="refer">Invite friends to GreenFork</button>""")
rep("</div>${nav('refer')}`};", "</div>${nav('profile')}`};")
rep("const FORM_SCREENS=['signupForm','login','profile','recommend','certify','certify2','location','review'];",
    "const FORM_SCREENS=['signupForm','login','profile','recommend','certify','certify2','location','review','plan','newplan'];")

# ---------- listing page: share, make a plan, perk, crowd signal, website + directions ----------
rep("""<div class="sticky-cta"><button class="save" data-save="${r.id}" aria-label="${isSaved(r.id)?'Remove from':'Add to'} saved">${isSaved(r.id)?SV.bmf:SV.bm}</button>${/^https?:\\/\\//.test(r.web||'')?`<a class="btn" href="${esc(r.web)}" target="_blank" rel="noopener noreferrer" style="flex:1;text-decoration:none">Visit Website</a>`:`<a class="btn" href="https://www.google.com/maps/search/?api=1&query=${encodeURIComponent([r.name,r.addr||mOf(r)].join(' '))}" target="_blank" rel="noopener noreferrer" style="flex:1;text-decoration:none">Get Directions</a>`}</div></div>`};""",
    """<div class="sticky-cta"><button class="save" data-save="${r.id}" aria-label="${isSaved(r.id)?'Remove from':'Add to'} want to go">${isSaved(r.id)?SV.bmf:SV.bm}</button><button class="save" data-pact="share" data-rid="${r.id}" aria-label="Share this listing">${SV.share}</button><button class="btn" data-pact="plan" data-rid="${r.id}" style="flex:1">Make a Plan</button></div></div>`};""")
rep("""${r.web?`<p class="fine" style="margin-top:14px;user-select:all">${esc(r.web)}</p>`:''}""",
    """<div class="linkrow">${/^https?:\\/\\//.test(r.web||'')?`<a href="${esc(r.web)}" target="_blank" rel="noopener noreferrer" data-weblog="${r.id}">Visit website</a>`:''}<a href="https://www.google.com/maps/search/?api=1&query=${encodeURIComponent([r.name,r.addr||mOf(r)].join(' '))}" target="_blank" rel="noopener noreferrer">Get directions</a></div>""")
rep("""<h3 style="font-size:17px;margin-top:20px">About</h3>""",
    """${r.perk?`<div class="ribbon perk"><span class="perk-k">GreenFork perk</span><div><b>${esc(r.perk)}</b><br>Show this listing when you order.</div></div>`:''}${socialLine(r)}
   <h3 style="font-size:17px;margin-top:20px">About</h3>""")
rep("""${DB.admin?`<button class="link" data-act="rmlisting\"""",
    """${(DB.admin||(DB.uid&&r.claimed_by===DB.uid))?`<button class="link" data-pact="insights" data-rid="${r.id}" style="display:block;margin:12px auto 0">See listing insights</button>`:''}${DB.admin?`<button class="link" data-act="rmlisting\"""")
rep("""V.detail=()=>{const r=R.find(x=>x.id===params.id); if(!r) return""",
    """V.detail=()=>{const r=R.find(x=>x.id===params.id); if(!r&&!DB.ready) return `<div class="screen">${top({home:true})}<div class="notice">Loading…</div></div>`; if(!r) return""")

# ---------- Add tab: insights for approved restaurants ----------
rep("""${a.status==='approved'&&a.restaurantId?`<button class="link" data-open="${a.restaurantId}">View listing</button>`:''}""",
    """${a.status==='approved'&&a.restaurantId?`<div class="rowlinks"><button class="link" data-open="${a.restaurantId}">View listing</button><button class="link" data-pact="insights" data-rid="${a.restaurantId}">See insights</button></div>`:''}""")

# ---------- certification: optional diner perk ----------
rep("""   ${df('about','Describe your restaurant',{req:1,area:3,ph:'What you serve and what makes you different'})}""",
    """   ${df('about','Describe your restaurant',{req:1,area:3,ph:'What you serve and what makes you different'})}
   ${df('perk','Perk for GreenFork diners (optional)',{ph:'Free dessert with any entrée'})}
   <p class="fine" style="text-align:left;margin:-6px 0 0">Shown on your listing once you're verified. Change it anytime by updating your application.</p>""")
rep("""const row={id:rid,name:a.name,""", """const row={id:rid,perk:String(a.perk||'').slice(0,140),name:a.name,""")

# ---------- home: "Did you go?" and next plan ----------
rep("""  ${dataNote()}
  ${sp?`<div class="sect"><h3>Featured Spotlight</h3></div>""",
    """  ${dataNote()}${planCards()}
  ${sp?`<div class="sect"><h3>Featured Spotlight</h3></div>""")

# ---------- logout clears plans ----------
rep("MYAPPS=[]; MYVOTES={}; APPS=[];", "MYAPPS=[]; MYVOTES={}; APPS=[]; MYPLANS=[]; PLAN=null;")

# ---------- deep links: /r/<listing>, /p/<plan>, ?go=<tab> ----------
rep("if(S.user||S.skipped){ stack=['home']; }",
    """if(S.user||S.skipped){ stack=['home']; }
{ const m=location.pathname.match(/^(?:\\/app)?\\/(r|p)\\/([A-Za-z0-9_-]{1,80})\\/?$/); const q=new URLSearchParams(location.search);
  if(m&&m[1]==='r'){ stack=['home','detail']; params={id:m[2]}; logEvent(m[2],'view'); }
  else if(m&&m[1]==='p'){ stack=['home','plan']; params={token:m[2]}; }
  else if(q.get('go')&&TABS.includes(q.get('go'))){ stack=[q.get('go')]; }
  else if(q.get('go')==='certify'){ stack=['home','add']; setTimeout(()=>extraAct({act:'startcert'}),0); }
  if(m||q.get('go')) history.replaceState(null,'',(m?location.pathname.replace(/^(?:\\/app)?\\/(r|p)\\//,'/app/$1/'):'/app/')); }""")

# ---------- new screens and behavior ----------
NEW = open(__file__.replace('patch_plans.py', 'plans_block.js'), encoding='utf-8').read()
rep("function markJump(){}", "function markJump(){}\n" + NEW)

# ---------- styles ----------
CSS = """
/* plans, sharing, perks, insights */
.linkrow{display:flex;gap:18px;justify-content:center;margin-top:16px}
.linkrow a{color:var(--forest-text);font-size:14px;font-weight:500}
.rowlinks{display:flex;gap:14px}
.perk{background:var(--chip);color:var(--ink)}
.perk-k{flex:none;font-size:10.5px;font-weight:700;letter-spacing:.08em;text-transform:uppercase;background:var(--lime);color:var(--on-lime);border-radius:6px;padding:4px 7px}
.crowd{margin-top:12px;font-size:13.5px;color:var(--muted)}
.crowd b{color:var(--forest-text)}
.plancard{display:flex;gap:12px;align-items:center;background:var(--chip);border:0;border-radius:14px;padding:12px 14px;width:100%;text-align:left;margin-top:10px}
.plancard .k{font-size:11px;font-weight:700;letter-spacing:.08em;text-transform:uppercase;color:var(--forest-text)}
.plancard strong{display:block;font-size:15.5px}
.plancard small{color:var(--muted);font-size:12.5px}
.plancard .cal{flex:none;width:46px;height:50px;border-radius:10px;background:var(--surface);display:flex;flex-direction:column;align-items:center;justify-content:center;line-height:1}
.plancard .cal b{font-size:19px;color:var(--forest-text)}
.plancard .cal span{font-size:10px;text-transform:uppercase;letter-spacing:.06em;color:var(--muted);margin-bottom:3px}
.kicker{font-size:11px;font-weight:700;letter-spacing:.14em;text-transform:uppercase;color:var(--muted);text-align:center}
.when{text-align:center;font-size:15px;margin-top:6px}
.who{display:flex;flex-direction:column;gap:6px}
.who div{display:flex;justify-content:space-between;align-items:center;background:var(--card);border-radius:10px;padding:9px 12px;font-size:14.5px}
.who .st{font-size:12px;font-weight:600;color:var(--forest-text)}
.who .st.maybe{color:var(--muted)}.who .st.out{color:var(--muted);text-decoration:line-through}
.rsvp{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.rsvp button{border:1px solid var(--line);background:var(--card);border-radius:12px;padding:11px 4px;font-size:14px;font-weight:600;color:var(--ink)}
.rsvp button.on{background:var(--forest);border-color:var(--forest);color:#fff}
.optrow{display:flex;gap:8px;flex-wrap:wrap}
.optrow label{flex:1;min-width:0}
.optrow input{position:absolute;opacity:0;pointer-events:none}
.optrow span{display:block;text-align:center;border:1px solid var(--line);background:var(--card);border-radius:10px;padding:10px 4px;font-size:14px}
.optrow input:checked+span{background:var(--forest);border-color:var(--forest);color:#fff}
.optrow input:focus-visible+span{outline:2px solid var(--leaf);outline-offset:2px}
.tiles{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:14px}
.tiles div{background:var(--card);border-radius:14px;padding:14px}
.tiles b{display:block;font-size:26px;font-weight:600;color:var(--forest-text);font-variant-numeric:tabular-nums;line-height:1.1}
.tiles small{color:var(--muted);font-size:12.5px}
.quote{background:var(--card);border-radius:12px;padding:10px 12px;font-size:14px;margin-top:8px}
"""
rep("</style>", CSS + "</style>")
open(dst, 'w', encoding='utf-8').write(s)
print('ok')
