/* ---------- plans with friends, sharing, check-ins, insights ---------- */
let MYPLANS=[], PLAN=null, PLAN_LOADING=null, SOCIAL={}, INSIGHTS={};
const rpc=(fn,args)=>must(DB.sb.rpc(fn,args||{}));
function guestKey(){ let k=''; try{ k=localStorage.getItem('gf_guest')||''; }catch(e){}
  if(k.length<32){ k=[...crypto.getRandomValues(new Uint8Array(16))].map(b=>b.toString(16).padStart(2,'0')).join(''); try{ localStorage.setItem('gf_guest',k); }catch(e){} } return k; }
function guestName(v){ try{ if(v!==undefined) localStorage.setItem('gf_guest_name',v); return localStorage.getItem('gf_guest_name')||''; }catch(e){ return v||''; } }
function logEvent(id,kind){ if(DB.sb&&id) DB.sb.rpc('log_event',{p_restaurant_id:id,p_kind:kind}).then(()=>{},()=>{}); }
const planURL=t=>location.origin+'/p/'+t, listingURL=id=>location.origin+'/r/'+id;
async function shareLink(url,title,text){
  if(navigator.share){ try{ await navigator.share({title,text,url}); return true; }catch(e){ if(e&&e.name==='AbortError') return false; } }
  try{ await navigator.clipboard.writeText(url); toast('Link copied. Paste it into a text or group chat.'); return true; }
  catch(e){ window.prompt('Copy this link:',url); return true; } }
const fmtWhen=iso=>{ if(!iso) return 'Date to be decided'; const d=new Date(iso);
  return d.toLocaleDateString('en-US',{weekday:'long',month:'long',day:'numeric'})+' at '+d.toLocaleTimeString('en-US',{hour:'numeric',minute:'2-digit'}); };
const isPast=iso=>iso&&new Date(iso).getTime()<Date.now();
const calChip=iso=>{ if(!iso) return `<div class="cal"><span>Date</span><b>?</b></div>`; const d=new Date(iso); return `<div class="cal"><span>${d.toLocaleDateString('en-US',{month:'short'})}</span><b>${d.getDate()}</b></div>`; };
const restName=id=>(R.find(x=>x.id===id)||{}).name||'a GreenFork spot';

async function loadPlans(){ if(!DB.sb||!DB.uid){ MYPLANS=[]; return; } try{ MYPLANS=await rpc('my_plans')||[]; }catch(e){ MYPLANS=[]; } }
{ const _lm=loadMine; loadMine=async function(){ await _lm(); await loadPlans(); }; }
{ const _go=go; go=function(n,p){ _go(n,p); if(n==='detail'&&p&&p.id) logEvent(p.id,'view'); }; }
{ const _ts=toggleSave; toggleSave=function(id){ const adding=!isSaved(id); _ts(id); if(adding) logEvent(id,'save'); }; }
{ const _init=initData; initData=async function(){ await _init(); const cur=stack[stack.length-1];
    if(cur==='detail'&&params.id) logEvent(params.id,'view');
    if(cur==='plan'&&params.token&&(!PLAN||PLAN.token!==params.token)) loadPlan(params.token); else if(cur==='plan') render(true); }; }

async function loadPlan(token){ if(!DB.sb||PLAN_LOADING===token) return; PLAN_LOADING=token;
  try{ const p=await rpc('get_plan',{p_token:token,p_guest_key:guestKey()}); PLAN=p?{...p,token}:{token,missing:true}; }
  catch(e){ PLAN={token,error:true}; }
  PLAN_LOADING=null; if(stack[stack.length-1]==='plan'&&params.token===token) render(true); }

function socialLine(r){ if(!DB.sb) return ''; const s=SOCIAL[r.id];
  if(s===undefined){ SOCIAL[r.id]=null; rpc('listing_social',{p_restaurant_id:r.id}).then(v=>{ SOCIAL[r.id]=v||{}; if(stack[stack.length-1]==='detail'&&params.id===r.id) render(true); },()=>{ SOCIAL[r.id]={}; }); return ''; }
  if(!s||!(s.went||s.plans)) return '';
  const bits=[]; if(s.plans) bits.push(`<b>${s.plans}</b> GreenFork plan${s.plans===1?'':'s'} made here`);
  if(s.went) bits.push(`<b>${s.went}</b> diner${s.went===1?'':'s'} checked in`); if(s.rated) bits.push(`<b>${Math.round(100*s.lived_up/s.rated)}%</b> said it lived up to its score`);
  return `<p class="crowd">${bits.join(' · ')}</p>`; }

function planCards(){ if(!DB.uid||!MYPLANS.length) return '';
  const due=MYPLANS.find(p=>isPast(p.starts_at)&&!p.checked_in&&Date.now()-new Date(p.starts_at).getTime()<21*864e5);
  const next=MYPLANS.filter(p=>p.starts_at&&!isPast(p.starts_at)).sort((a,b)=>new Date(a.starts_at)-new Date(b.starts_at))[0];
  return (due?`<button class="plancard" data-pact="openplan" data-token="${esc(due.token)}">${calChip(due.starts_at)}<div><div class="k">Did you go?</div><strong>${esc(restName(due.restaurant_id))}</strong><small>Tell us how it went. It takes 20 seconds and helps keep scores honest.</small></div></button>`:'')
   +(next?`<button class="plancard" data-pact="openplan" data-token="${esc(next.token)}">${calChip(next.starts_at)}<div><div class="k">Your next plan</div><strong>${esc(next.title||restName(next.restaurant_id))}</strong><small>${esc(fmtWhen(next.starts_at))} · ${next.going} going</small></div></button>`:''); }

V.plans=()=>{ if(!DB.uid) return `<div class="screen with-nav">${top({back:false,home:true})}<div style="margin-top:8px">${markPlate(96)}</div>
  <h1 class="title" style="margin-top:14px">Plans worth making</h1><p class="sub" style="font-size:15px">Pick a spot, invite friends with a link, and see who's in. Friends don't need an account to say yes.</p>
  <div class="grow"></div><div class="stack"><button class="btn" data-go="signup">Create a Free Account</button><button class="btn dark" data-go="login">Log In</button></div></div>${nav('plans')}`;
  const up=MYPLANS.filter(p=>!isPast(p.starts_at)).sort((a,b)=>new Date(a.starts_at||8.64e15)-new Date(b.starts_at||8.64e15)), past=MYPLANS.filter(p=>isPast(p.starts_at));
  const row=p=>`<button class="plancard" data-pact="openplan" data-token="${esc(p.token)}">${calChip(p.starts_at)}<div style="min-width:0"><div class="k">${isPast(p.starts_at)?(p.checked_in?'Checked in':'Did you go?'):(p.is_owner?'Hosting':'Going')}</div><strong>${esc(p.title||restName(p.restaurant_id))}</strong><small>${esc(fmtWhen(p.starts_at))} · ${p.going} going</small></div></button>`;
  return `<div class="screen with-nav">${top({back:false,home:true})}<h1 class="title">Your Plans</h1>
  <p class="sub">Find a spot, tap <b>Make a Plan</b>, and send the link to your friends.</p>
  ${up.length?`<div class="sect"><h3>Coming up</h3></div>${up.map(row).join('')}`:`<div class="empty">No plans yet.<br><br><button class="btn" data-go="results">Find a spot</button></div>`}
  ${past.length?`<div class="sect"><h3>Past plans</h3></div>${past.slice(0,12).map(row).join('')}`:''}
  </div>${nav('plans')}`; };

V.newplan=()=>{ const r=R.find(x=>x.id===params.rid); if(!r) return `<div class="screen">${top({home:true})}<div class="empty">Pick a spot first.</div></div>`;
  const d=new Date(Date.now()+864e5); const ds=d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');
  return `<div class="screen">${top()}<div class="kicker">Make a plan</div><h1 class="title" style="margin-top:6px">${esc(r.name)}</h1>
  <p class="sub">${esc([r.hood,mOf(r)].filter(Boolean).join(' · '))}</p>
  <form id="planform" class="stack" style="margin-top:18px" novalidate>
   <div class="field"><label for="pl-title">Name your plan</label><input class="input" id="pl-title" maxlength="80" placeholder="Dinner at ${esc(r.name)}"></div>
   <div class="row2"><div class="field"><label for="pl-date">Date</label><input class="input" id="pl-date" type="date" value="${ds}"></div>
   <div class="field"><label for="pl-time">Time</label><input class="input" id="pl-time" type="time" value="19:00"></div></div>
   <div class="field"><label for="pl-note">Note for friends</label><textarea class="input" id="pl-note" rows="2" maxlength="300" placeholder="Optional. Birthday dinner for Sam!"></textarea></div>
   <div class="err" id="plerr"></div><button class="btn" type="submit">Create Plan &amp; Invite Friends</button></form></div>`; };

V.plan=()=>{ const P=PLAN;
  if(!P||P.token!==params.token){ if(DB.sb) loadPlan(params.token); return `<div class="screen">${top({home:true})}<div class="notice">Loading the plan…</div></div>`; }
  if(P.missing||P.error) return `<div class="screen">${top({home:true})}<div class="empty">${P.missing?'This plan link isn\'t valid anymore. Ask your friend to send it again.':'The plan couldn\'t load. Check your connection and try again.'}<br><br><button class="btn" data-go="home">Explore GreenFork</button></div></div>`;
  const r=R.find(x=>x.id===P.restaurant_id); const past=isPast(P.starts_at); const me=(P.members||[]).find(m=>m.id===P.me);
  const going=(P.members||[]).filter(m=>m.status==='in').length; const ST={in:'Going',maybe:'Maybe',out:"Can't make it"};
  const pick=R.filter(x=>r&&mOf(x)===mOf(r)&&x.id!==P.restaurant_id&&!(P.stops||[]).some(s=>s.restaurant_id===x.id));
  return `<div class="screen">${top({home:true})}<div class="kicker">${P.host?esc(P.host)+'\'s plan':'A plan'}</div>
  <h1 class="title" style="margin-top:6px">${esc(P.title||('Dinner at '+(r?r.name:'a GreenFork spot')))}</h1>
  <p class="when">${esc(fmtWhen(P.starts_at))}</p>${P.note?`<p class="sub" style="font-size:15px">“${esc(P.note)}”</p>`:''}
  <div class="list" style="margin-top:16px">${r?cardHTML(r):''}</div>
  ${(P.stops||[]).length?`<div class="sect"><h3>Also on the plan</h3></div><div class="list">${P.stops.map(s=>{const x=R.find(y=>y.id===s.restaurant_id); return x?`<div>${cardHTML(x)}<p class="fine" style="text-align:left;margin:4px 4px 0">Added by ${esc(s.added_by)}</p></div>`:''}).join('')}</div>`:''}
  <div class="sect"><h3>Who's coming</h3><span class="meta">${going} going</span></div>
  <div class="who">${(P.members||[]).map(m=>`<div><span>${esc(m.name)}${m.id===P.me?' (you)':''}</span><span class="st ${m.status}">${ST[m.status]}</span></div>`).join('')}</div>
  ${!past?`<div class="sect"><h3>${me?'Your answer':'Are you in?'}</h3></div>
   ${!me&&!DB.uid?`<div class="field" style="margin-bottom:10px"><label for="pl-name">Your name</label><input class="input" id="pl-name" maxlength="40" autocomplete="given-name" value="${esc(guestName())}" placeholder="First name"></div>`:''}
   <div class="rsvp">${['in','maybe','out'].map(s=>`<button class="${me&&me.status===s?'on':''}" data-pact="rsvp" data-s="${s}">${s==='in'?"I'm in":s==='maybe'?'Maybe':"Can't make it"}</button>`).join('')}</div>
   <div class="err" id="rsvperr"></div>
   ${me&&pick.length?`<div class="sect"><h3>Suggest a stop</h3></div><div class="linkline"><select class="input" id="pl-stop" aria-label="Pick a GreenFork spot"><option value="">Pick a GreenFork spot nearby</option>${pick.map(x=>`<option value="${x.id}">${esc(x.name)} · ${esc(x.hood||tOf(x))}</option>`).join('')}</select><button class="btn" style="width:auto;padding:0 16px;font-size:15px" data-pact="addstop">Add</button></div>`:''}
   <button class="btn dark" style="margin-top:20px" data-pact="invite">Invite Friends</button>`
  :me?(P.checked_in?`<div class="notice" style="margin-top:18px"><b>Thanks for checking in!</b> Your answer helps keep GreenFork scores honest.</div>`
   :`<div class="sect"><h3>Did you go?</h3></div>
   <form id="ckform" class="stack" novalidate>
    <div class="optrow" role="radiogroup" aria-label="Did you go?">${[['yes','We went'],['no',"We didn't"]].map(([v,l])=>`<label><input type="radio" name="ck-went" value="${v}"><span>${l}</span></label>`).join('')}</div>
    <div class="field"><label>Was it still open?</label><div class="optrow">${[['yes','Yes'],['no','No, it closed']].map(([v,l])=>`<label><input type="radio" name="ck-open" value="${v}"><span>${l}</span></label>`).join('')}</div></div>
    <div class="field"><label>Did it live up to its GreenFork score?</label><div class="optrow">${[['yes','Yes'],['mostly','Mostly'],['no','No']].map(([v,l])=>`<label><input type="radio" name="ck-lived" value="${v}"><span>${l}</span></label>`).join('')}</div></div>
    <div class="field"><label for="ck-comment">Anything we should know?</label><textarea class="input" id="ck-comment" rows="2" maxlength="500" placeholder="Optional. The staff told us they compost everything."></textarea></div>
    <div class="err" id="ckerr"></div><button class="btn" type="submit">Send</button></form>`)
  :`<div class="notice" style="margin-top:18px">This plan has already happened.</div>`}
  ${!DB.uid?`<div class="notice" style="margin-top:20px"><b>New to GreenFork?</b> It helps you find restaurants that source locally, treat staff fairly and give back. <button class="link" data-go="signup">Create a free account</button> to save places and make your own plans.</div>`:''}
  </div>`; };

V.insights=()=>{ const r=R.find(x=>x.id===params.rid); const I=INSIGHTS[params.rid];
  if(I===undefined){ INSIGHTS[params.rid]=null; rpc('restaurant_insights',{p_restaurant_id:params.rid}).then(v=>{INSIGHTS[params.rid]=v;},()=>{INSIGHTS[params.rid]={error:true};}).then(()=>{ if(stack[stack.length-1]==='insights') render(true); }); }
  const body=!I?'<div class="notice">Loading…</div>':I.error?'<div class="notice">Insights are only available to the restaurant that claimed this listing.</div>'
   :`<div class="tiles">${[['views','Listing views'],['saves','Added to want to go'],['plan_adds','Added to plans'],['checkins','Diners checked in'],['website','Website clicks'],['shares','Times shared']].map(([k,l])=>`<div><b>${I[k]||0}</b><small>${l}</small></div>`).join('')}</div>
    ${I.rated?`<div class="notice" style="margin-top:14px"><b>${Math.round(100*I.lived_up/I.rated)}%</b> of diners who checked in said you lived up to your GreenFork score (${I.rated} answer${I.rated===1?'':'s'}).</div>`:''}
    ${I.closed_reports?`<div class="notice" style="margin-top:10px">${I.closed_reports} diner${I.closed_reports===1?'':'s'} said you were closed when they visited. Check that your hours are up to date.</div>`:''}
    ${(I.comments||[]).length?`<div class="sect"><h3>What diners said</h3></div>${I.comments.map(c=>`<div class="quote">“${esc(c.text)}”</div>`).join('')}`:''}`;
  return `<div class="screen">${top({home:true})}<div class="kicker">Listing insights · last 30 days</div><h1 class="title" style="margin-top:6px">${esc(r?r.name:'Your listing')}</h1>${body}
  <p class="fine" style="margin-top:16px">GreenFork counts activity without tracking who did it.</p></div>`; };

/* plan actions */
app.addEventListener('click',async e=>{ const el=e.target.closest('[data-pact],[data-weblog]'); if(!el) return; const d=el.dataset;
  if(d.weblog){ logEvent(d.weblog,'website'); return; }
  switch(d.pact){
    case 'share': { const r=R.find(x=>x.id===d.rid); if(!r) return; if(await shareLink(listingURL(r.id),r.name+' on GreenFork',`${r.name} scores ${total(r)}/15 on GreenFork.`)) logEvent(r.id,'share'); return; }
    case 'plan': { if(!DB.uid){ toast('Create a free account to make plans. Friends you invite won\'t need one.'); return go('signup'); } return go('newplan',{rid:d.rid}); }
    case 'openplan': PLAN=null; return go('plan',{token:d.token});
    case 'invite': { const P=PLAN; if(!P) return; return shareLink(planURL(P.token),P.title||'A GreenFork plan',`Join my plan: ${P.title||'dinner at '+restName(P.restaurant_id)}, ${fmtWhen(P.starts_at)}.`); }
    case 'insights': delete INSIGHTS[d.rid]; return go('insights',{rid:d.rid});
    case 'rsvp': { const P=PLAN; const er=document.getElementById('rsvperr'); let name=DB.uid?'':guestName();
      if(!DB.uid&&!P.me){ name=((document.getElementById('pl-name')||{}).value||'').trim(); if(!name) return er.textContent='Add your first name so your friends know who\'s coming.'; guestName(name); }
      el.disabled=true;
      try{ await rpc('join_plan',{p_token:P.token,p_name:name,p_status:d.s,p_guest_key:DB.uid?null:guestKey()}); PLAN_LOADING=null; await loadPlan(P.token); loadPlans().catch(()=>{});
        toast(d.s==='in'?'You\'re in!':d.s==='maybe'?'Marked as maybe':'Thanks for letting them know'); }
      catch(err){ el.disabled=false; er.textContent='That didn\'t save. Check your connection and try again.'; } return; }
    case 'addstop': { const P=PLAN; const v=(document.getElementById('pl-stop')||{}).value; if(!v) return; el.disabled=true;
      try{ await rpc('suggest_stop',{p_token:P.token,p_restaurant_id:v,p_guest_key:DB.uid?null:guestKey()}); await loadPlan(P.token); toast('Added to the plan'); }
      catch(err){ el.disabled=false; toast('That stop couldn\'t be added.'); } return; }
  }
});
app.addEventListener('submit',async e=>{ const f=e.target;
  if(f.id==='planform'){ e.preventDefault(); const er=document.getElementById('plerr'); const btn=f.querySelector('button[type=submit]'); const r=R.find(x=>x.id===params.rid);
    const date=document.getElementById('pl-date').value, time=document.getElementById('pl-time').value||'19:00';
    if(!date) return er.textContent='Pick a date.'; const when=new Date(date+'T'+time); if(isNaN(when)) return er.textContent='Check the date and time.';
    if(when.getTime()<Date.now()-36e5) return er.textContent='Pick a date that hasn\'t passed yet.';
    btn.disabled=true;
    try{ const row=await must(DB.sb.from('plans').insert({restaurant_id:r.id,title:document.getElementById('pl-title').value.trim().slice(0,80),
        note:document.getElementById('pl-note').value.trim().slice(0,300),starts_at:when.toISOString()}).select('token').single());
      await loadPlans(); PLAN=null; stack=['plans']; go('plan',{token:row.token}); toast('Plan created. Now invite your friends.'); }
    catch(err){ btn.disabled=false; er.textContent=writeErr(err); } return; }
  if(f.id==='ckform'){ e.preventDefault(); const P=PLAN; const er=document.getElementById('ckerr'); const val=n=>(f.querySelector(`input[name=${n}]:checked`)||{}).value||'';
    if(!val('ck-went')) return er.textContent='Tell us whether you went.';
    const btn=f.querySelector('button[type=submit]'); btn.disabled=true;
    try{ await rpc('submit_checkin',{p_token:P.token,p_went:val('ck-went')==='yes',p_still_open:val('ck-open')?val('ck-open')==='yes':null,p_lived_up:val('ck-lived'),
        p_comment:(document.getElementById('ck-comment').value||'').trim(),p_guest_key:DB.uid?null:guestKey()});
      delete SOCIAL[P.restaurant_id]; await loadPlan(P.token); loadPlans().catch(()=>{}); toast('Thanks for checking in!'); }
    catch(err){ btn.disabled=false; er.textContent='That didn\'t save. Check your connection and try again.'; } }
});
