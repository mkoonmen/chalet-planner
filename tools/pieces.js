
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
/* ---- decor that reads as the real thing: bottles, string lights, wall baskets, framed prints, trailing plants ----
   Where the drawn version used random numbers, it is still built, as a hidden "ghost" the exporter leaves out, so
   everything made after it keeps exactly the size, place and details it had. The new decor takes its variety from a
   sequence of its own (dr). */
var dseed=20261208; function dr(){ dseed=(dseed*16807)%2147483647; return (dseed-1)/2147483646; } function drr(a,b){ return a+(b-a)*dr(); } function dpick(a){ return a[Math.floor(dr()*a.length)]; }
/* (the ghost is merged down to plain vertices first, so the piece measures exactly as it did when these were its real parts) */
function ghost(g,build){ var q=new T.Group(); g.add(q); build(q); bake(q); q.traverse(function(o){ if(o.isMesh){ o.userData.keep=true; o.userData.ghost=true; o.visible=false; } }); return q; }
var DM={};
function GLASS(c,o){ var k='g'+c+'|'+(o||1); if(!DM[k]){ DM[k]=new T.MeshPhongMaterial({color:c,shininess:95,specular:0x999999,transparent:!!o&&o<1,opacity:o||1,depthWrite:!(o&&o<1)}); DM[k].userData.cls='glass'; } return DM[k]; }
function METAL(c){ var k='t'+c; if(!DM[k]){ DM[k]=new T.MeshPhongMaterial({color:c,shininess:70,specular:0x888888}); DM[k].userData.metal=1; } return DM[k]; }
/* a picture drawn here and shown in the app the same way up: the app reads a picture's rows from the other end, so the
   picture is stored unflipped and the shape that carries it has its up-and-down texture direction turned over (flipV) */
function PIC(t){ t.flipY=false; t.needsUpdate=true; var m=new T.MeshLambertMaterial({map:t}); return m; }
function flipV(geo){ var U=geo.attributes.uv; for(var i=0;i<U.count;i++){ U.setY(i,1-U.getY(i)); } return geo; }
/* a shape turned on a lathe about the upright axis, from [radius, height] pairs going up; faces and normals made to point outward */
function latheGeo(pts,segs){ var g=new T.LatheGeometry(pts.map(function(p){ return new T.Vector2(Math.max(p[0],1e-4),p[1]); }),segs||24).toNonIndexed();
  var P=g.attributes.position, N=g.attributes.normal, face=0, vert=0, a=new T.Vector3(), b=new T.Vector3(), c=new T.Vector3(), n=new T.Vector3();
  for(var i=0;i<P.count;i+=3){ a.fromBufferAttribute(P,i); b.fromBufferAttribute(P,i+1); c.fromBufferAttribute(P,i+2); n.copy(b).sub(a).cross(c.clone().sub(a));
    var mx=(a.x+b.x+c.x)/3, mz=(a.z+b.z+c.z)/3; face+=n.x*mx+n.z*mz; vert+=N.getX(i)*a.x+N.getZ(i)*a.z; }
  if(face<0){ for(var j=0;j<P.count;j+=3){ ['position','normal','uv'].forEach(function(k){ var A=g.attributes[k], sz=A.itemSize, t; for(var q=0;q<sz;q++){ t=A.array[(j+1)*sz+q]; A.array[(j+1)*sz+q]=A.array[(j+2)*sz+q]; A.array[(j+2)*sz+q]=t; } }); } }
  if(vert<0){ for(var v=0;v<N.array.length;v++){ N.array[v]=-N.array[v]; } }
  return g; }
function flipGeo(g){ ['position','normal','uv'].forEach(function(k){ var A=g.attributes[k], sz=A.itemSize, t; for(var j=0;j<A.count;j+=3){ for(var q=0;q<sz;q++){ t=A.array[(j+1)*sz+q]; A.array[(j+1)*sz+q]=A.array[(j+2)*sz+q]; A.array[(j+2)*sz+q]=t; } } });
  var N=g.attributes.normal; for(var v=0;v<N.array.length;v++){ N.array[v]=-N.array[v]; } return g; }
function lathe(g,pts,x,y,z,mat,segs){ var m=new T.Mesh(latheGeo(pts,segs),typeof mat==='number'?M(mat):mat); m.position.set(x,y,z); return add(g,m); }
function band(g,r,h,x,y,z,mat){ var m=new T.Mesh(new T.CylinderGeometry(r,r,h,24,1,true),typeof mat==='number'?M(mat):mat); m.position.set(x,y+h/2,z); return add(g,m); }

/* bottles: a real silhouette (body, shoulder, neck, lip), glass that takes a highlight, a paper label and a cap */
var BOTTLES=[ /* shape, glass, see-through, label, label band, cap, cap is metal */
  ['whiskey',0x4a2208,0,0xe9dfc8,0x1c1c1c,0x151515,0], ['wine',0x0d2012,0,0xefeadc,0x6a171c,0x4a1014,0], ['tall',0xdfe7e8,.3,0xeeeeea,0x1e3a5f,0xc0c4c8,1],
  ['wine',0x120d0a,0,0xe2d3b4,0xb08d3c,0xb08d3c,1], ['stout',0x552708,0,0x1a1a1a,0xc9a25a,0xc9a25a,1], ['tall',0x10264a,0,0xebe7dc,0xc9a25a,0xc0c4c8,1],
  ['whiskey',0x5e300c,0,0x1c1c1a,0xd8c9a0,0x151515,0], ['stout',0x11261a,0,0xe2d8be,0x2a2a28,0x1b1b1b,0], ['tall',0xd9e4e2,.3,0x243f31,0xe8e0cc,0x1b1b1b,0],
  ['wine',0x170c07,0,0xece7d8,0x1b2a3a,0x1b2a3a,0] ];
function bottleShape(kind,H,R){
  if(kind==='wine'){ return [[0,.25],[R*.55,.05],[R*.94,0],[R,.3],[R,H*.58],[R*.97,H*.63],[R*.8,H*.69],[R*.5,H*.735],[.5,H*.77],[.48,H*.95],[.6,H*.955],[.6,H],[0,H]]; }
  if(kind==='whiskey'){ return [[0,.2],[R*.9,0],[R,.3],[R,H*.6],[R*.93,H*.66],[R*.6,H*.71],[.62,H*.74],[.58,H*.9],[.74,H*.905],[.74,H],[0,H]]; }
  if(kind==='stout'){ return [[0,.2],[R*.9,0],[R,.4],[R,H*.5],[R*.9,H*.6],[R*.62,H*.68],[.6,H*.74],[.56,H*.9],[.7,H*.905],[.7,H],[0,H]]; }
  return [[0,.2],[R*.92,0],[R,.3],[R,H*.64],[R*.9,H*.7],[R*.55,H*.76],[.5,H*.8],[.48,H*.94],[.6,H*.945],[.6,H],[0,H]]; }
var bottle0=bottle;
bottle=function(g,x,z,y){ ghost(g,function(q){ bottle0(q,x,z,y); });
  var b=dpick(BOTTLES), k=b[0], H=k==='wine'?drr(11.3,12.1):(k==='tall'?drr(10.4,12.2):(k==='whiskey'?drr(9,10.6):drr(7.6,9))), R=k==='tall'?drr(1.15,1.3):(k==='wine'?1.42:drr(1.38,1.48));
  var turn=drr(0,6.283), q=new T.Group(); q.position.set(x,y,z); q.rotation.y=turn; g.add(q);
  lathe(q,bottleShape(k,H,R),0,0,0,GLASS(b[1],b[2]),20);
  var top=k==='wine'?H*.58:(k==='tall'?H*.64:(k==='whiskey'?H*.6:H*.5)), lh=top*drr(.42,.56), ly=top*drr(.2,.3);
  band(q,R+.025,lh,0,ly,0,b[3]); band(q,R+.035,lh*.16,0,ly+lh*.14,0,b[4]);
  var neck=k==='whiskey'?.76:(k==='stout'?.72:.62), ch=k==='wine'?H*.17:drr(.7,1);
  cyl(q,neck,ch,0,H-ch+.12,0,b[6]?METAL(b[5]):b[5],neck); };

/* string lights: a dark cord hung in swags between hooks, a small socket and a warm bulb every few inches */
lights=function(g,x1,y,z1,x2,z2,n){ var spans=3, per=Math.round(n/spans), cord=0x1d1d1d;
  for(var s=0;s<spans;s++){ var ax=x1+(x2-x1)*s/spans, bx=x1+(x2-x1)*(s+1)/spans, az=z1+(z2-z1)*s/spans, bz=z1+(z2-z1)*(s+1)/spans, pts=[];
    for(var i=0;i<=16;i++){ var t=i/16; pts.push(new T.Vector3(ax+(bx-ax)*t,y-2*4*t*(1-t),az+(bz-az)*t)); }
    var tube=new T.Mesh(new T.TubeGeometry(new T.CatmullRomCurve3(pts),32,.09,5,false),M(cord)); add(g,tube);
    cyl(g,.35,.5,ax,y-.1,az,cord,.35); if(s===spans-1){ cyl(g,.35,.5,bx,y-.1,bz,cord,.35); }
    for(var b=0;b<per;b++){ var u=(b+.5)/per, px=ax+(bx-ax)*u, pz=az+(bz-az)*u, py=y-2*4*u*(1-u);
      cyl(g,.26,.7,px,py-.75,pz,cord,.2); var m=new T.Mesh(new T.SphereGeometry(.5,12,10),MB(0xffe6ad)); m.scale.set(1,1.25,1); m.position.set(px,py-1.25,pz); g.add(m); } } };

/* a woven wall basket: a shallow coiled dish hung flat on the wall, its pattern in two colours */
function basketT(a,b){ return tex(512,160,function(c,w,h){ var A='#'+('00000'+a.toString(16)).slice(-6), B='#'+('00000'+b.toString(16)).slice(-6), straw='#d6b680';
  function row(v0,v1,col){ c.fillStyle=col; c.fillRect(0,h*(1-v1),w,h*(v1-v0)+1); }
  row(0,1,straw); row(0,.2,A); row(.2,.27,B); row(.84,1,A); row(.74,.8,B);
  var n=14, y0=h*(1-.34), y1=h*(1-.66); c.fillStyle=A; for(var i=0;i<n;i++){ var x0=i*w/n; c.beginPath(); c.moveTo(x0,y0); c.lineTo(x0+w/n,y0); c.lineTo(x0+w/n/2,y1); c.closePath(); c.fill(); }
  c.fillStyle=B; for(var j=0;j<n;j++){ var cx=j*w/n+w/n/2; c.beginPath(); c.moveTo(cx-w/n*.22,y0-2); c.lineTo(cx+w/n*.22,y0-2); c.lineTo(cx,y0-(y0-y1)*.42); c.closePath(); c.fill(); }
  /* the coils and the stitches that bind them */
  for(var y=0;y<h;y+=8){ c.fillStyle='rgba(60,40,15,.28)'; c.fillRect(0,y,w,1.4); c.fillStyle='rgba(255,245,220,.16)'; c.fillRect(0,y+3,w,1.6); }
  c.fillStyle='rgba(50,32,12,.17)'; for(var r=0;r<h/8;r++){ for(var x=(r%2)*4;x<w;x+=8){ c.fillRect(x,r*8+1.5,1.3,6); } } }); }
function basket(g,x,y,R,a,b){ /* (the side you see is the inside of the dish, so it is turned inside out) */
  var geo=flipGeo(latheGeo([[0,.3],[R*.3,.3],[R*.62,.5],[R*.86,.95],[R,1.6],[R*1.015,1.75]],40)); geo.rotateX(Math.PI/2); flipV(geo);
  var t=basketT(a,b), mat=PIC(t); mat.side=T.DoubleSide; var m=new T.Mesh(geo,mat); m.position.set(x,y,.05); m.userData.keep=true; add(g,m); }

/* a framed print: a slim oak frame, a white mount and the picture */
function artT(kind){ return tex(300,420,function(c,w,h){
  function blob(pts,col){ c.fillStyle=col; c.beginPath(); c.moveTo(0,h); c.lineTo(0,pts[0]); var n=pts.length-1; for(var i=1;i<=n;i++){ var x0=(i-1)*w/n, x1=i*w/n; c.bezierCurveTo(x0+w/n*.5,pts[i-1],x1-w/n*.5,pts[i],x1,pts[i]); } c.lineTo(w,h); c.closePath(); c.fill(); }
  if(kind===0){ c.fillStyle='#f1e6d2'; c.fillRect(0,0,w,h); c.fillStyle='#d9744f'; c.beginPath(); c.arc(w*.5,h*.34,w*.2,0,7); c.fill();
    blob([h*.56,h*.5,h*.58,h*.52],'#e8bfa1'); blob([h*.66,h*.7,h*.6,h*.68],'#cf8f6c'); blob([h*.8,h*.74,h*.82,h*.76],'#9a563d'); blob([h*.9,h*.93,h*.87,h*.92],'#5f3527'); }
  else if(kind===1){ c.fillStyle='#eceee9'; c.fillRect(0,0,w,h); var cols=['#2c4668','#6f8db0','#e5cfa2','#c96f4e','#eceee9'], cx=w*.5, base=h*.78;
    cols.forEach(function(col,i){ var r=w*(.4-i*.07); c.fillStyle=col; c.beginPath(); c.moveTo(cx-r,base); c.lineTo(cx-r,base-h*.22); c.arc(cx,base-h*.22,r,Math.PI,0); c.lineTo(cx+r,base); c.closePath(); c.fill(); });
    c.fillStyle='#c96f4e'; c.beginPath(); c.arc(w*.76,h*.16,w*.07,0,7); c.fill(); c.fillStyle='#2c4668'; c.fillRect(w*.1,base,w*.8,h*.012); }
  else { c.fillStyle='#efe2c4'; c.fillRect(0,0,w,h); c.strokeStyle='#4c6140'; c.lineWidth=3.2; c.lineCap='round'; c.beginPath(); c.moveTo(w*.5,h*.9); c.bezierCurveTo(w*.46,h*.6,w*.56,h*.4,w*.5,h*.12); c.stroke();
    for(var i=0;i<6;i++){ var t=i/5, y=h*(.78-t*.56), x=w*(.5+Math.sin(t*3.1)*.025), L=w*(.3-t*.1);
      [-1,1].forEach(function(sd){ c.fillStyle=(i+(sd>0?1:0))%2?'#5f7748':'#3f5a3a'; c.beginPath(); c.moveTo(x,y); c.bezierCurveTo(x+sd*L*.3,y-L*.55,x+sd*L*.85,y-L*.6,x+sd*L,y-L*.42); c.bezierCurveTo(x+sd*L*.75,y-L*.1,x+sd*L*.3,y+L*.05,x,y); c.fill(); }); }
    c.fillStyle='#c96f4e'; c.beginPath(); c.arc(w*.5,h*.1,w*.035,0,7); c.fill(); }
  /* paper grain */
  for(var k=0;k<2600;k++){ c.fillStyle=dr()<.5?'rgba(255,255,255,.05)':'rgba(60,40,20,.045)'; c.fillRect(dr()*w,dr()*h,1.5,1.5); } }); }
function framed(g,cx,y0,W,H,t){ var f=.95, d=1.05, wood=0xcf9550, x0=cx-W/2;
  var sh=new T.Shape(); sh.moveTo(-W/2+.1,-H/2+.1); sh.lineTo(W/2-.1,-H/2+.1); sh.lineTo(W/2-.1,H/2-.1); sh.lineTo(-W/2+.1,H/2-.1); sh.closePath();
  var hole=new T.Path(); hole.moveTo(-W/2+f,-H/2+f); hole.lineTo(-W/2+f,H/2-f); hole.lineTo(W/2-f,H/2-f); hole.lineTo(W/2-f,-H/2+f); hole.closePath(); sh.holes.push(hole);
  var fr=new T.Mesh(new T.ExtrudeGeometry(sh,{depth:d-.2,bevelEnabled:true,bevelThickness:.1,bevelSize:.1,bevelSegments:2,curveSegments:1}),M(wood)); fr.position.set(cx,y0+H/2,.2); add(g,fr);
  box0(g,W-2*f+.1,H-2*f+.1,.3,x0+f-.05,y0+f-.05,.28,0xf7f4ee);
  var mw=1.7, pw=W-2*f-2*mw, ph=H-2*f-2*mw; var m=new T.Mesh(flipV(new T.PlaneGeometry(pw,ph)),PIC(t)); m.position.set(cx,y0+H/2,.6); m.userData.keep=true; add(g,m); }

/* trailing plants: heart-shaped leaves folded along the midrib, on stems that curve out over the rim and hang */
var VGREENS=[0x2f6a36,0x3a7a3e,0x417f43,0x4f8f47,0x2a5f33,0x5c9a50,0x356f3a], VNEW=[0x86b860,0x9cc46c,0x74ad58];
var heartGeo=(function(){ var s=new T.Shape(); s.moveTo(0,0); s.bezierCurveTo(-.02,.16,.1,.34,.3,.36); s.bezierCurveTo(.55,.38,.8,.2,1,0); s.bezierCurveTo(.8,-.2,.55,-.38,.3,-.36); s.bezierCurveTo(.1,-.34,-.02,-.16,0,0);
  var g=new T.ShapeGeometry(s,7); g.rotateX(-Math.PI/2); var P=g.attributes.position; for(var i=0;i<P.count;i++){ var x=P.getX(i), z=P.getZ(i); P.setY(i,Math.abs(z)*.32-.1*x*x); } g.computeVertexNormals(); return g; })();
function vleaf(g,len,x,y,z,yaw,pitch,c){ var m=new T.Mesh(heartGeo,ML(c)); m.scale.set(len,len,len*.92); m.position.set(x,y,z); m.rotation.order='YZX'; m.rotation.y=yaw; m.rotation.z=pitch; return add(g,m); }
/* one vine: from (x,y,z) on the rim it leans out along (ox,oz), then hangs L inches, swaying a little */
function vine(g,x,y,z,ox,oz,L,big){ big=big||4.3; var sw=drr(.3,1)*Math.min(1,big/4.3), ph=drr(0,6.283), pts=[new T.Vector3(x,y,z), new T.Vector3(x+ox*.9,y+.5,z+oz*.9)], n=Math.max(3,Math.round(L/7));
  for(var i=1;i<=n;i++){ var t=i/n; pts.push(new T.Vector3(x+ox*(1.3+.2*t)+Math.sin(ph+t*4)*sw*t,y-L*t,z+oz*(1.3+.2*t)+Math.cos(ph*1.7+t*3.3)*sw*t)); }
  var curve=new T.CatmullRomCurve3(pts), stem=new T.Mesh(new T.TubeGeometry(curve,Math.max(10,Math.round(L*.9)),.085,5,false),M(0x4b7a3c)); add(g,stem);
  var count=Math.max(3,Math.round(L/2.1)), side=dr()<.5?1:-1, base=Math.atan2(-oz,ox);
  for(var k=0;k<count;k++){ var u=(k+.6)/count*.985+.012, p=curve.getPointAt(Math.min(.999,u)), tip=u>.86, len=(tip?drr(.36,.56):drr(.68,1))*big*(1-.18*u);
    side=-side; vleaf(g,len,p.x,p.y,p.z,base+side*drr(.7,1.5)+drr(-.3,.3),drr(-1.25,-.55),tip&&dr()<.7?dpick(VNEW):dpick(VGREENS)); } }
/* leaves standing up and arching out of a pot or trough, round a centre */
function mound(g,x,y,z,rx,rz,n,size){ for(var i=0;i<n;i++){ var a=i/n*6.283+drr(0,.5), r=Math.sqrt(dr()), px=x+Math.cos(a)*rx*r, pz=z+Math.sin(a)*rz*r, h=drr(.6,3.2)*(1.15-r*.5);
    seg(g,[px,y,pz],[px+Math.cos(a)*.5,y+h,pz+Math.sin(a)*.5],.07,0x4b7a3c); vleaf(g,size*drr(.75,1.1),px+Math.cos(a)*.5,y+h,pz+Math.sin(a)*.5,-a+drr(-.5,.5),drr(-.25,.75)*(.4+r),dr()<.15?dpick(VNEW):dpick(VGREENS)); } }
var POTS=[[0xb4633f,0],[0xf1efe8,1],[0x2c2e31,0],[0xd9cdb6,1]];
function nicePot(g,x,y,z,r,h){ var p=dpick(POTS), mat=p[1]?MP(p[0],55):M(p[0]);
  lathe(g,[[0,.15],[r*.66,0],[r*.72,.2],[r*.96,h*.86],[r*1.04,h*.88],[r*1.04,h],[r*.92,h],[r*.9,h*.9],[0,h*.88]],x,y,z,mat,28); cyl(g,r*.88,.2,x,y+h*.86,z,0x2b2118,r*.88); return y+h; }
var pothos0=pothos;
pothos=function(g,x,z,y,len,s){ s=s||8; ghost(g,function(q){ pothos0(q,x,z,y,len,s); });
  var r=s*.45, t=nicePot(g,x,y,z,r,s*.5); mound(g,x,t-.3,z,r*.7,r*.7,14,s*.5);
  var n=6; for(var k=0;k<n;k++){ var a=k/n*6.283+drr(0,.6); vine(g,x+Math.cos(a)*r*.8,t-.1,z+Math.sin(a)*r*.8,Math.cos(a)*r*.3,Math.sin(a)*r*.3,len*drr(.45,1),s*.46); } };
/* a trough planter (the three on the loft half wall): leaves filling the top, vines hanging down the living-room side */
function trough(g,x,y,z,w,h,d){ box(g,w,h,d,x-w/2,y,z,0x2e3136); box0(g,w-1.1,.2,d-1.1,x-w/2+.55,y+h-.12,z+.55,0x2b2118);
  mound(g,x,y+h-.1,z+d/2,w/2-1.2,d/2-1,26,4.4);
  for(var v=0;v<7;v++){ var vx=x-w/2+1+v*(w-2)/6+drr(-.5,.5); vine(g,vx,y+h-.1,z+d-.7,drr(-.15,.15),.75,drr(16,48)); } }

/* bedding laid over a box (x0..x1 across, zh..z1 from the head toward the foot, its top at y = top): flat on top with
   a few soft ripples, rounding over the edges and hanging `hang` inches down the sides (and the foot, if `foot`) */
function drape(g,x0,x1,zh,z1,top,hang,c,r,foot,wave){ wave=wave===undefined?.2:wave; var nx=72, nz=60, P=[], I=[], arc=r*Math.PI/2;
  var X0=x0-hang-arc, X1=x1+hang+arc, Z1=foot?z1+hang+arc:z1;
  for(var j=0;j<=nz;j++){ for(var i=0;i<=nx;i++){ var u=X0+(X1-X0)*i/nx, v=zh+(Z1-zh)*j/nz;
    var ox=u<x0?u-x0:(u>x1?u-x1:0), oz=v>z1?v-z1:0, d=Math.sqrt(ox*ox+oz*oz), px=u, pz=v, py=top;
    py+=.07*Math.sin(u*.21+v*.07)+.05*Math.sin(v*.33-u*.05)+.035*Math.sin(u*.9+v*.4);
    if(d>0){ var nxo=ox/d, nzo=oz/d, out, down;
      if(d<=arc){ var a=d/r; out=r*Math.sin(a); down=r*(1-Math.cos(a)); } else { var t=d-arc, f=Math.min(1,t/hang); out=r; down=r+t;
        /* folds in the hanging part: in and out by up to `wave`, never past the frame's edge */
        var along=ox!==0&&oz===0?v:u; out+=wave*(.5+.5*Math.sin(along*.31+1.7))*f-wave*.6*(.5+.5*Math.sin(along*.83))*f; }
      px=(ox!==0?(ox<0?x0:x1):u)+nxo*out; pz=(oz!==0?z1:v)+nzo*out; py=top-down; }
    P.push(px,py,pz); } }
  for(var b=0;b<nz;b++){ for(var a2=0;a2<nx;a2++){ var k=b*(nx+1)+a2; I.push(k,k+nx+1,k+1,k+1,k+nx+1,k+nx+2); } }
  var geo=new T.BufferGeometry(); geo.setAttribute('position',new T.Float32BufferAttribute(P,3)); geo.setIndex(I); geo.computeVertexNormals();
  geo.setAttribute('uv',new T.Float32BufferAttribute(new Float32Array(P.length/3*2),2));
  var m=new T.Mesh(geo,FAB(c)); return add(g,m); }

/* a throw pillow: two faces sewn round the edge, fullest in the middle, its sides drawn in a little between the corners */
function pillowGeo(w,h,t){ var n=16, P=[], I=[];
  [1,-1].forEach(function(sd){ var base=P.length/3;
    for(var j=0;j<=n;j++){ for(var i=0;i<=n;i++){ var u=i/n*2-1, v=j/n*2-1, e=Math.pow(Math.max(0,(1-Math.pow(Math.abs(u),3))*(1-Math.pow(Math.abs(v),3))),.36);
      P.push(u*w/2*(1-.075*(1-v*v)), v*h/2*(1-.075*(1-u*u)), sd*t/2*e); } }
    for(var b=0;b<n;b++){ for(var a=0;a<n;a++){ var k=base+b*(n+1)+a, r=k+1, up=k+n+1, ur=up+1; if(sd>0){ I.push(k,r,ur,k,ur,up); } else { I.push(k,ur,r,k,up,ur); } } } });
  var g=new T.BufferGeometry(); g.setAttribute('position',new T.Float32BufferAttribute(P,3)); g.setIndex(I); g.computeVertexNormals();
  g.setAttribute('uv',new T.Float32BufferAttribute(new Float32Array(P.length/3*2),2)); return g; }
function pillow(g,w,h,t,x,y,z,c,yaw,lean,roll){ var m=new T.Mesh(pillowGeo(w,h,t),typeof c==='number'?FAB(c):c); m.position.set(x,y,z); m.rotation.order='YXZ'; m.rotation.y=yaw||0; m.rotation.x=lean||0; m.rotation.z=roll||0; return add(g,m); }
var VELM={}; function VELVET(c){ if(!VELM[c]){ VELM[c]=new T.MeshLambertMaterial({color:c}); VELM[c].userData.cls='velvet'; } return VELM[c]; }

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
  /* the mattress, a duvet that drapes over the sides and the foot with soft folds, the sheet turned down over it,
     a throw across the foot, and pillows: two to sleep on, two shams standing against the headboard, two cushions and a lumbar */
  soft(g,72,11,84,x0+1,13.4,z0+5.8,0xf5f2eb,3);
  drape(g,x0+1,x0+73,z0+30,z0+89.8,24.5,10.5,0xefe9dd,.85,true,.25);
  soft(g,72.6,2.6,7.5,x0+.7,23.9,z0+26.6,0xf7f5f0,1.3);
  drape(g,x0+1,x0+73,z0+62,z0+80,25.45,12,0x5f7357,1.15,false,.1);
  [x0+20.5,x0+53.5].forEach(function(x,i){ pillow(g,31,19,6.8,x,28.2,z0+15.5,0xfbfaf6,i?.03:-.03,-1.2,0); });
  [x0+19.5,x0+54.5].forEach(function(x,i){ pillow(g,26,20,6.4,x,34.2,z0+11,0x9fb09a,i?-.05:.05,-.36,i?.02:-.02); });
  [cx-9.8,cx+9.8].forEach(function(x,i){ pillow(g,17,17,5.6,x,33.4,z0+17.8,VELVET(0x8a6f66),i?-.1:.1,-.3,i?-.04:.04); });
  pillow(g,17,9,4.6,cx,30.6,z0+23.4,0xf1ede4,0,-.22,0);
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
[[35,62,7,0x2f6f73,0xf1e8cf],[34,81,6,0xc4533a,0xf1e8cf],[112,76,7,0xe0b040,0x1b2a3a]].forEach(function(s){ basket(D0,s[0],s[1],s[2],s[3],s[4]); });
lights(D0,30,86,1.5,122,1.5,18); pothos(D0,47.5,3.2,71.3,14,6);
makePiece('corner','Corner cabinet','main',0,function(g){ extrude(g,[[124,0],[100.5,0],[100.5,9.8],[114.2,23.5],[124,23.5]],31,0,0xf3f0ea); extrude(g,[[124.5,0],[100,0],[100,10],[114,24],[124.5,24]],1.7,31,0x6b4a2e); fern(g,112,8,32.7,8); });
makePiece('table','Extendable dining table (63–79″)','main',0,function(g){ extTable(g,43.49,50,false); fern(g,75,65.7,29.92,6.5); });
[55,75,95].forEach(function(x,i){ makePiece('chairN'+i,'Dining chair','main',0,function(g){ tuftChair(g,x,46,0); }); makePiece('chairS'+i,'Dining chair','main',0,function(g){ tuftChair(g,x,86,Math.PI); }); });
makePiece('tent','Grow tent 2×2','main',300,function(g){ box(g,23,60,23,1.2,0,3,0x1f2225); box(g,.4,54,.6,24.3,3,14,STEEL); box(g,.3,12,14,24.25,42,7,MB(0xd77bff)); });
makePiece('pantry','Pantry shelves','main',0,function(g){ [10,24,38,52].forEach(function(y){ box(g,20,1,31,2,y,33,0xd9c9a8); for(var s=0;s<5;s++){ var c=pick([0xc4533a,0xe0bf7a,0x6b8fb3,0xf2efe9,0x7fa35a,0x8a623b]); if(rnd()<.5){ cyl(g,2,rr(4,7),6+rnd()*11,y+1,36+s*5.6,c,2,10); } else { box(g,5,rr(5,8),4,3+rnd()*11,y+1,34+s*5.6,c); } } }); [[2,33],[2,62.8],[20.8,33],[20.8,62.8]].forEach(function(p){ box(g,1.2,60,1.2,p[0],0,p[1],0xd9c9a8); }); });
makePiece('greenwall','Green wall','main',20,function(g){ box(g,5,66,26,.6,0,73,0x33291f); box(g,6.5,62,24,1,3,74,0x1d4426); box(g,10,5,28,.4,0,72,BLK); box(g,3,1.2,26,7,67,73,MB(0xfff1c9));
  ghost(g,function(o){ for(var gz=0;gz<6;gz++){ for(var gy=0;gy<13;gy++){ var lz=76+gz*4+rr(-1.3,1.3),ly=8+gy*4.6+rr(-1.3,1.3); leaf(o,rr(8,12),rr(.6,.9),7.5,ly,lz,rr(-.4,.4),rr(-.5,.5)); leaf(o,rr(7,10),rr(.6,.9),.8,ly,lz,Math.PI+rr(-.4,.4),rr(-.5,.5)); } } });
  /* planted thick: a layer of broad leaves lying over one another like shingles, with ferns arching out past them */
  /* (every leaf is turned only as far as keeps its tip inside the panel's own width: the wall's outline is unchanged) */
  function turn(z,len,half){ var lo=Math.max(0,z-72.4-half), hi=Math.max(0,99.7-z-half), off=drr(-1,1); off=off<0?-Math.min(lo,-off*len*.85):Math.min(hi,off*len*.85); return -Math.asin(Math.max(-1,Math.min(1,off/len))); }
  for(var wz=0;wz<10;wz++){ for(var wy=0;wy<24;wy++){ var len=drr(3.4,6), z=75.2+wz*2.3+drr(-.8,.8)+(wy%2)*1.1, y=7.5+wy*2.5+drr(-.9,.9);
    vleaf(g,len,7.4+drr(0,1.6),y,z,turn(z,len,len*.36),drr(-1.15,-.25),dr()<.12?dpick(VNEW):dpick(VGREENS)); } }
  for(var ff=0;ff<34;ff++){ var fz=76+drr(0,20), fy=9+drr(0,54), n=5+Math.floor(dr()*3);
    for(var fk=0;fk<n;fk++){ var fl=drr(7.5,10.8), z2=fz+drr(-.6,.6); leaf(g,fl,drr(.2,.32),7.6,fy+drr(-.6,.6),z2,turn(z2,fl,fl*.17),drr(-.75,.2),dpick([0x2f6a36,0x3a7a3e,0x4f8f47,0x2a5f33])); } } });
makePiece('rug','Area rug','main',0,function(g){ flat(g,66,46,31,.12,149.5,new T.MeshLambertMaterial({map:rugT('#d9cdb8','#7b6a55','rgba(120,100,80,.25)')})); },null,'rug');
makePiece('tv','TV stand + 65" TV','main',150,function(g){ var q=sub(g,9,0,-.5);
  box(q,15.5,17,58,150,3,106,0x6b4a2e); [[151,107],[164,107],[151,162.5],[164,162.5]].forEach(function(p){ box(q,1.2,3,1.2,p[0],0,p[1],BLK); }); box(q,.3,13,.4,149.85,5,125.3,0x4a3320); box(q,.3,13,.4,149.85,5,144.6,0x4a3320);
  box(q,1.6,33,57,155.5,23,106.5,0x0b0d10); wallpic(q,54.5,30.5,155.4,39.5,135,new T.MeshBasicMaterial({map:tvT()}),-Math.PI/2); box(q,8,1,20,153,20,125,0x15171a); box(q,3.4,2.6,34,150.6,20,118,0x1a1c20); });
makePiece('shoe','Shoe cabinet','main',0,function(g){ var q=sub(g,-35.5,0,57);
  box(q,17,48,32,193,0,108,0xf4f2ec); for(var sl=0;sl<10;sl++){ box(q,.3,20,.5,192.75,24,110+sl*3,0xddd8cc); } box(q,.3,.5,30,192.7,22,109,0x9aa1a8); pothos(q,201,114,48,10,7); fern(q,201,130,48,6); });
makePiece('sofa','U sectional','main',0,function(g){ var q=sub(g,0,0,10), SOFA=0x595c63, SOFB=0x4b4e55, SOFC=0x62656d;
  /* an upholstered base rail on short dark feet (so there is a line of shadow under it), the back upholstered too */
  [[6,106,46.4,30.7],[6,136.7,30,50.4],[6,187.1,46.4,30.7]].forEach(function(b){ soft(q,b[2],5.6,b[3],b[0],1.5,b[1],SOFB,1.3);
    [[2.4,2.4],[b[2]-2.4,2.4],[2.4,b[3]-2.4],[b[2]-2.4,b[3]-2.4]].forEach(function(f){ cyl(q,1.15,1.6,b[0]+f[0],0,b[1]+f[1],BLK,.9); }); });
  soft(q,39,10,30.2,13.2,7,106.2,SOFA,3); soft(q,39,10,30.2,13.2,7,187.3,SOFA,3); soft(q,22.5,10,25,13.3,7,136.9,SOFA,3); soft(q,22.5,10,25,13.3,7,161.9,SOFA,3);
  soft(q,8,28.5,111.8,6,1.5,106,SOFB,2.2);
  /* back cushions lean into the back a little, as they do once someone has sat there */
  [106.5,135,163,191].forEach(function(z){ var m=soft(q,7,16.8,26.6,13.7,16.6,z,SOFC,3); m.rotation.z=.07; });
  /* throw pillows propped against the back, and a folded throw on the chaise */
  pillow(q,13.5,13.5,6.4,24.3,23.7,115.6,0xd8c7a3,Math.PI/2+.16,-.3,.05); pillow(q,13.5,13.5,6.4,24.3,23.7,208.4,0x2f3136,Math.PI/2-.14,-.3,-.04);
  pillow(q,12,12,5.8,23.9,23,155.2,VELVET(0x7a8f7a),Math.PI/2+.06,-.27,.03);
  soft(q,22,1.5,16,29,16.9,191.5,0xcdb89a,.7); soft(q,21.4,1.2,15.4,29.3,18.1,191.8,0xcdb89a,.6); for(var fr=0;fr<26;fr++){ box0(q,.14,.1,1.3,29.5+fr*.82,17,207.3,0xbfa988); } },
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
[42.6,63.2,83.6].forEach(function(cx,i){ framed(D1,cx,54,15,19,artT(i)); });
box(D1,13,1,6.5,108,57,0,0x8a623b); pothos(D1,114.5,3.4,58,24,7);
makePiece('desk','Desk + monitor + lamp','loft',150,function(g){ var q=sub(g,0,0,2.5);
  box(q,56,1.6,24,35.2,28.4,106,0x8a623b); [[35.6,106.5],[89.8,106.5],[35.6,128],[89.8,128]].forEach(function(p){ box(q,1.4,28.4,1.4,p[0],0,p[1],BLK); });
  box(q,24,14,1,51.2,33,126.4,0x101215); box(q,22.6,12.6,.2,51.9,33.7,126.2,MB(0x8fb6d9)); box(q,6,3,3,60.2,30,125.4,0x101215); box(q,14,.5,9,56.2,30,112,0xb9c0c7);
  cyl(q,2.6,.6,85.6,30,124,BLK); seg(q,[85.6,30,124],[85.6,43,121],.35,BLK); cyl(q,3,4,85.6,42,119.5,0xe0b040,1.6); herb(q,41,123,30,5); });
makePiece('deskchair','Desk chair','loft',0,function(g){ var q=sub(g,0,0,2.5);
  /* (the outline it always had, kept by a hidden stand-in) */
  ghost(q,function(o){ soft(o,18,17,2.6,54.2,18,102.4,0x2f3136,1.2); soft(o,17,3,13,54.7,15.5,104.5,0x2f3136,1.3); box(o,1,15.5,1,62.7,0,110,BLK); cyl(o,9,1.2,63.2,0,111,BLK,9,5); });
  /* an office chair: five-star base on casters, a gas lift, a padded seat, a mesh back on a curved frame, arms */
  var cx=63.2, cz=111, frame=0x1c1d20, MESH=0x2b2d31;
  for(var k=0;k<5;k++){ var a=k/5*6.283+.3, ex=cx+Math.cos(a)*8.2, ez=cz+Math.sin(a)*8.2;
    seg(q,[cx,3.1,cz],[ex,2.2,ez],.55,frame); cyl(q,.55,1,ex,1.2,ez,frame,.55); ball(q,.95,ex,.95,ez,0x111214,1.1,.9,.7); }
  cyl(q,1.6,2.4,cx,2.2,cz,frame,1.6); cyl(q,.75,8.4,cx,4.4,cz,0x9a9ea4,.75); cyl(q,1.2,3.2,cx,7.6,cz,frame,1.2);
  box(q,9,1,9,cx-4.5,12.2,cz-4.5,frame);
  soft(q,17.4,3.2,16,cx-8.7,13,cz-7.4,0x2f3136,1.5);
  /* the back: a curved frame holding stretched mesh, joined to the seat by a spine */
  seg(q,[cx,13.6,cz-6],[cx,16,cz-8.2],.7,frame); seg(q,[cx,16,cz-8.2],[cx,20.5,cz-8.7],.7,frame);
  var bw=16, bh=16.4, by=18, bz=cz-8.6, n=14, pts=[];
  for(var i=0;i<=n;i++){ var t=i/n*2-1; pts.push([cx+t*bw/2, bz+ (t*t)*1.8]); }
  for(var i2=0;i2<n;i2++){ var A=pts[i2], B=pts[i2+1], w=Math.hypot(B[0]-A[0],B[1]-A[1]);
    var pane=new T.Mesh(new T.BoxGeometry(w+.05,bh,.35),M(MESH)); pane.position.set((A[0]+B[0])/2,by+bh/2,(A[1]+B[1])/2); pane.rotation.y=-Math.atan2(B[1]-A[1],B[0]-A[0]); add(q,pane); }
  [by,by+bh].forEach(function(y){ for(var i3=0;i3<n;i3++){ seg(q,[pts[i3][0],y,pts[i3][1]],[pts[i3+1][0],y,pts[i3+1][1]],.45,frame); } });
  [pts[0],pts[n]].forEach(function(p){ seg(q,[p[0],by,p[1]],[p[0],by+bh,p[1]],.45,frame); });
  soft(q,9,3,1.4,cx-4.5,by+3.5,bz+.6,0x2f3136,.6);
  /* arms */
  [-1,1].forEach(function(sd){ var ax=cx+sd*7.8; seg(q,[cx+sd*4.4,13.2,cz-1],[ax,15.5,cz-1],.5,frame); seg(q,[ax,15.5,cz-1],[ax,21.5,cz-2.5],.5,frame);
    soft(q,2.6,1.3,9,ax-1.3,21.2,cz-6.5,0x1b1c1f,.5); });
});
makePiece('swivel','43" TV on swivel arm','loft',80,function(g){ var q=sub(g,0,0,2.5);
  var m=new T.Mesh(new T.BoxGeometry(1.5,22,38),M(0x0b0d10)); m.position.set(14,46,113); m.rotation.y=Math.PI/4; add(q,m); wallpic(q,36,20,14.65,46,112.35,new T.MeshBasicMaterial({map:tvT()}),Math.PI*3/4); box(q,14,1.6,1.6,0,45,112.2,0x555a60); box(q,1,8,8,0,42,109,0x555a60); },null,'wall');
makePiece('loftplant','Monstera','loft',0,function(g){ monstera(g,11,125.5,0,18); },null,'plant');
(function(){ var q=sub(D1,0,0,2.5);
  [16,60,104].forEach(function(x){ ghost(q,function(o){ box(o,15,6,6,x-7.5,34,134.5,0x33363b); ball(o,3.6,x-3.5,41,137.5,0x3d9146,1.2,.8,1); ball(o,3.6,x+3.5,41,137.5,0x2f7d3a,1.2,.8,1); for(var s=0;s<14;s++){ leaf(o,rr(5,7.5),.85,x+rr(-6,6),40,137.5,rr(0,6.283),rr(-.2,.8)); } for(var v=0;v<5;v++){ var L=rr(18,50),vx=x-6+v*3; seg(o,[vx,35,141],[vx,35-L,141],.14,0x3c6b33); for(var k=0;k<L/2.6;k++){ leaf(o,rr(4,5.6),.9,vx,35-k*2.6,141,rr(0,6.283),rr(-1.3,-.5),pick([0x4fa457,0x6dbb62,0x3d9146,0x8cc86a])); } } });
    trough(q,x,34,134.5,15,6,6); }); })();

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
