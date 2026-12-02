
/* ================= CHALET PLANNER: move furniture, add pieces, outlets and wiring =================
   All positions in inches. Saved on the phone in localStorage; "Copy layout" gives the same data as text. */
(function(){
var KEY='chalet-planner-3d-v1', CORD=72, LIMIT=1440, FY={main:0,loft:LF};
var BOUND={main:[0,0,210,234],loft:[0,0,210,132.5]};
var FIX={main:[[0,68,26,71.5,'the closet wall'],[26,0,27.5,68,'the closet doors'],[124,0,210,25,'the kitchen counter'],[185,25,210,74,'the sink counter'],[180,74.5,210,101.5,'the fridge'],[124,100,210,104.5,'the kitchen wall'],[178,104.5,210,205.5,'the stairs'],[0,76,2.8,232,'the baseboard heater'],[4,231,104,234,'the baseboard heater']],
  loft:[[151,0,210,104,'the bathroom'],[126.5,0,151,70,'the closet'],[137,104.5,210,136.5,'the stair opening'],[0,132.5,137,136.5,'the half wall'],[0,2,2.8,57,'the baseboard heater']]};
var SIDE={main:{xm:'sofa wall',xp:'stairs side',zm:'back wall',zp:'front wall'},loft:{xm:'end wall',xp:'closet side',zm:'back wall',zp:'half wall'}};
/* inside faces of walls an outlet can sit on: x1,z1,x2,z2, then the direction the face points */
var WALLS={main:[[0,0,210,0,0,1],[0,234,210,234,0,-1],[0,0,0,234,1,0],[210,0,210,234,-1,0],[0,71.5,26,71.5,0,1],[27.5,0,27.5,68,1,0],[124,104.5,178,104.5,0,1]],
  loft:[[0,0,126.5,0,0,1],[0,0,0,132.5,1,0],[126.5,0,126.5,70,-1,0],[126.5,70,151,70,0,1],[151,70,151,104,-1,0],[151,104,210,104,0,1],[151.5,0,151.5,104,1,0],[0,132.5,137,132.5,0,-1]]};
var FIXLOAD=[['Living room wall AC','main',118,234,900],['Loft wall AC','loft',0,20,700],['Fridge','main',195,88,150]];
var KIND={outlet:'Outlet',gfci:'GFCI outlet',data:'Phone / data jack',cable:'TV / cable jack',sw:'Light switch'};
/* outlets read off Michael's move-in photos; guess:true where the photo only half shows it */
function O(f,x,z,h,k,l,g){ return {id:'o'+Math.random().toString(36).slice(2,9),floor:f,x:x,z:z,h:h,kind:k,label:l,guess:!!g}; }
function defOutlets(){ return [
  O('main',92,0,14,'gfci','Dining wall, by the kitchen'),O('main',7,71.5,14,'outlet','Closet side wall'),
  O('main',172,25,44,'outlet','Kitchen counter, back'),O('main',210,32,44,'gfci','Kitchen counter, by the sink'),O('main',210,88,40,'outlet','Behind the fridge',true),
  O('main',160,104.5,14,'outlet','Stair wall, TV corner'),O('main',160,104.5,48,'sw','Light switch, stair wall'),
  O('main',150,234,14,'outlet','Front wall, left of the AC'),O('main',166,234,48,'sw','Switches by the front door'),
  O('main',30,234,14,'outlet','Front wall, sofa corner'),O('main',6,234,14,'outlet','Front wall, in the corner'),
  O('loft',0,71,12,'outlet','End wall, under the window'),O('loft',0,91,12,'outlet','End wall, desk side'),O('loft',58,0,14,'outlet','Back wall, behind the bed'),
  O('loft',135,70,12,'data','Phone / data jack'),O('loft',151.5,62,44,'outlet','Bathroom, beside the door',true) ]; }

var S={p:{},add:[],out:null};
try{ var raw=JSON.parse(localStorage.getItem(KEY)||'null'); if(raw&&raw.p){ S=raw; } }catch(e){}
if(!S.out){ S.out=defOutlets(); }
function save(){ try{ localStorage.setItem(KEY,JSON.stringify(S)); }catch(e){} }
function fmt(v){ v=Math.max(0,Math.round(v)); var f=Math.floor(v/12), i=v-f*12; return f?f+"′ "+i+"″":i+"″"; }
function nm(n){ return 'the '+(n.length>1&&n[1]===n[1].toLowerCase()&&n[1]!==' '?n[0].toLowerCase()+n.slice(1):n); }
function esc(s){ return String(s==null?'':s).replace(/[&<>"]/g,function(c){ return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]; }); }

/* ---------- pieces: state, footprints, bumps, clearances ---------- */
function rec(P){ if(P.added){ return null; } return S.p[P.id]||(S.p[P.id]={}); }
function store(P){ if(P.added){ var a=S.add.filter(function(q){ return q.id===P.id; })[0]; if(a){ a.x=P.x; a.z=P.z; a.r=P.r; a.floor=P.floor; a.name=P.name; a.watts=P.watts; } } else { var r=rec(P); r.x=P.x; r.z=P.z; r.r=P.r; r.gone=P.gone; r.floor=P.floor; r.name=P.name; r.watts=P.watts; } save(); }
function place(P){ var par=P.floor==='loft'?F1:F0; if(P.wrap.parent!==par){ par.add(P.wrap); } P.wrap.position.set(P.x,0,P.z); P.wrap.rotation.y=-P.r*Math.PI/180; P.wrap.visible=!P.gone; }
function rects(P){ var a=P.r*Math.PI/180, c=Math.cos(a), s=Math.sin(a);
  return P.fp.map(function(f){ var xs=[],zs=[]; [[f[0],f[1]],[f[2],f[1]],[f[0],f[3]],[f[2],f[3]]].forEach(function(q){ var x=q[0]-P.base[0], z=q[1]-P.base[1]; xs.push(P.x+x*c-z*s); zs.push(P.z+x*s+z*c); }); return [Math.min.apply(0,xs),Math.min.apply(0,zs),Math.max.apply(0,xs),Math.max.apply(0,zs)]; }); }
function hull(P){ var R=rects(P), h=[1e9,1e9,-1e9,-1e9]; R.forEach(function(r){ h=[Math.min(h[0],r[0]),Math.min(h[1],r[1]),Math.max(h[2],r[2]),Math.max(h[3],r[3])]; }); return h; }
function hit(a,b){ return a[0]<b[2]-.5&&a[2]>b[0]+.5&&a[1]<b[3]-.5&&a[3]>b[1]+.5; }
function live(f){ return LIST.filter(function(P){ return !P.gone&&P.floor===f; }); }
function tucks(a,b){ var n=a.name, m=b.name; return (/chair|stool/i.test(n)&&/table|desk/i.test(m))||(/chair|stool/i.test(m)&&/table|desk/i.test(n)); }
function clashes(P){ var out=[], R=rects(P);
  if(P.kind==='rug'){ return out; }
  FIX[P.floor].forEach(function(f){ if(R.some(function(r){ return hit(r,f); })&&out.indexOf(f[4])<0){ out.push(f[4]); } });
  if(P.kind!=='wall'){ live(P.floor).forEach(function(Q){ if(Q===P||Q.kind==='rug'||Q.kind==='wall'||tucks(P,Q)){ return; } var R2=rects(Q); if(R.some(function(a){ return R2.some(function(b){ return hit(a,b); }); })){ out.push(nm(Q.name)); } }); }
  var h=hull(P), B=BOUND[P.floor]; if(h[0]<B[0]-.5||h[1]<B[1]-.5||h[2]>B[2]+.5||h[3]>B[3]+.5){ out.push('the wall'); }
  return out; }
function clamp(P){ var h=hull(P), B=BOUND[P.floor];
  if(h[2]-h[0]<B[2]-B[0]){ if(h[0]<B[0]){ P.x+=B[0]-h[0]; } else if(h[2]>B[2]){ P.x-=h[2]-B[2]; } }
  if(h[3]-h[1]<B[3]-B[1]){ if(h[1]<B[1]){ P.z+=B[1]-h[1]; } else if(h[3]>B[3]){ P.z-=h[3]-B[3]; } } }
function clearances(P){ var A=hull(P), B=BOUND[P.floor], S2=SIDE[P.floor], r={xm:[A[0]-B[0],'the '+S2.xm],xp:[B[2]-A[2],'the '+S2.xp],zm:[A[1]-B[1],'the '+S2.zm],zp:[B[3]-A[3],'the '+S2.zp]};
  var obs=FIX[P.floor].map(function(f){ return [f[0],f[1],f[2],f[3],f[4]]; });
  live(P.floor).forEach(function(Q){ if(Q!==P&&Q.kind!=='rug'&&Q.kind!=='wall'){ rects(Q).forEach(function(q){ obs.push([q[0],q[1],q[2],q[3],nm(Q.name)]); }); } });
  obs.forEach(function(o){ var zo=o[1]<A[3]-.5&&o[3]>A[1]+.5, xo=o[0]<A[2]-.5&&o[2]>A[0]+.5;
    if(zo&&o[2]<=A[0]+.5&&A[0]-o[2]<r.xm[0]){ r.xm=[A[0]-o[2],o[4]]; } if(zo&&o[0]>=A[2]-.5&&o[0]-A[2]<r.xp[0]){ r.xp=[o[0]-A[2],o[4]]; }
    if(xo&&o[3]<=A[1]+.5&&A[1]-o[3]<r.zm[0]){ r.zm=[A[1]-o[3],o[4]]; } if(xo&&o[1]>=A[3]-.5&&o[1]-A[3]<r.zp[0]){ r.zp=[o[1]-A[3],o[4]]; } });
  return r; }

/* ---------- outlets ---------- */
function snap(o,x,z){ var best=null; WALLS[o.floor].forEach(function(w){ var dx=w[2]-w[0], dz=w[3]-w[1], L=dx*dx+dz*dz, t=Math.max(0,Math.min(1,((x-w[0])*dx+(z-w[1])*dz)/L)), px=w[0]+t*dx, pz=w[1]+t*dz, d=Math.hypot(px-x,pz-z); if(!best||d<best[0]){ best=[d,px,pz,w[4],w[5]]; } }); o.x=Math.round(best[1]*2)/2; o.z=Math.round(best[2]*2)/2; o.nx=best[3]; o.nz=best[4]; }
S.out.forEach(function(o){ if(o.nx===undefined){ snap(o,o.x,o.z); } });
function powered(o){ return o.kind==='outlet'||o.kind==='gfci'; }
function cordFor(P){ var A=hull(P), best=null; S.out.forEach(function(o){ if(o.floor!==P.floor||!powered(o)){ return; } var cx=Math.max(A[0],Math.min(A[2],o.x)), cz=Math.max(A[1],Math.min(A[3],o.z)), d=Math.hypot(o.x-cx,o.z-cz)+Math.max(0,o.h-6); if(!best||d<best.len){ best={o:o,len:d,from:[cx,cz]}; } }); return best; }
function nearestTo(f,x,z){ var best=null; S.out.forEach(function(o){ if(o.floor!==f||!powered(o)){ return; } var d=Math.hypot(o.x-x,o.z-z); if(!best||d<best[0]){ best=[d,o]; } }); return best&&best[1]; }
function loads(){ var L={}; function addL(o,n,w){ if(!o){ return; } (L[o.id]=L[o.id]||{w:0,n:[]}).w+=w; L[o.id].n.push(n); }
  LIST.forEach(function(P){ if(!P.gone&&P.watts>0){ var c=cordFor(P); if(c){ addL(c.o,P.name,P.watts); } } });
  FIXLOAD.forEach(function(f){ addL(nearestTo(f[1],f[2],f[3]),f[0],f[4]); }); return L; }

var OUTG={main:new T.Group(),loft:new T.Group()}, CORDG={main:new T.Group(),loft:new T.Group()}, layer=true, markers=[];
scene.add(OUTG.main); scene.add(CORDG.main); OUTG.loft.position.y=LF; CORDG.loft.position.y=LF; scene.add(OUTG.loft); scene.add(CORDG.loft);
function pb(g,w,h,d,x,y,z,c){ var m=new T.Mesh(new T.BoxGeometry(w,h,d),typeof c==='number'?M(c):c); m.position.set(x,y,z); g.add(m); return m; }
var ICON={};
function icon(kind,state){ var k=kind+state; if(ICON[k]){ return ICON[k]; } var c=document.createElement('canvas'); c.width=c.height=96; var x=c.getContext('2d');
  var col=state==='over'?'#c62f2f':kind==='sw'?'#6b7682':kind==='data'||kind==='cable'?'#2b78b8':'#d0861b';
  x.beginPath(); x.arc(48,48,state==='sel'?44:38,0,7); x.fillStyle=state==='sel'?'#1b2a3a':'#fff'; x.fill(); x.beginPath(); x.arc(48,48,state==='sel'?36:33,0,7); x.fillStyle=col; x.fill();
  x.fillStyle='#fff'; x.strokeStyle='#fff'; x.lineWidth=5; x.lineCap='round';
  if(kind==='outlet'||kind==='gfci'){ x.fillRect(37,30,6,15); x.fillRect(53,30,6,15); x.beginPath(); x.arc(48,56,5,0,7); x.fill(); if(kind==='gfci'){ x.font='700 22px system-ui,sans-serif'; x.textAlign='center'; x.fillText('G',48,82); } }
  else if(kind==='sw'){ x.beginPath(); x.moveTo(48,64); x.lineTo(56,32); x.stroke(); x.strokeRect(36,26,24,44); }
  else { x.strokeRect(34,34,28,26); x.fillRect(42,40,12,8); }
  var t=new T.CanvasTexture(c); return ICON[k]=new T.SpriteMaterial({map:t,sizeAttenuation:false,depthTest:false,transparent:true}); }
function drawOutlets(){ var L=loads(); markers=[];
  ['main','loft'].forEach(function(f){ var G2=OUTG[f]; while(G2.children.length){ G2.remove(G2.children[0]); } });
  S.out.forEach(function(o){ var g=new T.Group(), W=0xf4f3ef, D=0x2a2c30; g.position.set(o.x+o.nx*.25,o.h,o.z+o.nz*.25); g.rotation.y=Math.atan2(o.nx,o.nz); OUTG[o.floor].add(g);
    pb(g,2.9,4.6,.35,0,0,0,W);
    if(powered(o)){ [1.15,-1.15].forEach(function(y){ pb(g,.18,.55,.1,-.28,y+.15,.2,D); pb(g,.18,.55,.1,.28,y+.15,.2,D); pb(g,.2,.2,.1,0,y-.35,.2,D); }); if(o.kind==='gfci'){ pb(g,.5,.35,.12,-.4,0,.22,0xc62f2f); pb(g,.5,.35,.12,.4,0,.22,D); } }
    else if(o.kind==='sw'){ pb(g,.35,.9,.5,0,.2,.3,W); } else { pb(g,.8,.6,.12,0,0,.22,D); }
    var st=sel&&sel.o===o?'sel':(L[o.id]&&L[o.id].w>LIMIT?'over':'n'), sp=new T.Sprite(icon(o.kind,st)); sp.position.set(o.x+o.nx*4,o.h+7,o.z+o.nz*4); sp.renderOrder=30; sp.userData.oid=o.id; OUTG[o.floor].add(sp); markers.push(sp); });
  drawCords(); }
function drawCords(){ ['main','loft'].forEach(function(f){ var G2=CORDG[f]; while(G2.children.length){ var m=G2.children[0]; G2.remove(m); if(m.geometry){ m.geometry.dispose(); } } });
  LIST.forEach(function(P){ if(P.gone||!P.watts){ return; } var c=cordFor(P); if(!c){ return; } var o=c.o, col=c.len>CORD?0xd23c3c:0x2b78b8, mat=MB(col), y=.6, ex=o.x+o.nx*1.2, ez=o.z+o.nz*1.2;
    seg(CORDG[P.floor],[c.from[0],y,c.from[1]],[ex,y,ez],.45,mat); seg(CORDG[P.floor],[ex,y,ez],[ex,o.h-1.5,ez],.45,mat); }); }

/* ---------- selection, dragging, tapping ---------- */
var sel=null, helper=null, ray=new T.Raycaster(); ray.camera=cam;
function ndc(e){ var r=canvas.getBoundingClientRect(); return new T.Vector2((e.clientX-r.left)/r.width*2-1,-((e.clientY-r.top)/r.height*2-1)); }
function floorOn(f){ return f==='main'||(loftOn&&GL.visible); }
function pick(e){ ray.setFromCamera(ndc(e),cam);
  if(layer){ var ms=markers.filter(function(m){ var o=byOut(m.userData.oid); return o&&floorOn(o.floor); }), hm=ray.intersectObjects(ms,false); if(hm.length){ return {o:byOut(hm[0].object.userData.oid)}; } }
  var ws=LIST.filter(function(P){ return !P.gone&&floorOn(P.floor); }).map(function(P){ return P.wrap; }), hp=ray.intersectObjects(ws,true);
  for(var i=0;i<hp.length;i++){ var o=hp[i].object; while(o&&o.userData.pid===undefined){ o=o.parent; } if(o){ return {p:PIECES[o.userData.pid]}; } }
  return null; }
function byOut(id){ return S.out.filter(function(o){ return o.id===id; })[0]; }
function onPlane(e,y){ ray.setFromCamera(ndc(e),cam); var p=new T.Vector3(); return ray.ray.intersectPlane(new T.Plane(new T.Vector3(0,1,0),-y),p)?p:null; }
function select(s){ sel=s; if(helper){ scene.remove(helper); helper=null; }
  if(s&&s.p){ helper=new T.BoxHelper(s.p.wrap,0xd0601b); helper.material.depthTest=false; helper.renderOrder=20; scene.add(helper); }
  drawOutlets(); if(s){ openSheet(s.p?'piece':'outlet'); } else if(sheetMode==='piece'||sheetMode==='outlet'){ closeSheet(); } }
var down=null, drag=null;
window.addEventListener('pointerdown',function(e){ if(e.target!==canvas||!e.isPrimary){ return; } var h=pick(e); down={x:e.clientX,y:e.clientY,t:Date.now(),h:h};
  if(h&&sel&&((h.p&&h.p===sel.p)||(h.o&&h.o===sel.o))){ var f=h.p?h.p.floor:h.o.floor, pt=onPlane(e,FY[f]); if(pt){ controls.enabled=false; drag={p:h.p,o:h.o,off:h.p?[h.p.x-pt.x,h.p.z-pt.z]:[0,0],f:f}; } } },true);
window.addEventListener('pointermove',function(e){ if(!drag||!e.isPrimary){ return; } var pt=onPlane(e,FY[drag.f]); if(!pt){ return; }
  if(drag.p){ var P=drag.p; P.x=Math.round((pt.x+drag.off[0])*2)/2; P.z=Math.round((pt.z+drag.off[1])*2)/2; clamp(P); place(P); if(helper){ helper.update(); } helper.material.color.set(clashes(P).length?0xd23c3c:0xd0601b); drawCords(); liveInfo(); }
  else { snap(drag.o,pt.x,pt.z); drawOutlets(); } },true);
window.addEventListener('pointerup',function(e){ if(!e.isPrimary){ return; }
  if(drag){ if(drag.p){ store(drag.p); renderSheet(); } else { drag.o.guess=false; save(); drawOutlets(); renderSheet(); } drag=null; controls.enabled=true; down=null; return; }
  if(down&&e.target===canvas&&Math.hypot(e.clientX-down.x,e.clientY-down.y)<8&&Date.now()-down.t<600){ var h=down.h; if(h){ select(h); } else if(sel){ select(null); } }
  down=null; },true);
window.addEventListener('pointercancel',function(){ if(drag){ controls.enabled=true; drag=null; } down=null; },true);

/* ---------- bottom sheet ---------- */
var sheet=document.getElementById('sheet'), sheetMode=null, addFloor='main';
function openSheet(m){ sheetMode=m; sheet.hidden=false; document.body.classList.add('sheet'); renderSheet(); size(); }
function closeSheet(){ sheetMode=null; sheet.hidden=true; document.body.classList.remove('sheet'); if(sel){ sel=null; if(helper){ scene.remove(helper); helper=null; } drawOutlets(); } size(); }
function head(t){ return '<div class="sh-h"><b>'+esc(t)+'</b><button type="button" data-a="close" aria-label="Close">✕</button></div>'; }
function liveInfo(){ var el=document.getElementById('live'); if(el&&sel&&sel.p){ el.innerHTML=pieceInfo(sel.p); } }
function pieceInfo(P){ var c=clashes(P), r=clearances(P), h='';
  h+=c.length?'<div class="note bad">Bumps into '+esc(c.slice(0,3).join(', '))+(c.indexOf('the baseboard heater')>=0?'. Keep furniture 6–12″ off the heaters.':'.')+'</div>':'';
  h+='<div class="clr"><span>← '+esc(r.xm[1])+'</span><b>'+fmt(r.xm[0])+'</b><span>→ '+esc(r.xp[1])+'</span><b>'+fmt(r.xp[0])+'</b><span>↑ '+esc(r.zm[1])+'</span><b>'+fmt(r.zm[0])+'</b><span>↓ '+esc(r.zp[1])+'</span><b>'+fmt(r.zp[0])+'</b></div>';
  if(P.watts>0){ var k=cordFor(P); h+=k?'<div class="note '+(k.len>CORD?'bad':'ok')+'">Plugs into <b>'+esc(k.o.label)+'</b>'+(k.o.guess?' (spot not confirmed)':'')+', about '+fmt(k.len)+' of cord. '+(k.len>CORD?'That\'s past a normal 6 ft cord: move it closer or use one heavy-duty extension cord, not chained power strips.':'A normal cord reaches.')+'</div>':'<div class="note bad">No outlet on this floor.</div>'; }
  return h; }
function renderSheet(){ if(!sheetMode){ return; } var h='';
  if(sheetMode==='piece'&&sel&&sel.p){ var P=sel.p;
    h=head(P.name)+'<p>Drag it to move. Arrows show the clear space on each side, measured from the floor plan.</p><div id="live">'+pieceInfo(P)+'</div>';
    h+='<div class="btns"><button type="button" data-a="rot90">Turn 90°</button><button type="button" data-a="rot15">Turn 15°</button><button type="button" data-a="dup">Duplicate</button><button type="button" data-a="floor">Move to '+(P.floor==='main'?'loft':'main floor')+'</button><button type="button" class="warn" data-a="del">Remove</button></div>';
    h+='<div class="row"><label for="pName">Name</label><input id="pName" type="text" value="'+esc(P.name)+'"></div><div class="row"><label for="pW">Plugs in? Watts (0 = no)</label><input id="pW" type="number" inputmode="numeric" value="'+P.watts+'"></div><p class="mini">About '+fmt(P.w)+' × '+fmt(P.d)+', '+fmt(P.h)+' tall.</p>'; }
  else if(sheetMode==='outlet'&&sel&&sel.o){ var o=sel.o, L=loads()[o.id];
    h=head(o.label)+'<p>'+(o.guess?'I placed this one from a partial view in your photos. ':'From your move-in photos. ')+'Drag it along the wall to move it.</p>';
    if(powered(o)){ h+='<div class="note '+(L&&L.w>LIMIT?'bad':'ok')+'">'+(L?'Plugged in here: '+esc(L.n.join(', '))+'. About '+L.w+' W of '+LIMIT+' W safe on a 15 amp circuit.':'Nothing assigned to it yet.')+'</div>'; }
    h+='<div class="row"><label for="oL">Label</label><input id="oL" type="text" value="'+esc(o.label)+'"></div><div class="row"><label for="oK">Type</label><select id="oK">'+Object.keys(KIND).map(function(k){ return '<option value="'+k+'"'+(k===o.kind?' selected':'')+'>'+KIND[k]+'</option>'; }).join('')+'</select></div><div class="row"><label for="oH">Height off the floor (in)</label><input id="oH" type="number" inputmode="decimal" value="'+o.h+'"></div>';
    h+='<div class="btns">'+(o.guess?'<button type="button" data-a="conf">It\'s right here</button>':'')+'<button type="button" class="warn" data-a="odel">Delete</button></div>'; }
  else if(sheetMode==='add'){
    h=head('Add furniture')+'<p>It lands in the middle of the floor. Tap it, then drag it into place.</p><div class="btns"><button type="button" data-af="main" class="'+(addFloor==='main'?'pri':'')+'">Main floor</button><button type="button" data-af="loft" class="'+(addFloor==='loft'?'pri':'')+'">Loft</button></div><div class="grid">';
    Object.keys(CAT).forEach(function(k){ var c=CAT[k]; h+='<button type="button" data-add="'+k+'">'+esc(c[0])+(c[1]?'<small>plugs in · '+c[1]+' W</small>':'')+'</button>'; }); h+='</div>'; }
  else if(sheetMode==='power'){ var L2=loads();
    h=head('Outlets & wiring')+'<p>Outlets and switches are placed from your move-in photos. Tap one to see what\'s plugged into it, or drag it if it\'s off. Blue lines are cords; red means past a 6 ft cord.</p>';
    h+='<div class="btns"><button type="button" data-a="layer">'+(layer?'Hide outlets & cords':'Show outlets & cords')+'</button><button type="button" data-a="newo">+ Outlet</button></div>';
    var rows=LIST.filter(function(P){ return !P.gone&&P.watts>0; }).map(function(P){ return [P,cordFor(P)]; });
    h+='<table><thead><tr><th>Plugs in</th><th>Goes to</th><th class="n">Cord</th></tr></thead><tbody>'+rows.map(function(r){ var bad=!r[1]||r[1].len>CORD; return '<tr><td>'+esc(r[0].name)+'<span class="mini">'+r[0].watts+' W · '+(r[0].floor==='loft'?'loft':'main floor')+'</span></td><td>'+(r[1]?esc(r[1].o.label):'none on this floor')+'</td><td class="n"'+(bad?' style="color:#b3261e;font-weight:700"':'')+'>'+(r[1]?fmt(r[1].len):'—')+'</td></tr>'; }).join('')+'</tbody></table>';
    var over=S.out.filter(function(o){ return L2[o.id]&&L2[o.id].w>LIMIT; });
    h+=over.length?'<div class="note bad">Too much on '+over.map(function(o){ return esc(o.label)+' ('+L2[o.id].w+' W)'; }).join(', ')+'. Move something to an outlet on another wall.</div>':'<div class="note ok">No outlet is over the safe load for a 15 amp circuit.</div>';
    h+='<p><b>Wiring notes for this unit</b><br>The sofa wall has no outlets: lamps by the sofa need a cord from the front-wall outlets in the corner. The loft outlet on the back wall sits behind the bed headboard. Give the grow tent its own outlet. Keep space heaters off any outlet the grow tent or an AC uses, and don\'t run cords under rugs or across the stairs. Ask the landlord which outlets share a breaker before plugging in a heater.</p>'; }
  else if(sheetMode==='save'){ var gone=LIST.filter(function(P){ return P.gone; });
    h=head('Save & share')+'<p>Every change saves on this phone by itself. Copy the layout to keep a backup or to send it to Claude.</p><div class="btns"><button type="button" class="pri" data-a="copy">Copy layout</button><button type="button" data-a="load">Load pasted layout</button><button type="button" class="warn" data-a="reset">Start over</button></div><p id="msg"></p><textarea id="lay" aria-label="Layout as text" placeholder="Paste a copied layout here, then tap Load pasted layout"></textarea>';
    if(gone.length){ h+='<p><b>Removed</b></p><div class="btns">'+gone.map(function(P){ return '<button type="button" data-back="'+P.id+'">Put back '+esc(P.name)+'</button>'; }).join('')+'</div>'; }
    h+='<p><b>On your home screen:</b> open this page in Safari, tap Share, then “Add to Home Screen”.</p>'; }
  sheet.innerHTML=h; wireSheet(); }
function newId(){ return 'a'+Date.now().toString(36)+Math.random().toString(36).slice(2,5); }
function addPiece(a){ var src=a.src.split(':'), fn, kind, fp=null;
  if(src[0]==='cat'){ var c=CAT[src[1]]; if(!c){ return null; } fn=c[2]; kind=c[3]||''; } else { var B=PIECES[src[1]]; if(!B){ return null; } fn=B.fn; kind=B.kind; fp=B.fp; }
  var P=makePiece(a.id,a.name,a.floor,a.watts,fn,fp,kind); P.added=true; P.src=a.src; P.x=a.x; P.z=a.z; P.r=a.r||0; place(P); return P; }
function wireSheet(){
  function on(id,ev,f){ var el=document.getElementById(id); if(el){ el.addEventListener(ev,f); } }
  sheet.querySelectorAll('[data-a]').forEach(function(b){ b.addEventListener('click',function(){ var a=b.getAttribute('data-a'), P=sel&&sel.p, o=sel&&sel.o;
    if(a==='close'){ closeSheet(); return; }
    if(a==='rot90'||a==='rot15'){ P.r=(P.r+(a==='rot90'?90:15))%360; clamp(P); place(P); helper.update(); store(P); drawCords(); renderSheet(); return; }
    if(a==='dup'){ var d={id:newId(),src:P.added?P.src:'copy:'+P.id,name:P.name,floor:P.floor,x:P.x+14,z:P.z+14,r:P.r,watts:P.watts}; S.add.push(d); var N=addPiece(d); clamp(N); place(N); store(N); select({p:N}); return; }
    if(a==='floor'){ P.floor=P.floor==='main'?'loft':'main'; var B=BOUND[P.floor]; P.x=(B[0]+B[2])/2; P.z=(B[1]+B[3])/2-20; clamp(P); place(P); store(P); if(P.floor==='loft'&&!loftOn){ toggleLoft(); } select({p:P}); return; }
    if(a==='del'){ if(P.added){ S.add=S.add.filter(function(q){ return q.id!==P.id; }); P.wrap.parent.remove(P.wrap); LIST.splice(LIST.indexOf(P),1); delete PIECES[P.id]; save(); } else { P.gone=true; place(P); store(P); } select(null); closeSheet(); return; }
    if(a==='conf'){ o.guess=false; save(); renderSheet(); return; }
    if(a==='odel'){ S.out=S.out.filter(function(q){ return q!==o; }); save(); select(null); closeSheet(); return; }
    if(a==='layer'){ layer=!layer; renderSheet(); return; }
    if(a==='newo'){ var f=(current==='planLoft'||current==='loft'||current==='loft2')?'loft':'main', t=controls.target, n=O(f,t.x,t.z-(f==='loft'?LF*0:0),14,'outlet','New outlet'); snap(n,t.x,t.z); S.out.push(n); save(); layer=true; select({o:n}); return; }
    if(a==='copy'){ var tx=JSON.stringify(S), ta=document.getElementById('lay'), m=document.getElementById('msg'); ta.value=tx; function man(){ ta.focus(); ta.select(); m.textContent='Copying is blocked here. The text is selected: tap Copy.'; } if(navigator.clipboard&&navigator.clipboard.writeText){ navigator.clipboard.writeText(tx).then(function(){ m.textContent='Copied. Paste it into a note, or into the chat with Claude.'; },man); } else { man(); } return; }
    if(a==='load'){ try{ var p=JSON.parse(document.getElementById('lay').value); if(!p.p||!p.out){ throw 0; } localStorage.setItem(KEY,JSON.stringify(p)); location.reload(); }catch(e){ document.getElementById('msg').textContent='That isn\'t a Chalet layout. Paste everything you copied.'; } return; }
    if(a==='reset'){ if(b.dataset.armed){ localStorage.removeItem(KEY); location.reload(); return; } b.dataset.armed='1'; b.textContent='Tap again to reset everything'; setTimeout(function(){ delete b.dataset.armed; b.textContent='Start over'; },4000); return; }
  }); });
  sheet.querySelectorAll('[data-af]').forEach(function(b){ b.addEventListener('click',function(){ addFloor=b.getAttribute('data-af'); renderSheet(); }); });
  sheet.querySelectorAll('[data-add]').forEach(function(b){ b.addEventListener('click',function(){ var k=b.getAttribute('data-add'), c=CAT[k], B=BOUND[addFloor], d={id:newId(),src:'cat:'+k,name:c[0],floor:addFloor,x:(B[0]+B[2])/2,z:addFloor==='loft'?110:170,r:0,watts:c[1]}; S.add.push(d); var P=addPiece(d); clamp(P); place(P); store(P);
    if(addFloor==='loft'&&!loftOn){ toggleLoft(); } go(addFloor==='loft'?'planLoft':'planMain'); select({p:P}); }); });
  sheet.querySelectorAll('[data-back]').forEach(function(b){ b.addEventListener('click',function(){ var P=PIECES[b.getAttribute('data-back')]; P.gone=false; place(P); store(P); drawCords(); renderSheet(); }); });
  if(sel&&sel.p){ var P=sel.p; on('pName','input',function(){ P.name=this.value; store(P); sheet.querySelector('.sh-h b').textContent=P.name; }); on('pW','change',function(){ P.watts=Math.max(0,parseFloat(this.value)||0); store(P); drawOutlets(); renderSheet(); }); }
  if(sel&&sel.o){ var o=sel.o; on('oL','input',function(){ o.label=this.value; save(); }); on('oK','change',function(){ o.kind=this.value; save(); drawOutlets(); renderSheet(); }); on('oH','change',function(){ var v=parseFloat(this.value); if(v>=0&&v<100){ o.h=v; save(); drawOutlets(); } }); }
}
document.getElementById('addBtn').addEventListener('click',function(){ if(sel){ select(null); } addFloor=(current==='planLoft'||current==='loft'||current==='loft2')?'loft':'main'; openSheet('add'); });
document.getElementById('powBtn').addEventListener('click',function(){ if(sel){ select(null); } layer=true; openSheet('power'); });
document.getElementById('saveBtn').addEventListener('click',function(){ if(sel){ select(null); } openSheet('save'); });

/* ---------- plan views and the sheet pushing the picture up ---------- */
VIEWS.planMain={pos:[105,760,119.2],look:[105,0,118],fov:40,roof:false,orbit:true,plan:'main'};
VIEWS.planLoft={pos:[105,LF+640,67.2],look:[105,LF,66],fov:40,roof:false,orbit:true,plan:'loft'};
var baseGo=go, baseSize=size;
size=function(){ baseSize(); var w=canvas.clientWidth, h=canvas.clientHeight; if(sheetMode){ cam.setViewOffset(w,h,0,h*(VIEWS[current].orbit?.22:.3),w,h); } else { cam.clearViewOffset(); } cam.updateProjectionMatrix(); };
go=function(name){ var v=VIEWS[name]; baseGo(name);
  if(v.plan){ controls.enableRotate=false; controls.touches.ONE=T.TOUCH.PAN; controls.mouseButtons.LEFT=T.MOUSE.PAN; controls.screenSpacePanning=true; controls.minDistance=120; controls.maxDistance=1400; if(v.plan==='main'&&loftOn){ toggleLoft(); } if(v.plan==='loft'&&!loftOn){ toggleLoft(); } }
  else { controls.enableRotate=true; controls.touches.ONE=T.TOUCH.ROTATE; controls.mouseButtons.LEFT=T.MOUSE.ROTATE; }
  document.getElementById('hint').textContent=v.plan?'Tap a piece, then drag it · two fingers to pan and zoom':(v.orbit?'Tap a piece to move it · drag to turn':'Tap a piece to move it · drag to look around');
  size(); };
window.removeEventListener('resize',baseSize); window.addEventListener('resize',function(){ size(); });

/* ---------- start: restore saved layout ---------- */
LIST.forEach(function(P){ var B=BOUND[P.floor]; P.fp=P.fp.map(function(f){ return [Math.max(f[0],B[0]),Math.max(f[1],B[1]),Math.min(f[2],B[2]),Math.min(f[3],B[3])]; }); });
LIST.slice().forEach(function(P){ var r=S.p[P.id]; if(r){ ['x','z','r','gone','floor','name','watts'].forEach(function(k){ if(r[k]!==undefined){ P[k]=r[k]; } }); } place(P); });
S.add.slice().forEach(function(a){ if(!addPiece(a)){ S.add.splice(S.add.indexOf(a),1); } });
drawOutlets();
window.__pl={clashes:clashes,hull:hull,cordFor:cordFor,loads:loads};
(function tick(){ requestAnimationFrame(tick); var k=.05*Math.tan(cam.fov*Math.PI/360); markers.forEach(function(m){ m.scale.set(k,k,1); });
  OUTG.main.children.forEach(function(c){ if(c.isSprite){ c.visible=layer; } }); OUTG.loft.visible=loftOn&&GL.visible; OUTG.loft.children.forEach(function(c){ if(c.isSprite){ c.visible=layer; } });
  CORDG.main.visible=layer; CORDG.loft.visible=layer&&loftOn&&GL.visible; if(helper&&sel&&sel.p){ helper.visible=sel.p.wrap.visible&&floorOn(sel.p.floor); } })();
var start=(location.hash||'#outside').slice(1); go(start in VIEWS?start:'outside');
if(/sel=/.test(location.search)){ var id=location.search.split('sel=')[1].split('&')[0]; if(PIECES[id]){ select({p:PIECES[id]}); } }
if(/sheet=/.test(location.search)){ openSheet(location.search.split('sheet=')[1].split('&')[0]); }
})();
