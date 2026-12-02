<script>
/* ===== Native-app export: turns the approved three.js Chalet into mesh data the iPhone app loads.
   Output (in <pre id="exp">): JSON with base64 binary + PNG textures. Units are inches. ===== */
(function(){
/* --- more catalog pieces for the native app --- */
var WOOD=0x8a623b, DARK=0x2a2c30;
function lsec(g){ var B=0x4b4e55,C=0x6d7077,K=0x62656d; box(g,104,7,38,0,0,0,B); box(g,38,7,34,66,0,38,B); soft(g,8,24,37,0,4,.5,C,3); soft(g,104,18,9,0,13,1,K,3);
  for(var i=0;i<3;i++){ soft(g,30,9,27,8.4+i*31,7,10,C,3); } soft(g,36,9,60,67,7,10,C,3); soft(g,8,24,72,96,4,.5,C,3); }
var X={
  lsec:['L sectional',0,lsec],
  ottoman:['Ottoman',0,function(g){ soft(g,30,15,20,0,2,0,0x7b6f63,3); [[1,1],[27,1],[1,17],[27,17]].forEach(function(p){ cyl(g,.8,2,p[0]+1,0,p[1]+1,BLK); }); }],
  recliner:['Recliner',0,function(g){ var C=0x5a4a3e; box(g,36,9,36,0,0,0,0x3b302a); soft(g,7,22,34,0,6,1,C,3); soft(g,7,22,34,29,6,1,C,3); soft(g,22,10,26,7,9,9,C,3); soft(g,22,26,9,7,13,1,C,3); }],
  beanbag:['Bean bag',0,function(g){ ball(g,17,17,12,17,0x3d4a5c,1,.75,1); }],
  bench:['Bench',0,function(g){ box(g,48,1.8,15,0,16.2,0,WOOD); [[1,1],[45.5,1],[1,12.5],[45.5,12.5]].forEach(function(p){ box(g,1.5,16.2,1.5,p[0],0,p[1],BLK); }); }],
  console:['Console table',0,function(g){ box(g,48,1.5,14,0,28.5,0,WOOD); box(g,46,1,12,1,8,1,WOOD); [[0,0],[46.5,0],[0,12.5],[46.5,12.5]].forEach(function(p){ box(g,1.5,28.5,1.5,p[0],0,p[1],BLK); }); }],
  cabinet:['Cabinet',0,function(g){ box(g,36,34,16,0,2,0,0xece8e0); box(g,17.6,30,.3,.2,4,16,0xe2ddd3); box(g,17.6,30,.3,18.2,4,16,0xe2ddd3); box(g,36,2,16,0,0,0,BLK); cyl(g,.4,4,16.5,17,16.5,STEEL); cyl(g,.4,4,19.5,17,16.5,STEEL); }],
  wardrobe:['Wardrobe',0,function(g){ box(g,40,72,22,0,2,0,0xf1eee8); box(g,19.6,68,.3,.2,4,22,0xe6e1d8); box(g,19.6,68,.3,20.2,4,22,0xe6e1d8); box(g,40,2,22,0,0,0,BLK); box(g,.6,10,.8,18.6,32,22.2,STEEL); box(g,.6,10,.8,20.8,32,22.2,STEEL); }],
  mirror:['Floor mirror',0,function(g){ box(g,22,65,1.6,0,0,6,0x1b1c1f); box(g,20,63,.2,1,1,7.65,MP(0xdfe8ee,90)); box(g,1,1,7,10.5,0,0,0x1b1c1f); }],
  officechair:['Office chair',0,function(g){ for(var i=0;i<5;i++){ var a=i/5*6.283; seg(g,[12,1.5,12],[12+Math.cos(a)*11,1,12+Math.sin(a)*11],.7,BLK); ball(g,1.2,12+Math.cos(a)*11,1.2,12+Math.sin(a)*11,BLK); }
    cyl(g,1.2,15,12,2,12,STEEL); soft(g,20,3.5,19,2,17,2.5,0x2c2e33,1.4); soft(g,19,20,2.5,2.5,22,1,0x2c2e33,1.2); box(g,1.2,8,10,1.4,20,6,BLK); box(g,1.2,8,10,21.4,20,6,BLK); }],
  standdesk:['Standing desk',150,function(g){ box(g,55,1.4,28,0,40,0,0xf0ede6); box(g,2.4,38,2.4,6,2,12.8,0xe9e9e9); box(g,2.4,38,2.4,46.6,2,12.8,0xe9e9e9); box(g,3,2,26,5.7,0,1,0xe9e9e9); box(g,3,2,26,46.3,0,1,0xe9e9e9); box(g,24,14,1,15.5,47,5,0x111214); box(g,22.6,12.6,.2,16.2,47.7,6.05,MB(0x29436b)); box(g,1.5,6,1.5,26.7,41.4,5.5,0x111214); }],
  barcart:['Bar cart',0,function(g){ [[0,0],[28,0],[0,16],[28,16]].forEach(function(p){ box(g,1,33,1,p[0],0,p[1],0xc9a25a); }); box(g,29,.8,17,0,30,0,0xc9a25a); box(g,29,.8,17,0,10,0,0xc9a25a);
    for(var b=0;b<5;b++){ bottle(g,4+b*5,5+(b%2)*6,30.8); } for(var c=0;c<4;c++){ cyl(g,1.4,3.2,5+c*5,10.8,9,MP(0xdfe9ee,80),1.6,10); } }],
  plantstand:['Plant stand',0,function(g){ [[0,0,26],[10,0,16],[20,0,6]].forEach(function(s){ box(g,10,1,12,s[0],s[2],0,WOOD); }); box(g,1,27,1,0,0,0,WOOD); box(g,1,27,1,29,0,0,WOOD); box(g,1,27,1,0,0,11,WOOD); box(g,1,27,1,29,0,11,WOOD);
    fern(g,5,6,27,7); herb(g,15,6,17,6); pothos(g,25,6,7,10,6); }],
  bird:['Bird of paradise',0,function(g){ var t=pot(g,0,0,0,8,12); for(var i=0;i<9;i++){ var a=i/9*6.283; seg(g,[0,t,0],[Math.cos(a)*5,t+rr(28,46),Math.sin(a)*5],.5,0x3c6b33); leaf(g,rr(18,26),.42,Math.cos(a)*5,t+rr(30,48),Math.sin(a)*5,-a,rr(.6,1.2)); } },'plant'],
  pothosP:['Pothos',0,function(g){ pothos(g,0,0,0,14,9); },'plant'],
  dartboard:['Dartboard',0,function(g){ var d=new T.Mesh(new T.CylinderGeometry(9,9,1.5,32),new T.MeshLambertMaterial({map:dartT()})); d.rotation.x=Math.PI/2; d.position.set(9,68,1); add(g,d); box(g,24,30,.8,-3,53,-.2,0x1b1c1f); },'wall'],
  wallshelf:['Wall shelf',0,function(g){ box(g,36,1.2,8,0,52,0,WOOD); box(g,1,5,6,4,47,0,BLK); box(g,1,5,6,31,47,0,BLK); pothos(g,8,4,53.2,10,6); bottle(g,20,4,53.2); bottle(g,24,4,53.2); },'wall'],
  boxP:['Plain box (custom size)',0,function(g){ soft(g,24,24,24,0,0,0,0xd9d2c4,1.2); }],
  likimio:['LIKIMIO Cal king bed (green)',30,function(g){ likimioBed(g,0,0,true); }],
  extTable:['Extendable dining table, 63″',0,function(g){ extTable(g,0,0,false); }],
  extTableL:['Extendable dining table, 79″ with leaf',0,function(g){ extTable(g,0,0,true); }],
  tuftChair:['Tufted dining chair (cream)',0,function(g){ tuftChair(g,0,0,0); }],
  person:['Person, 5′10″ (for scale)',0,function(g){ var C=0x9aa7b4;
    ball(g,4.4,0,65.4,0,C); cyl(g,1.8,3.2,0,58.4,0,C,1.8,10); soft0(g,17,24,9,-8.5,35,-4.5,M(C),3.5);
    [-1,1].forEach(function(s){ seg(g,[s*4.2,35.5,0],[s*4.6,2,0],3,C); soft0(g,4.4,2.6,10.5,s*4.6-2.2,0,-3.2,M(0x2f3338),1);
      seg(g,[s*9,56,0],[s*10.4,31,1],1.9,C); ball(g,2.2,s*10.4,29.4,1,C); }); },'scale']
};
Object.keys(X).forEach(function(k){ CAT[k]=X[k]; });


/* ===== The setting at 32 Winding Path (from the satellite view, 1 px ≈ 3″): a 2-row building of
   back-to-back units sharing the roof ridge, Michael's unit mid-row; golf green and bunkers to the south,
   parking lot to the north-east, Winding Path road to the east. Built with the unit's front facing south;
   the app turns the surroundings 180° when the front faces north. ===== */
var SIDING=0xa3a986, SHINGLE=0x2a2b2e, GLASS=MP(0x1b2733,90), WTRIM=0xefeee9;
function unitShell(g,v){ // one ONE-STORY neighbour unit (only the Chalet is two-story), same frame as Michael's: front wall z = 234..239, shared ridge at z = 0
  v=v||0; var W=0xf4f4f0;
  box(g,220,90,5,-5,0,234,SIDING);                                   // front wall
  box(g,48,44,1,20,34,239.2,GLASS); box(g,52,3,2,18,78,239,W); box(g,52,3,2,18,32,239,W); box(g,2,44,2,43,34,239,W);   // window 1
  box(g,48,44,1,96,34,239.2,GLASS); box(g,52,3,2,94,78,239,W); box(g,52,3,2,94,32,239,W); box(g,2,44,2,119,34,239,W);  // window 2
  box(g,24,15,20,108,30,239,0xe6e6e2);                               // window AC
  box(g,48,88,40,154,0,239,SIDING);                                  // entry vestibule
  box(g,32,80,1,162,0,279,W); cyl(g,1,2,190,36,280.3,MP(0xc9c9c9,60)); box(g,4,4,3,176,82,279.5,0xfff6d0);  // white door + porch light
  box(g,3,90,3,152,0,239,W); box(g,3,90,3,201,0,239,W);              // corner trim
  beam(g,[178,99,236],[178,84,286],56,4,SHINGLE);                    // vestibule roof
  beam(g,[104.5,153,0],[104.5,85.5,252],222,5,SHINGLE);              // main low-pitch roof down to the shared ridge
  box(g,222,4,2,-6,84,251,W);                                        // fascia
  if(v%2===0){ cyl(g,3.2,46,40,120,120,0x2a2a2a,0,10); cyl(g,4.5,4,40,166,120,0x2a2a2a,0,10); }   // flue pipe
  if(v%3===1){ box(g,60,40,1,96,-3.4,250,0x6b5a49); }                // patio pad with a grill spot
  [[10,250],[60,252],[136,252],[214,252]].forEach(function(s,k){ if((k+v)%4!==3){ ball(g,rr(10,15),s[0],6,s[1]+rr(-3,3),pick([0x24451c,0x2c5222,0x355e26]),1,.8,1); } });
  box(g,150,14,14,-4,-3,256,0x2c5222);                               // hedge
}
function endWall(g,x0){ var s=new T.Shape(); s.moveTo(-239,0); s.lineTo(239,0); s.lineTo(239,90); s.lineTo(0,153); s.lineTo(-239,90); s.lineTo(-239,0);
  var geo=new T.ExtrudeGeometry(s,{depth:5,bevelEnabled:false}); geo.rotateY(-Math.PI/2); var m=new T.Mesh(geo,M(SIDING)); m.position.x=x0+5; add(g,m);
  box(g,5,82,34,x0+(x0<0?-1:1),0,60,0xf4f4f0); }                       // white utility door on the end
function pad(g,rx,rz,x,z,y,c){ var m=new T.Mesh(new T.CircleGeometry(1,40),M(c)); m.rotation.x=-Math.PI/2; m.scale.set(rx,rz,1); m.position.set(x,y,z); m.receiveShadow=true; g.add(m); return m; }
function tree(g,x,z,h,kind){ var t=-3.5;
  if(kind==='pine'){ cyl(g,2.4,h*.25,x,t,z,0x3b2a1c,1.6,7); for(var k=0;k<3;k++){ cyl(g,h*(.24-k*.06),h*.36,x,t+h*(.18+k*.22),z,pick([0x0f2a12,0x143316,0x0c2410]),0,9); } return; }
  seg(g,[x,t,z],[x+rr(-6,6),t+h*.55,z+rr(-6,6)],h*.035,0x4a3726);
  var c=kind==='fall'?pick([0x7a3a12,0x8f5a14,0x6b4a1a,0x5c2a10]):pick([0x24451c,0x2c5222,0x1f3d18]);
  for(var b=0;b<4;b++){ ball(g,h*rr(.2,.28),x+rr(-h*.15,h*.15),t+h*rr(.62,.82),z+rr(-h*.15,h*.15),c,1,.85,1); } }
function siteBuild(g){ // neighbours on both rows, building ends
  for(var k=-5;k<=5;k++){ if(k!==0){ var a=new T.Group(); a.position.x=k*220; g.add(a); unitShell(a,k+5); }
    var b=new T.Group(); b.position.set(k*220+210,0,0); b.rotation.y=Math.PI; g.add(b); unitShell(b,k+11); }
  endWall(g,-5*220-10); endWall(g,5*220+215);
  [1,-1].forEach(function(sd){ var zc=sd>0?330:-330; box(g,11*220+40,.5,40,-5*220-30,-3.3,zc-20,0x8c8a85);           // front walkway along each row
    for(var k=-5;k<=5;k+=2){ var lx=k*220+105; cyl(g,1.6,118,lx,-3.4,zc+sd*34,0x15161a,0,8); box(g,9,13,9,lx-4.5,114,zc+sd*34-4.5,0xf0ecd8); box(g,12,2,12,lx-6,127,zc+sd*34-6,0x15161a); } }); }
function siteEnv(g){ // ground, golf, trees, parking, road (front faces south: +z south, +x east)
  seed=77;
  pad(g,5200,5200,105,600,-3.6,0x1d340f);
  pad(g,1700,900,-150,2000,-3.5,0x305a14); pad(g,420,300,285,2170,-3.45,0x27661a); cyl(g,.4,60,330,-3.4,2150,0xf4f4f2,.4,6); box(g,.3,10,9,330.2,46,2150,0xd9342b);
  pad(g,190,120,-135,2080,-3.4,0xc0a466); pad(g,240,150,225,2730,-3.4,0xc0a466);
  pad(g,1500,700,-500,-1900,-3.5,0x305a14); pad(g,350,150,-485,-1630,-3.4,0x9c7a5a);
  box(g,820,.6,2100,700,-3.6,-2650,0x0f1012); for(var r=0;r<3;r++){ for(var c=0;c<22;c++){ box(g,2,.4,170,720+r*270,-2.9,-2620+c*95,0xe9e9e6); } }
  for(var cr=0;cr<14;cr++){ var cx=760+(cr%3)*270+rr(-6,6), cz=-2560+Math.floor(cr/3)*400+rr(-40,40), col=pick([0x1b1d22,0x7a7d82,0xd9d9d6,0x3a4a66,0x6b1d1d,0xc9c6bd]);
    soft0(g,70,22,170,cx,-3,cz,M(col),6); soft0(g,60,18,90,cx+5,18,cz+40,MP(0x1b2129,80),5); }
  box(g,300,.6,700,560,-3.6,-660,0x0f1012);
  box(g,260,.6,5200,1600,-3.6,-2500,0x101113); for(var s=0;s<26;s++){ box(g,3,.4,90,1728,-2.9,-2400+s*190,0xd6b43a); }
  [[-1400,500],[-1100,620],[-800,560],[-500,700],[-200,620],[100,760],[400,600],[700,680],[1000,560],[1300,640],[-1250,900],[-950,1000],[-600,1100],[-300,980],[50,1150],[350,1050],[650,1180],[950,1000],[1250,1100],
   [-900,1400],[-500,1500],[-100,1450],[500,1550],[900,1450],[1350,1500],[-1500,-700],[-1450,-1100],[-1300,-1500],[-200,-700],[100,-820],[350,-700],[-650,-760],[1350,-800],[1450,-1300],[1300,-1900],[2000,-600],[2050,200],[2000,900],[2100,1600],[-1900,0],[-1950,700],[-2000,-1200]].forEach(function(p,i){
    var x=p[0], z=p[1]; if(z>0 && z<1000 && Math.abs(x-105)<650){ z+=520; } tree(g,x,z,rr(260,420),i%3===0?'pine':(i%3===1?'fall':'green')); });
}
var siteB=new T.Group(); scene.add(siteB); siteBuild(siteB); bake(siteB);
var siteE=new T.Group(); scene.add(siteE); siteEnv(siteE); bake(siteE);
/* --- material + texture tables --- */
var MATS=[], mkey={}, TEX=[], timg=new Map();
function texId(t){ if(!t||!t.image){ return -1; } var img=t.image; if(timg.has(img)){ return timg.get(img); } var id=TEX.length; TEX.push(img.toDataURL('image/png')); timg.set(img,id); return id; }
/* surface classes the app turns into real materials */
var WOODS={0x8a623b:1,0xa8743a:1,0x6b4a2e:1,0x3a2f25:1,0xd9c9a8:1,0x4a3320:1,0x3a2d22:1,0xb9773f:1,0x8f5a2a:1,0xcf9550:1,0xbb7f3c:1};
var SOFT_UNITS={p_sofa:1,c_sofa3:1,c_love:1,c_arm:1,c_lsec:1,c_recliner:1,c_ottoman:1,c_beanbag:1};
var GEN={fabric:1/7,wood:1/28,leather:1/9};   /* texture repeats per inch for surfaces that had no UVs */
function clsOf(m,unitName){
  if(m.userData&&m.userData.cls){ return m.userData.cls; }
  if(m.map){ return m.map.cls||null; }
  if(m.isMeshBasicMaterial||(m.transparent&&m.opacity<1)||!m.color){ return null; }
  var hx=m.color.getHex();
  if(WOODS[hx]){ return 'wood'; }
  if(unitName&&SOFT_UNITS[unitName]&&m.isMeshLambertMaterial&&hx!==0x232427&&hx!==0x26282c){ return 'fabric'; }
  return null; }
function matId(m,cls){ var c=m.color||new T.Color(1,1,1), info={k:m.isMeshBasicMaterial?'unlit':(m.isMeshPhongMaterial?'phong':'lambert'),c:[+c.r.toFixed(4),+c.g.toFixed(4),+c.b.toFixed(4)],o:+(m.opacity==null?1:m.opacity).toFixed(3),t:!!(m.transparent&&m.opacity<1),d:m.side===T.DoubleSide,sh:m.shininess||0,tx:texId(m.map)}; if(m.userData&&m.userData.metal){ info.mt=m.userData.metal; } if(cls){ info.cl=cls; }
  var key=JSON.stringify(info); if(!(key in mkey)){ mkey[key]=MATS.length; MATS.push(info); } return mkey[key]; }

/* --- binary buffer --- */
var chunks=[], off=0;
function put(ta){ var b=new Uint8Array(ta.buffer.slice(ta.byteOffset,ta.byteOffset+ta.byteLength)); var o=off; chunks.push(b); off+=b.byteLength; var pad=(4-off%4)%4; if(pad){ chunks.push(new Uint8Array(pad)); off+=pad; } return o; }

/* gather meshes under root (filter decides), in the frame of `ref` (inverse world of ref; null = world) */
function unit(root,ref,filter,unitName,tri){ root.updateMatrixWorld(true); var inv=new T.Matrix4(); if(ref){ ref.updateMatrixWorld(true); inv.copy(ref.matrixWorld).invert(); }
  var by={}, bb=new T.Box3();
  root.traverse(function(o){ if(!o.isMesh||o.isSprite){ return; } if(filter&&!filter(o)){ return; }
    var mx=new T.Matrix4().multiplyMatrices(inv,o.matrixWorld), nm=new T.Matrix3().getNormalMatrix(mx), flip=mx.determinant()<0;
    var g=o.geometry, P=g.attributes.position, N=g.attributes.normal, U=g.attributes.uv, I=g.index, mat=Array.isArray(o.material)?o.material[0]:o.material;
    var cls=clsOf(mat,unitName), id=matId(mat,cls), cast=o.castShadow&&!(mat.transparent&&mat.opacity<1), key=id+(cast?'s':'n'), S=by[key]||(by[key]={m:id,s:cast,tex:mat.map||null,gen:(!mat.map&&cls&&GEN[cls])||0,p:[],n:[],u:[],i:[],map:new Map()});
    var v=new T.Vector3(), nn=new T.Vector3(), rep=mat.map?mat.map.repeat:null, ofs=mat.map?mat.map.offset:null;
    function vert(k){ v.fromBufferAttribute(P,k).applyMatrix4(mx); bb.expandByPoint(v); if(N){ nn.fromBufferAttribute(N,k).applyMatrix3(nm).normalize(); } else { nn.set(0,1,0); }
      var uu=0,vv=0; if(U&&S.tex){ uu=U.getX(k)*rep.x+ofs.x; vv=U.getY(k)*rep.y+ofs.y; }
      else if(S.gen){ var ax=Math.abs(nn.x), ay=Math.abs(nn.y), az=Math.abs(nn.z);   /* box mapping: grain runs along x on tops, up the height on sides */
        if(ay>=ax&&ay>=az){ uu=v.x*S.gen; vv=v.z*S.gen; } else if(ax>=az){ uu=v.y*S.gen; vv=v.z*S.gen; } else { uu=v.y*S.gen; vv=v.x*S.gen; } }
      var h=[Math.round(v.x*200),Math.round(v.y*200),Math.round(v.z*200),Math.round(nn.x*50),Math.round(nn.y*50),Math.round(nn.z*50),Math.round(uu*500),Math.round(vv*500)].join(',');
      var ix=S.map.get(h); if(ix!==undefined){ return ix; } ix=S.p.length/3; S.p.push(v.x,v.y,v.z); S.n.push(nn.x,nn.y,nn.z); if(S.tex||S.gen){ S.u.push(uu,vv); } S.map.set(h,ix); return ix; }
    var cnt=I?I.count:P.count;
    var q=new T.Vector3(), ctr=new T.Vector3();
    for(var t=0;t<cnt;t+=3){ var a=I?I.getX(t):t, b=I?I.getX(t+1):t+1, c=I?I.getX(t+2):t+2;
      if(tri){ ctr.set(0,0,0); ctr.add(q.fromBufferAttribute(P,a).applyMatrix4(mx)); ctr.add(q.fromBufferAttribute(P,b).applyMatrix4(mx)); ctr.add(q.fromBufferAttribute(P,c).applyMatrix4(mx)); ctr.multiplyScalar(1/3); if(!tri(ctr.x,ctr.y,ctr.z,o)){ continue; } }
      var A=vert(a),B=vert(b),C=vert(c); if(flip){ S.i.push(A,C,B); } else { S.i.push(A,B,C); } }
    if(mat.side===T.DoubleSide){ /* flagged on the material; app turns off culling */ } });
  var subs=Object.keys(by).filter(function(k){ return by[k].i.length>0; }).map(function(k){ var S=by[k], vc=S.p.length/3;
    return {m:S.m,s:S.s,vc:vc,ic:S.i.length,p:put(new Float32Array(S.p)),n:put(new Float32Array(S.n)),u:(S.tex||S.gen)?put(new Float32Array(S.u)):-1,i:put(new Uint32Array(S.i))}; });
  return {subs:subs,bb:bb.isEmpty()?[0,0,0,0,0,0]:[bb.min.x,bb.min.y,bb.min.z,bb.max.x,bb.max.y,bb.max.z].map(function(x){ return +x.toFixed(2); })}; }

var OUT={units:{},pieces:[],catalog:[],mats:MATS,tex:TEX};
/* The skylight's well, trim, sash and glass sit in the sloped ceiling, so they are exported with the roof and hide with it
   in the plan and cut-away views. The model merges same-coloured parts, so this is decided triangle by triangle. */
var isRoof=function(o){ var p=o; while(p){ if(p.userData&&p.userData.roof){ return true; } p=p.parent; } return false; };
var underG=function(o){ var p=o; while(p){ if(p===G){ return true; } p=p.parent; } return false; };
var inSky=function(x,y,z){ return x>84&&x<136&&z>122&&z<178&&y>138; };
var extSet=new Set(exts);
OUT.units.shell_main=unit(G,null,function(o){ return !isRoof(o)&&!extSet.has(o); },'shell_main',function(x,y,z){ return !inSky(x,y,z); });
OUT.units.shell_loft=unit(GL,null,function(o){ return !isRoof(o); },'shell_loft');
OUT.units.roof=unit(scene,null,function(o){ return isRoof(o)||(underG(o)&&!extSet.has(o)); },null,function(x,y,z,o){ return isRoof(o)||inSky(x,y,z); });
OUT.units.ext=unit(G,null,function(o){ return extSet.has(o); });
OUT.units.decor_main=unit(D0,null,null);
OUT.units.decor_loft=unit(D1,F1,null);
OUT.units.site_build=unit(siteB,null,null);
OUT.units.site_env=unit(siteE,null,null);
function r2(a){ return a.map(function(x){ return +x.toFixed(2); }); }
LIST.forEach(function(P){ if(P.added){ return; } P.wrap.position.set(P.base[0],0,P.base[1]); P.wrap.rotation.y=0; var u=unit(P.wrap,P.wrap,null,'p_'+P.id); OUT.units['p_'+P.id]=u;
  OUT.pieces.push({id:P.id,name:P.name,floor:P.floor,watts:P.watts,kind:P.kind,x:+P.base[0].toFixed(2),z:+P.base[1].toFixed(2),fp:P.fp.map(function(f){ return r2([f[0]-P.base[0],f[1]-P.base[1],f[2]-P.base[0],f[3]-P.base[1]]); }),bb:u.bb}); });
var tmp=new T.Group(); scene.add(tmp);
Object.keys(CAT).forEach(function(k){ var c=CAT[k], inner=new T.Group(); tmp.add(inner); c[2](inner); bake(inner); inner.updateMatrixWorld(true);
  var bb=new T.Box3().setFromObject(inner), ce=bb.getCenter(new T.Vector3()); inner.position.set(-ce.x,0,-ce.z); var u=unit(inner,tmp,null,'c_'+k); tmp.remove(inner);
  var kind=c[3]||'', fp=kind==='plant'?[-7,-7,7,7]:r2([bb.min.x-ce.x,bb.min.z-ce.z,bb.max.x-ce.x,bb.max.z-ce.z]);
  OUT.units['c_'+k]=u; OUT.catalog.push({key:k,name:c[0],watts:c[1],kind:kind,fp:[fp],bb:u.bb}); });
var total=chunks.reduce(function(a,b){ return a+b.byteLength; },0), all=new Uint8Array(total), o=0; chunks.forEach(function(b){ all.set(b,o); o+=b.byteLength; });
var bin='', CH=0x8000; for(var i=0;i<all.length;i+=CH){ bin+=String.fromCharCode.apply(null,all.subarray(i,i+CH)); }
OUT.bin=btoa(bin); OUT.binBytes=total;
var pre=document.createElement('pre'); pre.id='exp'; pre.textContent=JSON.stringify(OUT); document.body.appendChild(pre);
})();
</script>
