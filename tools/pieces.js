
/* ================= FURNITURE AS MOVABLE PIECES =================
   Every piece is built in apartment coordinates (inches; x = west→east, z = back wall→front wall, y = up),
   then wrapped in a group centred on itself so it can be dragged and turned. Fixed decor (wall shelves,
   art, closet clothes, patio, shed) goes in D0 / D1 and does not move. */
var F0=new T.Group(); scene.add(F0); var F1=new T.Group(); F1.position.y=LF; scene.add(F1);
var D0=new T.Group(); F0.add(D0); var D1=new T.Group(); F1.add(D1);
function sub(p,dx,dy,dz){ var q=new T.Group(); q.position.set(dx||0,dy||0,dz||0); p.add(q); return q; }
var BLK=0x232427, FR=0xfbfbfa;
/* anything built with soft() (cushions, mattresses, pillows, seats) is upholstery: tagged so the app gives it a fabric surface */
var FABM={}; function FAB(c){ if(!FABM[c]){ FABM[c]=new T.MeshLambertMaterial({color:c}); FABM[c].userData.cls='fabric'; } return FABM[c]; }
/* (and it is soft: the same rounded shape the room's builder makes, with enough steps round the corners and its facets
   welded and smoothed, so a cushion shades like a cushion instead of a cut gem) */
var soft0=soft; soft=function(g,w,h,d,x,y,z,c,r){ r=Math.min(r||2,w/2-.1,d/2-.1,h/2-.1); var a=w/2-r,b=d/2-r,cr=Math.min(a,b,r*1.2); var s=new T.Shape();
  s.moveTo(-a+cr,-b); s.lineTo(a-cr,-b); s.quadraticCurveTo(a,-b,a,-b+cr); s.lineTo(a,b-cr); s.quadraticCurveTo(a,b,a-cr,b); s.lineTo(-a+cr,b); s.quadraticCurveTo(-a,b,-a,b-cr); s.lineTo(-a,-b+cr); s.quadraticCurveTo(-a,-b,-a+cr,-b);
  var geo=new T.ExtrudeGeometry(s,{depth:h-2*r,bevelEnabled:true,bevelThickness:r,bevelSize:r,bevelSegments:6,curveSegments:8}); geo.rotateX(-Math.PI/2);
  if(T.BufferGeometryUtils&&T.BufferGeometryUtils.mergeVertices){ geo.deleteAttribute('normal'); geo.deleteAttribute('uv'); geo=T.BufferGeometryUtils.mergeVertices(geo,1e-3); geo.computeVertexNormals();
    geo.setAttribute('uv',new T.Float32BufferAttribute(new Float32Array(geo.attributes.position.count*2),2)); }
  var m=new T.Mesh(geo,typeof c==='number'?FAB(c):c); m.position.set(x+w/2,y+r,z+d/2); return add(g,m); };
/* ---- finer furniture (the room itself is built before this point and is untouched) ----
   Round things are round: cylinders and balls get enough sides that they don't read as low-poly. */
var cyl0=cyl; cyl=function(g,rb,h,x,y,z,c,rt,sg){ var r=Math.max(rb,rt===undefined?rb:rt); return cyl0(g,rb,h,x,y,z,c,rt,Math.max(sg||0,r>=3?36:(r>=1?24:14))); };
ball=function(g,r,x,y,z,c,sx,sy,sz){ var m=new T.Mesh(new T.IcosahedronGeometry(r,r>=2?3:2), typeof c==='number'?M(c):c); m.position.set(x,y,z); m.scale.set(sx||1,sy||1,sz||1); return add(g,m); };
var seg0=seg; seg=function(g,a,b,r,c){ var A=new T.Vector3(a[0],a[1],a[2]),B=new T.Vector3(b[0],b[1],b[2]),d=B.clone().sub(A),L=d.length(); var m=new T.Mesh(new T.CylinderGeometry(r,r,L,r>=.3?14:8),M(c)); m.position.copy(A).addScaledVector(d,.5); m.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),d.normalize()); return add(g,m); };
/* Hard edges are eased: a box of furniture gets a narrow chamfer on every edge whose normals blend from one face to the
   next, so the edge catches the light like a real rounded-over edge (44 triangles instead of 12). Thin strips, glass and
   anything carrying a picture stay plain boxes. */
function bevelGeo(w,h,d,r){ var e=[w/2,h/2,d/2], P=[],N=[],U=[];
  function v(p,n){ P.push(p[0],p[1],p[2]); N.push(n[0],n[1],n[2]); U.push(0,0); }
  function tri(a,na,b,nb,c,nc){ var ux=b[0]-a[0],uy=b[1]-a[1],uz=b[2]-a[2],vx=c[0]-a[0],vy=c[1]-a[1],vz=c[2]-a[2];
    var gx=uy*vz-uz*vy,gy=uz*vx-ux*vz,gz=ux*vy-uy*vx, mx=na[0]+nb[0]+nc[0],my=na[1]+nb[1]+nc[1],mz=na[2]+nb[2]+nc[2];
    if(gx*mx+gy*my+gz*mz<0){ v(a,na); v(c,nc); v(b,nb); } else { v(a,na); v(b,nb); v(c,nc); } }
  function quad(a,na,b,nb,c,nc,q,nq){ tri(a,na,b,nb,c,nc); tri(a,na,c,nc,q,nq); }
  function nrm(ax,s){ var n=[0,0,0]; n[ax]=s; return n; }
  function pt(ax,s,t1,t2){ var p=[0,0,0], o1=(ax+1)%3, o2=(ax+2)%3; p[ax]=s*e[ax]; p[o1]=t1*(e[o1]-r); p[o2]=t2*(e[o2]-r); return p; }
  for(var ax=0;ax<3;ax++){ [-1,1].forEach(function(s){ var n=nrm(ax,s); quad(pt(ax,s,-1,-1),n,pt(ax,s,1,-1),n,pt(ax,s,1,1),n,pt(ax,s,-1,1),n); }); }
  for(var i=0;i<3;i++){ for(var j=i+1;j<3;j++){ (function(i,j){ var k=3-i-j; [-1,1].forEach(function(si){ [-1,1].forEach(function(sj){
    function onA(tk){ var p=[0,0,0]; p[i]=si*e[i]; p[j]=sj*(e[j]-r); p[k]=tk*(e[k]-r); return p; }
    function onB(tk){ var p=[0,0,0]; p[j]=sj*e[j]; p[i]=si*(e[i]-r); p[k]=tk*(e[k]-r); return p; }
    var nA=nrm(i,si), nB=nrm(j,sj); quad(onA(-1),nA,onA(1),nA,onB(1),nB,onB(-1),nB); }); }); })(i,j); } }
  [-1,1].forEach(function(sx){ [-1,1].forEach(function(sy){ [-1,1].forEach(function(sz){
    tri([sx*e[0],sy*(e[1]-r),sz*(e[2]-r)],[sx,0,0],[sx*(e[0]-r),sy*e[1],sz*(e[2]-r)],[0,sy,0],[sx*(e[0]-r),sy*(e[1]-r),sz*e[2]],[0,0,sz]); }); }); });
  var g=new T.BufferGeometry(); g.setAttribute('position',new T.Float32BufferAttribute(P,3)); g.setAttribute('normal',new T.Float32BufferAttribute(N,3)); g.setAttribute('uv',new T.Float32BufferAttribute(U,2)); return g; }
var box0=box; box=function(g,w,h,d,x,y,z,c,o){ var mn=Math.min(w,h,d);
  if((o&&o<1)||mn<.9||(typeof c!=='number'&&c&&c.map)){ return box0(g,w,h,d,x,y,z,c,o); }
  var m=new T.Mesh(bevelGeo(w,h,d,Math.min(.28,Math.max(.07,mn*.09))), typeof c==='number'?M(c,o):c); m.position.set(x+w/2,y+h/2,z+d/2); add(g,m); return m; };
/* Small potted plants on furniture are real scanned plants in the app. Here the drawn plant is still built (so every
   piece keeps exactly the size, centre and random details it had), but as a "ghost" the exporter leaves out, with a note of
   where it stands, how big it is and which kind (0 fern, 1 herb). */
var fern0=fern, herb0=herb, GHOST=true;   /* (off while a piece that IS a plant is being built) */
function ghostPlant(g,build,x,y,z,s,kind){ var q=new T.Group(); q.userData.plant=[kind,s,x,y,z]; g.add(q); build(q); q.traverse(function(o){ if(o.isMesh){ o.userData.keep=true; o.userData.ghost=true; } }); }
fern=function(g,x,z,y,s){ if(!GHOST){ return fern0(g,x,z,y,s); } ghostPlant(g,function(q){ fern0(q,x,z,y,s); },x,y,z,s,0); };
herb=function(g,x,z,y,s){ if(!GHOST){ return herb0(g,x,z,y,s); } ghostPlant(g,function(q){ herb0(q,x,z,y,s); },x,y,z,s,1); };
var monstera0=monstera; monstera=function(g,x,z,y,h){ if(!GHOST){ return monstera0(g,x,z,y,h); } ghostPlant(g,function(q){ monstera0(q,x,z,y,h); },x,y,z,h/1.5,0); };
var PIECES={}, LIST=[];
/* fp = footprint rectangles [x0,z0,x1,z1] in apartment coordinates, used for bumping and clearances */
function makePiece(id,name,floor,watts,fn,fp,kind){
  var inner=new T.Group(); GHOST=kind!=='plant'; fn(inner); GHOST=true; bake(inner); inner.updateMatrixWorld(true);
  var bb=new T.Box3().setFromObject(inner), c=bb.getCenter(new T.Vector3());
  if(!fp){ fp=kind==='plant'?[[c.x-7,c.z-7,c.x+7,c.z+7]]:[[bb.min.x,bb.min.z,bb.max.x,bb.max.z]]; }
  var wrap=new T.Group(); inner.position.set(-c.x,0,-c.z); wrap.add(inner); wrap.position.set(c.x,0,c.z); (floor==='loft'?F1:F0).add(wrap);
  var P={id:id,name:name,floor:floor,watts:watts||0,wrap:wrap,base:[c.x,c.z],w:bb.max.x-bb.min.x,d:bb.max.z-bb.min.z,h:bb.max.y,fn:fn,fp:fp,kind:kind||'',x:c.x,z:c.z,r:0,gone:false};
  wrap.userData.pid=id; PIECES[id]=P; LIST.push(P); return P; }


/* ---------- products Michael picked (exact sizes from the listings) ---------- */
var GOLD=new T.MeshPhongMaterial({color:0x8d6628,shininess:70}); GOLD.userData.metal=.9;
var OLIVE=MP(0x0f170d,12), OLIVE_D=0x0a0f09; OLIVE.userData.cls='leather';
/* LIKIMIO California King bed frame, green: 90.5"L x 74"W x 41.3"H; storage shelf 5.5" deep, 4.7" lip;
   12" channel-tufted panel 11" above the slats; 10.6" under-bed clearance; 13.8" foot rail; 2 drawers 35.8"x9.5" on 35"x15.8"x5.5" wire baskets */
function likimioBed(g,x0,z0,dressed){ var W=74,L=90.5,x1=x0+W,cx=x0+W/2,t=1.2;
  [x0,x1-t].forEach(function(x){ box(g,t,41.3,t,x,0,z0,GOLD); box(g,t,41.3,t,x,0,z0+4.3,GOLD); box(g,t,t,5.5,x,40.1,z0,GOLD); box(g,t,t,5.5,x,0,z0,GOLD); box(g,t,t,5.5,x,24,z0,GOLD); });
  box(g,W-2*t,4.7,.8,x0+t,36.6,z0,OLIVE); box(g,W-2*t,.6,5.5,x0+t,36,z0,0x111214); box(g,W-2*t,t,t,x0+t,40.1,z0+4.3,GOLD); box(g,W-2*t,t,t,x0+t,40.1,z0,GOLD);
  box(g,10,1.2,2.6,cx-5,36.6,z0+1.6,0x0c0d0f); [-3,-.6].forEach(function(d){ box(g,1.6,.9,.1,cx+d,36.75,z0+4.21,0xf2f2f0); }); box(g,1.2,.5,.1,cx+2.2,36.95,z0+4.21,0x2b78b8);
  var n=8, cw=(W-2*t)/n; for(var i=0;i<n;i++){ soft(g,cw-.35,11.4,3,x0+t+i*cw+.17,24.6,z0+.9,OLIVE,1.1); box(g,.25,10.6,.2,x0+t+i*cw+cw*.55,25,z0+3.85,OLIVE_D); }
  box(g,W-2*t,t,t,x0+t,23.4,z0+1.4,GOLD); [cx-18,cx+18].forEach(function(x){ box(g,t,12.8,t,x-t/2,10.6,z0+1.4,GOLD); });
  [x0,x1-t].forEach(function(x){ box(g,t,1.4,L-5.5,x,12.4,z0+5.5,GOLD); box(g,t,13.8,t,x,0,z0+L/2,GOLD); box(g,t,13.8,t,x,0,z0+L-t,GOLD); });
  box(g,t,1.2,L-6,cx-t/2,11.4,z0+5.5,GOLD); [z0+25,z0+50,z0+72].forEach(function(z){ box(g,1,11.4,1,cx-.5,0,z,GOLD); });
  box(g,W,1.4,t,x0,12.4,z0+L-t,GOLD); box(g,t,13.8,t,cx-t/2,0,z0+L-t,GOLD);
  for(var s=0;s<15;s++){ box(g,W-2*t,.7,1.1,x0+t,12.6,z0+8+s*5.6,GOLD); }
  [x0+t,cx+.2].forEach(function(dx){ var dw=35.8; soft(g,dw-.2,9.5,1.6,dx,.8,z0+L-2.8,OLIVE,.4); var bz=z0+L-2.8-15.8, bx=dx+.4;
    box(g,35,.4,15.8,bx,.8,bz,0x16171a); box(g,35,.3,.3,bx,6.3,bz,0x16171a); box(g,.3,.3,15.8,bx,6.3,bz,0x16171a); box(g,.3,.3,15.8,bx+34.7,6.3,bz,0x16171a);
    for(var w=0;w<=17;w++){ box(g,.15,5.5,.15,bx+w*2.04,.8,bz,0x16171a); } for(var w2=1;w2<8;w2++){ box(g,.15,5.5,.15,bx,.8,bz+w2*1.98,0x16171a); box(g,.15,5.5,.15,bx+34.85,.8,bz+w2*1.98,0x16171a); }
    soft(g,12,3,9,bx+3,1.2,bz+3,0xe6e0d4,1); soft(g,10,2.6,8,bx+19,1.2,bz+4,0x9aa58f,1); });
  if(!dressed){ return; }
  soft(g,72,11,84,x0+1,13.4,z0+5.8,0xf5f2eb,3); soft(g,73,3.6,58,x0+.5,22,z0+31,0xefe9dd,1.6); soft(g,73,3.8,8,x0+.5,22.6,z0+27.5,0xf7f5f0,1.6);
  soft(g,74.5,1.6,20,x0-.25,25,z0+60,0x5f7357,.7);
  [[x0+5,z0+7],[x0+37.5,z0+7]].forEach(function(p){ soft(g,31.5,6.5,18,p[0],24.4,p[1],0xffffff,2.6); });
  soft(g,22,6,13,x0+8,26,z0+19,0x9fb09a,2.4); soft(g,22,6,13,x0+W-30,26,z0+19,0x9fb09a,2.4); soft(g,20,5.5,12,cx-21,26.4,z0+21,0x8a6f66,2.2); soft(g,20,5.5,12,cx+1,26.4,z0+21,0x8a6f66,2.2); soft(g,16,8,4,cx-8,26.6,z0+27,0xf1ede4,1.6);
  herb(g,x0+6,z0+3,36.6,4.2); for(var bk=0;bk<4;bk++){ box(g,1.1,6.5+bk%2,4,x1-14+bk*1.3,36.6,z0+.9,pick([0x2f4f6a,0xd9d2c0,0x7a3a22,0x1b1c1f])); } cyl(g,1.8,3.4,cx+14,36.6,z0+2.8,0xf4f2ec,1.4,14);
}
/* Extendable dining table, white marble top, black legs: 63.02" (78.72" with the 15.72" leaf) x 31.52" x 29.92" */
function extTable(g,x0,z0,expanded){ var L=expanded?78.72:63.02, D=31.52, H=29.92;
  box(g,L,.9,D,x0,H-.9,z0,new T.MeshPhongMaterial({map:marbleT(),shininess:70}));
  if(expanded){ box(g,.12,.05,D-.4,x0+L/2-7.86,H+.01,z0+.2,0xb9bcc0); box(g,.12,.05,D-.4,x0+L/2+7.86,H+.01,z0+.2,0xb9bcc0); } else { box(g,.12,.05,D-.4,x0+L/2-.06,H+.01,z0+.2,0xb9bcc0); }
  box(g,L-14,2.2,D-8,x0+7,H-3.1,z0+4,0x1d1e21);
  [[x0+8,z0+5],[x0+L-8,z0+5],[x0+8,z0+D-5],[x0+L-8,z0+D-5]].forEach(function(p){ cyl(g,.85,H-.9,p[0],0,p[1],0x141517,1.05,14); }); }
/* Cream tufted dining chair, black sled legs: 32.82" tall, seat 18.52" high, 17.72" x 15.72" seat, 14.32" across the top of the back.
   Origin is the back edge of the seat; it faces +z before turning. */
function tuftChair(g,cx,cz,rot){ var q=new T.Group(), C=0xd9cfbd, K=0xc4b9a5, B=0x121314;
  soft(q,17.72,1.72,15.72,-8.86,16.8,.3,C,.8); for(var i=1;i<3;i++){ box(q,.2,.08,15,-8.86+i*5.9-.1,18.5,.6,K); box(q,17,.08,.2,-8.5,18.5,.3+i*5.2,K); }
  var bk=new T.Group(); bk.position.set(0,17.6,.6); bk.rotation.x=-.17; q.add(bk);
  soft(bk,15.4,15.6,2.1,-7.7,0,-2.1,C,.9); for(var r=1;r<4;r++){ box(bk,14.6,.2,.1,-7.3,r*3.9,.02,K); } for(var c=1;c<3;c++){ box(bk,.2,15,.1,-7.7+c*5.13-.1,.3,.02,K); }
  [-7.2,7.2].forEach(function(x){ seg(q,[x,.35,-2.6],[x,.35,17.3],.35,B); seg(q,[x,.35,17.3],[x*.92,16.6,13.6],.35,B); seg(q,[x,.35,-2.6],[x*.92,16.6,1.6],.35,B); seg(q,[x*.92,16.6,1.6],[x*.92,16.6,13.6],.35,B); });
  seg(q,[-6.6,16.4,2.6],[6.6,16.4,2.6],.3,B); seg(q,[-6.6,16.4,12.6],[6.6,16.4,12.6],.3,B);
  q.position.set(cx,0,cz); q.rotation.y=rot; g.add(q); }

/* ---------- main floor ---------- */
makePiece('bar','Bar cabinet + mini fridge','main',85,function(g){
  box(g,53.1,37.2,19.7,44,0,0,BLK); box(g,54.4,1.8,20.6,43.4,37.2,0,0xa8743a);
  for(var bl=0;bl<9;bl++){ box(g,.5,33,.3,45.5+bl*1.7,3,19.75,0x34363b); box(g,.5,33,.3,81+bl*1.7,3,19.75,0x34363b); }
  box(g,18.4,26.4,.8,61.3,5,19.6,0x0c0e10); box(g,16.4,22.5,.3,62.3,7,20.4,0x7fd6cf,.3);
  [9,15,21].forEach(function(y){ for(var cn=0;cn<5;cn++){ cyl(g,1.2,4.6,64+cn*3.2,y,18,pick([0xd9533a,0xf0f0f0,0x2f6bb3,0xe6a93a,0x3aa66a]),1.2,8); } });
  for(var b2=0;b2<5;b2++){ bottle(g,47+b2*2.9,5+(b2%2)*6,39); bottle(g,82+b2*2.9,5+(b2%2)*6,39); }
  cyl(g,2,5.5,60,39,12,STEEL,1.4); cyl(g,2.2,.6,55,39,14,0xc9a25a); herb(g,95,15,39,5); });
[56,70].forEach(function(y){ box(D0,50,1.3,6.4,45.5,y,0,0x3a2f25); box(D0,1,5,5,50,y-5,0,BLK); box(D0,1,5,5,90,y-5,0,BLK); for(var b=0;b<9;b++){ bottle(D0,48.5+b*5.6,3.2,y+1.3); } });
[[35,62,7,0x2f6f73,0xf1e8cf],[34,81,6,0xc4533a,0xf1e8cf],[112,76,7,0xe0b040,0x1b2a3a]].forEach(function(s){ var d=new T.Mesh(new T.CylinderGeometry(s[2],s[2],.8,28),M(s[3])); d.rotation.x=Math.PI/2; d.position.set(s[0],s[1],.5); add(D0,d); var e=new T.Mesh(new T.CylinderGeometry(s[2]*.72,s[2]*.72,1,28),M(s[4])); e.rotation.x=Math.PI/2; e.position.set(s[0],s[1],.6); add(D0,e); });
lights(D0,30,86,1.5,122,1.5,18); pothos(D0,47.5,3.2,71.3,14,6);
makePiece('corner','Corner cabinet','main',0,function(g){ extrude(g,[[124,0],[100.5,0],[100.5,9.8],[114.2,23.5],[124,23.5]],31,0,0xf3f0ea); extrude(g,[[124.5,0],[100,0],[100,10],[114,24],[124.5,24]],1.7,31,0x6b4a2e); fern(g,112,8,32.7,8); });
makePiece('table','Extendable dining table (63–79″)','main',0,function(g){ extTable(g,43.49,50,false); fern(g,75,65.7,29.92,6.5); });
[55,75,95].forEach(function(x,i){ makePiece('chairN'+i,'Dining chair','main',0,function(g){ tuftChair(g,x,46,0); }); makePiece('chairS'+i,'Dining chair','main',0,function(g){ tuftChair(g,x,86,Math.PI); }); });
makePiece('tent','Grow tent 2×2','main',300,function(g){ box(g,23,60,23,1.2,0,3,0x1f2225); box(g,.4,54,.6,24.3,3,14,STEEL); box(g,.3,12,14,24.25,42,7,MB(0xd77bff)); });
makePiece('pantry','Pantry shelves','main',0,function(g){ [10,24,38,52].forEach(function(y){ box(g,20,1,31,2,y,33,0xd9c9a8); for(var s=0;s<5;s++){ var c=pick([0xc4533a,0xe0bf7a,0x6b8fb3,0xf2efe9,0x7fa35a,0x8a623b]); if(rnd()<.5){ cyl(g,2,rr(4,7),6+rnd()*11,y+1,36+s*5.6,c,2,10); } else { box(g,5,rr(5,8),4,3+rnd()*11,y+1,34+s*5.6,c); } } }); [[2,33],[2,62.8],[20.8,33],[20.8,62.8]].forEach(function(p){ box(g,1.2,60,1.2,p[0],0,p[1],0xd9c9a8); }); });
makePiece('greenwall','Green wall','main',20,function(g){ box(g,5,66,26,.6,0,73,0x33291f); box(g,6.5,62,24,1,3,74,0x2a6b35); box(g,10,5,28,.4,0,72,BLK); box(g,3,1.2,26,7,67,73,MB(0xfff1c9));
  for(var gz=0;gz<6;gz++){ for(var gy=0;gy<13;gy++){ var lz=76+gz*4+rr(-1.3,1.3),ly=8+gy*4.6+rr(-1.3,1.3); leaf(g,rr(8,12),rr(.6,.9),7.5,ly,lz,rr(-.4,.4),rr(-.5,.5)); leaf(g,rr(7,10),rr(.6,.9),.8,ly,lz,Math.PI+rr(-.4,.4),rr(-.5,.5)); } } });
makePiece('rug','Area rug','main',0,function(g){ flat(g,66,46,31,.12,149.5,new T.MeshLambertMaterial({map:rugT('#d9cdb8','#7b6a55','rgba(120,100,80,.25)')})); },null,'rug');
makePiece('tv','TV stand + 65" TV','main',150,function(g){ var q=sub(g,9,0,-.5);
  box(q,15.5,17,58,150,3,106,0x6b4a2e); [[151,107],[164,107],[151,162.5],[164,162.5]].forEach(function(p){ box(q,1.2,3,1.2,p[0],0,p[1],BLK); }); box(q,.3,13,.4,149.85,5,125.3,0x4a3320); box(q,.3,13,.4,149.85,5,144.6,0x4a3320);
  box(q,1.6,33,57,155.5,23,106.5,0x0b0d10); wallpic(q,54.5,30.5,155.4,39.5,135,new T.MeshBasicMaterial({map:tvT()}),-Math.PI/2); box(q,8,1,20,153,20,125,0x15171a); box(q,3.4,2.6,34,150.6,20,118,0x1a1c20); });
makePiece('shoe','Shoe cabinet','main',0,function(g){ var q=sub(g,-35.5,0,57);
  box(q,17,48,32,193,0,108,0xf4f2ec); for(var sl=0;sl<10;sl++){ box(q,.3,20,.5,192.75,24,110+sl*3,0xddd8cc); } box(q,.3,.5,30,192.7,22,109,0x9aa1a8); pothos(q,201,114,48,10,7); fern(q,201,130,48,6); });
makePiece('sofa','U sectional','main',0,function(g){ var q=sub(g,0,0,10), SOFA=0x595c63, SOFB=0x4b4e55, SOFC=0x62656d;
  box(q,46.4,7,30.7,6,0,106,SOFB); box(q,30,7,50.4,6,0,136.7,SOFB); box(q,46.4,7,30.7,6,0,187.1,SOFB);
  soft(q,39,10,30.2,13.2,7,106.2,SOFA,3); soft(q,39,10,30.2,13.2,7,187.3,SOFA,3); soft(q,22.5,10,25,13.3,7,136.9,SOFA,3); soft(q,22.5,10,25,13.3,7,161.9,SOFA,3);
  box(q,8,30,111.8,6,0,106,SOFB); [106.5,135,163,191].forEach(function(z){ soft(q,7,17,26.6,13.5,16.5,z,SOFC,3); });
  soft(q,10,10,12,22,17,109.5,0xd8c7a3,3); soft(q,10,10,12,22,17,202.5,0x2f3136,3); soft(q,9,9,11,21.5,17,149.5,0x7a8f7a,3); soft(q,22,2.2,16,29,16.8,191.5,0xcdb89a,1); },
  [[6,116,52.4,146.8],[6,146.7,36,197.1],[6,197.1,52.4,227.8]]);
makePiece('coffee','Coffee table','main',0,function(g){ var q=sub(g,0,0,10);
  box(q,33,1.5,33,46.2,14.5,145.2,0x8a623b); [[48,147],[77,147],[48,175.5],[77,175.5]].forEach(function(p){ box(q,1.4,14.5,1.4,p[0],0,p[1],BLK); }); box(q,12,.7,8,62,16,163,0x2a2d31); cyl(q,1.5,3,66,16.7,166,0xe8e2d6); monstera(q,58,154,16,12); });
makePiece('palm','Palm','main',0,function(g){ palm(g,146,223,0,70); },null,'plant');
makePiece('snake','Snake plant','main',0,function(g){ snake(g,62,224,0,30); },null,'plant');
makePiece('monstera','Monstera','main',0,function(g){ monstera(g,86,221,0,24); },null,'plant');
herb(D0,192,8,36.6,5); herb(D0,202,12,36.6,5); herb(D0,160,8,36.6,5);
pothos(D0,160,6,85,14,7); fern(D0,186,6,85,7); pothos(D0,203,40,85,12,7);
/* patio and tool shed: empty (Michael asked to clear them, Dec 1 2026) */

/* ---------- loft ---------- */
pothos(D1,204,6,18,8,5); fern(D1,186,92,32.7,5);
var CL=[0x2f3e5c,0x8a2f2f,0xe9e4da,0x3a3d42,0x556b4a,0xc9a25a,0x6b8fb3,0x111417,0xb7b0a2];
for(var cz=4;cz<64;cz+=3.1){ var ch=rr(16,28); soft(D1,17,ch,1.9,130.5,62-ch,cz,pick(CL),.7); }
[0x8a623b,0xf2efe9,0x2a2d31].forEach(function(c,i){ box(D1,12,5,7,133,0,6+i*12,c); });
makePiece('bed','LIKIMIO Cal king bed (green)','loft',30,function(g){ likimioBed(g,26.5,0,true); });
[[42.6,0xe07a5f],[63.2,0x3d5a80],[83.6,0xf2cc8f]].forEach(function(a){ box(D1,15,19,.8,a[0]-7.5,54,.1,0x1f2124); box(D1,12.6,16.6,.3,a[0]-6.3,55.2,.75,a[1]); });
box(D1,13,1,6.5,108,57,0,0x8a623b); pothos(D1,114.5,3.4,58,24,7);
makePiece('desk','Desk + monitor + lamp','loft',150,function(g){ var q=sub(g,0,0,2.5);
  box(q,56,1.6,24,35.2,28.4,106,0x8a623b); [[35.6,106.5],[89.8,106.5],[35.6,128],[89.8,128]].forEach(function(p){ box(q,1.4,28.4,1.4,p[0],0,p[1],BLK); });
  box(q,24,14,1,51.2,33,126.4,0x101215); box(q,22.6,12.6,.2,51.9,33.7,126.2,MB(0x8fb6d9)); box(q,6,3,3,60.2,30,125.4,0x101215); box(q,14,.5,9,56.2,30,112,0xb9c0c7);
  cyl(q,2.6,.6,85.6,30,124,BLK); seg(q,[85.6,30,124],[85.6,43,121],.35,BLK); cyl(q,3,4,85.6,42,119.5,0xe0b040,1.6); herb(q,41,123,30,5); });
makePiece('deskchair','Desk chair','loft',0,function(g){ var q=sub(g,0,0,2.5); soft(q,18,17,2.6,54.2,18,102.4,0x2f3136,1.2); soft(q,17,3,13,54.7,15.5,104.5,0x2f3136,1.3); box(q,1,15.5,1,62.7,0,110,BLK); cyl(q,9,1.2,63.2,0,111,BLK,9,5); });
makePiece('swivel','43" TV on swivel arm','loft',80,function(g){ var q=sub(g,0,0,2.5);
  var m=new T.Mesh(new T.BoxGeometry(1.5,22,38),M(0x0b0d10)); m.position.set(14,46,113); m.rotation.y=Math.PI/4; add(q,m); wallpic(q,36,20,14.65,46,112.35,new T.MeshBasicMaterial({map:tvT()}),Math.PI*3/4); box(q,14,1.6,1.6,0,45,112.2,0x555a60); box(q,1,8,8,0,42,109,0x555a60); },null,'wall');
makePiece('loftplant','Monstera','loft',0,function(g){ monstera(g,11,125.5,0,18); },null,'plant');
(function(){ var q=sub(D1,0,0,2.5);
  [16,60,104].forEach(function(x){ box(q,15,6,6,x-7.5,34,134.5,0x33363b); ball(q,3.6,x-3.5,41,137.5,0x3d9146,1.2,.8,1); ball(q,3.6,x+3.5,41,137.5,0x2f7d3a,1.2,.8,1); for(var s=0;s<14;s++){ leaf(q,rr(5,7.5),.85,x+rr(-6,6),40,137.5,rr(0,6.283),rr(-.2,.8)); } for(var v=0;v<5;v++){ var L=rr(18,50),vx=x-6+v*3; seg(q,[vx,35,141],[vx,35-L,141],.14,0x3c6b33); for(var k=0;k<L/2.6;k++){ leaf(q,rr(4,5.6),.9,vx,35-k*2.6,141,rr(0,6.283),rr(-1.3,-.5),pick([0x4fa457,0x6dbb62,0x3d9146,0x8cc86a])); } } }); })();

/* ---------- things you can add: each draws itself from its own corner; the planner centres it ---------- */
function cSofa(W,D,c){ return function(g){ var B=0x4b4e55, C=c||0x6d7077, K=0x62656d; box(g,W,7,D,0,0,0,B); soft(g,8,24,D-1,0,4,.5,C,3); soft(g,8,24,D-1,W-8,4,.5,C,3); var n=Math.max(1,Math.round((W-16)/26)), cw=(W-16)/n; for(var i=0;i<n;i++){ soft(g,cw-.8,9,D-11,8.4+i*cw,7,10,C,3); soft(g,cw-.8,18,9,8.4+i*cw,13,1,K,3); } }; }
function cBed(W,L){ return function(g){ box(g,W,11,L,0,0,0,0x2b2d31); box(g,W,42,4,0,0,0,0x2c2d31); soft(g,W-3,10,L-7,1.5,11,5.5,0xf5f2eb,3); soft(g,W-2,3.4,L*.6,1,19.4,L*.38,0xcbb497,1.6); for(var k=0;k<2;k++){ soft(g,W/2-5,6,16,3+k*(W/2-1),21,7,0xffffff,2.6); } }; }
function cBook(W,H){ return function(g){ var c=0x2a2c30, D=12; box(g,1,H,D,0,0,0,c); box(g,1,H,D,W-1,0,0,c); box(g,W,H,.5,0,0,0,c); var n=Math.round(H/14); for(var s=0;s<=n;s++){ var y=Math.min(s*14,H-1); box(g,W,1,D,0,y,0,c); if(s<n){ for(var x=1.5;x<W-3;){ var bw=rr(1,2.2); box(g,bw,rr(8,11.5),rr(7,9.5),x,y+1,1.5,pick([0x7a3a22,0x2f4f6a,0xd9d2c0,0x8a7a4a,0x556b4a,0x1b1c1f])); x+=bw+.25; if(rnd()<.06){ x+=4; } } } } }; }
function cTent(W){ return function(g){ box(g,W,60,24,0,0,0,0x1f2225); box(g,.6,54,.4,W/2,3,24,STEEL); box(g,W-6,10,.3,3,44,24.05,MB(0xd77bff)); }; }
var CAT={
  sofa3:['Sofa, 3 seat',0,cSofa(84,38)], love:['Loveseat',0,cSofa(62,36)], arm:['Armchair',0,cSofa(34,34,0x8a7a62)],
  coffee:['Coffee table',0,function(g){ box(g,31.5,1.5,31.5,0,14.5,0,0x8a623b); [[1,1],[29,1],[1,29],[29,29]].forEach(function(p){ box(g,1.4,14.5,1.4,p[0],0,p[1],BLK); }); }],
  side:['Side table',0,function(g){ cyl(g,10,1.2,10,21,10,0xe8e2d6); cyl(g,1.2,21,10,0,10,BLK); cyl(g,6,1,10,0,10,BLK); }],
  tvstand:['TV stand + 65" TV',150,function(g){ box(g,58,20,15.5,0,0,0,0x3a2d22); box(g,57,33,1.6,.5,22,7,0x0b0d10); wallpic(g,54.5,30.5,29,38.5,8.85,new T.MeshBasicMaterial({map:tvT()}),0); box(g,20,1,8,19,20,4,0x15171a); }],
  tvwall:['TV on the wall, 43"',80,function(g){ box(g,38,22,1.5,0,42,0,0x0b0d10); wallpic(g,36,20,19,53,1.6,new T.MeshBasicMaterial({map:tvT()}),0); },'wall'],
  book:['Bookcase',0,cBook(30,70)], bookS:['Low bookcase',0,cBook(30,32)],
  dresser:['Dresser',0,function(g){ box(g,55,32,18,0,0,0,0x2a2c30); for(var r=0;r<3;r++){ for(var c=0;c<2;c++){ box(g,25.5,9,.4,1+c*27.5,2+r*10,18,0x34363b); box(g,6,.8,.6,10.7+c*27.5,6+r*10,18.4,STEEL); } } }],
  night:['Nightstand',0,function(g){ box(g,16,22,16,0,0,0,0x2a2c30); box(g,14,6,.4,1,13,16,0x34363b); box(g,4,.8,.6,6,15.6,16.4,STEEL); }],
  bedQ:['Queen bed',0,cBed(60,80)], bedK:['King bed',0,cBed(76,80)], bedCK:['Cal king bed',0,cBed(72,84)],
  desk:['Desk + monitor',150,function(g){ box(g,56,1.6,24,0,28.4,0,0x8a623b); [[.5,.5],[54.1,.5],[.5,22.1],[54.1,22.1]].forEach(function(p){ box(g,1.4,28.4,1.4,p[0],0,p[1],BLK); }); box(g,24,14,1,16,33,2,0x101215); box(g,22.6,12.6,.2,16.7,33.7,3.05,MB(0x8fb6d9)); box(g,6,3,3,25,30,1.5,0x101215); }],
  chair:['Chair',0,function(g){ chair(g,0,0,0,0xeee7db); }],
  dining:['Dining table',0,function(g){ box(g,63,1.7,31.5,0,28.3,0,new T.MeshPhongMaterial({map:marbleT(),shininess:55})); [[2.5,3],[59,3],[2.5,27],[59,27]].forEach(function(p){ box(g,1.6,28.3,1.6,p[0],0,p[1],BLK); }); }],
  stool:['Bar stool',0,function(g){ cyl(g,7,2,0,28,0,0x2a2d31); [[-4,-4],[4,-4],[-4,4],[4,4]].forEach(function(p){ seg(g,[p[0]*.6,28,p[1]*.6],[p[0],0,p[1]],.5,BLK); }); }],
  rug:['Rug 5×8',0,function(g){ flat(g,96,60,0,.15,0,new T.MeshLambertMaterial({map:rugT('#d9cdb8','#7b6a55','rgba(120,100,80,.25)')})); },'rug'],
  lamp:['Floor lamp',60,function(g){ cyl(g,6,1.2,6,0,6,BLK); seg(g,[6,1,6],[6,57,6],.5,BLK); cyl(g,7,9,6,56,6,0xf3ead6,5); }],
  monstera:['Monstera',0,function(g){ monstera(g,0,0,0,30); },'plant'], fiddle:['Fiddle leaf fig',0,function(g){ fiddle(g,0,0,0,58); },'plant'],
  palm:['Palm',0,function(g){ palm(g,0,0,0,64); },'plant'], snake:['Snake plant',0,function(g){ snake(g,0,0,0,30); },'plant'], fern:['Fern',0,function(g){ fern(g,0,0,0,12); },'plant'],
  tent2:['Grow tent 2×2',300,cTent(24)], tent4:['Grow tent 2×4',450,cTent(48)],
  minifridge:['Mini fridge',85,function(g){ box(g,17.5,18,18,0,0,0,0x1a1c1f); box(g,14,14,.4,1.7,2,18,0x26333b); }],
  wine:['Wine fridge',90,function(g){ box(g,14,18,18,0,0,0,0x111315); box(g,10,13,.4,2,2.5,18,0x1d2a3a); }],
  shelf:['Metal shelving',0,function(g){ [[0,0],[35,0],[0,17],[35,17]].forEach(function(p){ box(g,1,72,1,p[0],0,p[1],0x7d8791); }); [2,20,38,56,71].forEach(function(y){ box(g,36,.8,18,0,y,0,0x8c9196); }); }],
  tote:['Storage tote',0,function(g){ box(g,30,13,20,0,0,0,0x1b1c1f); box(g,31,2,21,-.5,13,-.5,0xe0b020); }],
  heater:['Space heater',1500,function(g){ box(g,14,22,10,0,0,0,0xe9e7e0); box(g,10,10,.4,2,8,10,0x3a3d42); }],
  purifier:['Air purifier',45,function(g){ cyl(g,5.5,17,5.5,0,5.5,0xeceae4); cyl(g,5.7,.6,5.5,17,5.5,0x2a2d31); }],
  pc:['Gaming PC',500,function(g){ box(g,9,18,18,0,0,0,0x111214); box(g,.3,14,14,9,2,2,MB(0x7a5cff)); }],
  dehum:['Dehumidifier',300,function(g){ box(g,13,24,10,0,0,0,0xf2f2ef); box(g,9,3,.3,2,18,10,0x3a3d42); }]
};
