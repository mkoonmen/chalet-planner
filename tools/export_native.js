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
  tuftChair:['Tufted dining chair (cream)',0,function(g){ tuftChair(g,0,0,0); }]
};
Object.keys(X).forEach(function(k){ CAT[k]=X[k]; });

/* --- material + texture tables --- */
var MATS=[], mkey={}, TEX=[], timg=new Map();
function texId(t){ if(!t||!t.image){ return -1; } var img=t.image; if(timg.has(img)){ return timg.get(img); } var id=TEX.length; TEX.push(img.toDataURL('image/png')); timg.set(img,id); return id; }
function matId(m){ var c=m.color||new T.Color(1,1,1), info={k:m.isMeshBasicMaterial?'unlit':(m.isMeshPhongMaterial?'phong':'lambert'),c:[+c.r.toFixed(4),+c.g.toFixed(4),+c.b.toFixed(4)],o:+(m.opacity==null?1:m.opacity).toFixed(3),t:!!(m.transparent&&m.opacity<1),d:m.side===T.DoubleSide,sh:m.shininess||0,tx:texId(m.map)}; if(m.userData&&m.userData.metal){ info.mt=m.userData.metal; }
  var key=JSON.stringify(info); if(!(key in mkey)){ mkey[key]=MATS.length; MATS.push(info); } return mkey[key]; }

/* --- binary buffer --- */
var chunks=[], off=0;
function put(ta){ var b=new Uint8Array(ta.buffer.slice(ta.byteOffset,ta.byteOffset+ta.byteLength)); var o=off; chunks.push(b); off+=b.byteLength; var pad=(4-off%4)%4; if(pad){ chunks.push(new Uint8Array(pad)); off+=pad; } return o; }

/* gather meshes under root (filter decides), in the frame of `ref` (inverse world of ref; null = world) */
function unit(root,ref,filter){ root.updateMatrixWorld(true); var inv=new T.Matrix4(); if(ref){ ref.updateMatrixWorld(true); inv.copy(ref.matrixWorld).invert(); }
  var by={}, bb=new T.Box3();
  root.traverse(function(o){ if(!o.isMesh||o.isSprite){ return; } if(filter&&!filter(o)){ return; }
    var mx=new T.Matrix4().multiplyMatrices(inv,o.matrixWorld), nm=new T.Matrix3().getNormalMatrix(mx), flip=mx.determinant()<0;
    var g=o.geometry, P=g.attributes.position, N=g.attributes.normal, U=g.attributes.uv, I=g.index, mat=Array.isArray(o.material)?o.material[0]:o.material;
    var id=matId(mat), cast=o.castShadow&&!(mat.transparent&&mat.opacity<1), key=id+(cast?'s':'n'), S=by[key]||(by[key]={m:id,s:cast,tex:mat.map||null,p:[],n:[],u:[],i:[],map:new Map()});
    var v=new T.Vector3(), nn=new T.Vector3(), rep=mat.map?mat.map.repeat:null, ofs=mat.map?mat.map.offset:null;
    function vert(k){ v.fromBufferAttribute(P,k).applyMatrix4(mx); bb.expandByPoint(v); if(N){ nn.fromBufferAttribute(N,k).applyMatrix3(nm).normalize(); } else { nn.set(0,1,0); }
      var uu=0,vv=0; if(U&&S.tex){ uu=U.getX(k)*rep.x+ofs.x; vv=U.getY(k)*rep.y+ofs.y; }
      var h=[Math.round(v.x*200),Math.round(v.y*200),Math.round(v.z*200),Math.round(nn.x*50),Math.round(nn.y*50),Math.round(nn.z*50),Math.round(uu*500),Math.round(vv*500)].join(',');
      var ix=S.map.get(h); if(ix!==undefined){ return ix; } ix=S.p.length/3; S.p.push(v.x,v.y,v.z); S.n.push(nn.x,nn.y,nn.z); if(S.tex){ S.u.push(uu,vv); } S.map.set(h,ix); return ix; }
    var cnt=I?I.count:P.count;
    for(var t=0;t<cnt;t+=3){ var a=I?I.getX(t):t, b=I?I.getX(t+1):t+1, c=I?I.getX(t+2):t+2; var A=vert(a),B=vert(b),C=vert(c); if(flip){ S.i.push(A,C,B); } else { S.i.push(A,B,C); } }
    if(mat.side===T.DoubleSide){ /* flagged on the material; app turns off culling */ } });
  var subs=Object.keys(by).map(function(k){ var S=by[k], vc=S.p.length/3;
    return {m:S.m,s:S.s,vc:vc,ic:S.i.length,p:put(new Float32Array(S.p)),n:put(new Float32Array(S.n)),u:S.tex?put(new Float32Array(S.u)):-1,i:put(new Uint32Array(S.i))}; });
  return {subs:subs,bb:bb.isEmpty()?[0,0,0,0,0,0]:[bb.min.x,bb.min.y,bb.min.z,bb.max.x,bb.max.y,bb.max.z].map(function(x){ return +x.toFixed(2); })}; }

var OUT={units:{},pieces:[],catalog:[],mats:MATS,tex:TEX};
var isRoof=function(o){ var p=o; while(p){ if(p.userData&&p.userData.roof){ return true; } p=p.parent; } return false; };
var extSet=new Set(exts);
OUT.units.shell_main=unit(G,null,function(o){ return !isRoof(o)&&!extSet.has(o); });
OUT.units.shell_loft=unit(GL,null,function(o){ return !isRoof(o); });
OUT.units.roof=unit(scene,null,function(o){ return isRoof(o); });
OUT.units.ext=unit(G,null,function(o){ return extSet.has(o); });
OUT.units.decor_main=unit(D0,null,null);
OUT.units.decor_loft=unit(D1,F1,null);
function r2(a){ return a.map(function(x){ return +x.toFixed(2); }); }
LIST.forEach(function(P){ if(P.added){ return; } P.wrap.position.set(P.base[0],0,P.base[1]); P.wrap.rotation.y=0; var u=unit(P.wrap,P.wrap,null); OUT.units['p_'+P.id]=u;
  OUT.pieces.push({id:P.id,name:P.name,floor:P.floor,watts:P.watts,kind:P.kind,x:+P.base[0].toFixed(2),z:+P.base[1].toFixed(2),fp:P.fp.map(function(f){ return r2([f[0]-P.base[0],f[1]-P.base[1],f[2]-P.base[0],f[3]-P.base[1]]); }),bb:u.bb}); });
var tmp=new T.Group(); scene.add(tmp);
Object.keys(CAT).forEach(function(k){ var c=CAT[k], inner=new T.Group(); tmp.add(inner); c[2](inner); bake(inner); inner.updateMatrixWorld(true);
  var bb=new T.Box3().setFromObject(inner), ce=bb.getCenter(new T.Vector3()); inner.position.set(-ce.x,0,-ce.z); var u=unit(inner,tmp,null); tmp.remove(inner);
  var kind=c[3]||'', fp=kind==='plant'?[-7,-7,7,7]:r2([bb.min.x-ce.x,bb.min.z-ce.z,bb.max.x-ce.x,bb.max.z-ce.z]);
  OUT.units['c_'+k]=u; OUT.catalog.push({key:k,name:c[0],watts:c[1],kind:kind,fp:[fp],bb:u.bb}); });
var total=chunks.reduce(function(a,b){ return a+b.byteLength; },0), all=new Uint8Array(total), o=0; chunks.forEach(function(b){ all.set(b,o); o+=b.byteLength; });
var bin='', CH=0x8000; for(var i=0;i<all.length;i+=CH){ bin+=String.fromCharCode.apply(null,all.subarray(i,i+CH)); }
OUT.bin=btoa(bin); OUT.binBytes=total;
var pre=document.createElement('pre'); pre.id='exp'; pre.textContent=JSON.stringify(OUT); document.body.appendChild(pre);
})();
</script>
