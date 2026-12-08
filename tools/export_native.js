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
var SIDING=0xa3a986, SHINGLE=0x2a2b2e, GLASS=MP(0x1b2733,90), WTRIM=0xefeee9, FENCE=0xf2f2ee;
/* The building (satellite: about 275 ft long and 80 ft deep, 15 units per row, two rows back to back).
   Both rows share one long low ridge down the middle (z = ZC). Every third bay is a two-story chalet like
   Michael's, paired front and back so the tall part runs the full depth of the building (that's the full-depth
   roof line on the satellite); the rest are one-story units with a little front-gabled entry, mirrored so the
   entries sit in pairs, with white vinyl privacy fences between some patios (all from the Street View photos). */
var ZC=-151, RIDGE=160, CHALET_BAYS=[-6,-3,0,3,6];
function prof(g,x0,pts,c){ // a wall in the z-y plane (pts are [z,y]) occupying x0-5 … x0
  var s=new T.Shape(); s.moveTo(pts[0][0],pts[0][1]); for(var i=1;i<pts.length;i++){ s.lineTo(pts[i][0],pts[i][1]); }
  var geo=new T.ExtrudeGeometry(s,{depth:5,bevelEnabled:false}); geo.rotateY(-Math.PI/2); var m=new T.Mesh(geo,M(c||SIDING)); m.position.x=x0; return add(g,m); }
function tri(g,pts,z,d,c){ // a flat shape in the x-y plane, d thick from z
  var s=new T.Shape(); s.moveTo(pts[0][0],pts[0][1]); for(var i=1;i<pts.length;i++){ s.lineTo(pts[i][0],pts[i][1]); }
  var m=new T.Mesh(new T.ExtrudeGeometry(s,{depth:d,bevelEnabled:false}),M(c||SIDING)); m.position.z=z; return add(g,m); }
function roofY1(z){ return 90+(RIDGE-90)*(234-z)/(234-ZC); }          // the shared low roof over a front-row unit
function unitShell(g,v,mir){ // one ONE-STORY unit, same frame as Michael's: front wall z = 234..239; mir puts the entry on the left
  v=v||0; var W=0xf4f4f0;
  function X(x,w){ return mir?210-x-w:x; } function P(x){ return mir?210-x:x; }
  box(g,220,90,5,-5,0,234,SIDING);                                   // front wall
  [20,96].forEach(function(wx){ box(g,48,44,1,X(wx,48),34,239.2,GLASS); box(g,52,3,2,X(wx-2,52),78,239,W); box(g,52,3,2,X(wx-2,52),32,239,W); box(g,2,44,2,X(wx+23,2),34,239,W); });
  if(v%4!==2){ box(g,24,15,20,X(108,24),30,239,0xe6e6e2); }           // window AC
  box(g,48,88,40,X(154,48),0,239,SIDING);                            // entry vestibule
  box(g,32,80,1,X(162,32),0,279,W); cyl(g,1,2,P(190),36,280.3,MP(0xc9c9c9,60)); box(g,4,4,3,X(176,4),82,279.5,0xfff6d0);  // white door + porch light
  box(g,3,90,3,X(152,3),0,239,W); box(g,3,90,3,X(201,3),0,239,W);    // corner trim
  // the entry's own little front gable (the bump-outs along the facade)
  beam(g,[P(178),108,258],[P(148),86,258],56,3,SHINGLE); beam(g,[P(178),108,258],[P(208),86,258],56,3,SHINGLE);
  tri(g,[[P(152),88],[P(204),88],[P(178),106]],279,1,SIDING); box(g,3,3,1,X(176.5,3),94,280.2,0xe6e6e2);   // gable + vent
  // the main low roof up to the ridge down the middle of the building
  var ry=RIDGE+2.5; beam(g,[104.5,ry,ZC],[104.5,84,252],222,5,SHINGLE);
  box(g,222,4,2,-6,82.5,251,W);                                      // fascia
  if(v%2===0){ var pz=150; cyl(g,3.2,roofY1(pz)-40,P(40),40,pz,0x2a2a2a,0,10); cyl(g,4.5,4,P(40),roofY1(pz)+8,pz,0x2a2a2a,0,10); }   // flue pipe through the roof
  if(v%3===1){ box(g,60,40,1,X(60,60),-3.4,250,0x6b5a49); }          // patio pad with a grill spot
  if(v%3===0){ box(g,2,68,62,X(-4,2),-3,239,FENCE); box(g,2,4,62,X(-4.5,3),64,239,FENCE); }   // white privacy fence between patios
  [[10,250],[60,252],[136,252],[214,252]].forEach(function(s,k){ if((k+v)%4!==3){ ball(g,rr(10,15),P(s[0]),6,s[1]+rr(-3,3),pick([0x24451c,0x2c5222,0x355e26]),1,.8,1); } });
  box(g,130,14,14,X(8,130),-3,256,0x2c5222);                          // hedge
}
var CH_S=(186-90)/(234-118);                                           // the chalet's steep front pitch (Michael's own roof)
function chaletY(z){ return z>=118?90+(234-z)*CH_S:186; }
function chaletShell(g,v){ // a two-story chalet unit like Michael's, same frame: steep front roof with skylights, tall flat-topped back
  var W=0xf4f4f0;
  box(g,220,90,5,-5,0,234,SIDING);                                   // front wall
  box(g,96,46,1,64,34,239.2,GLASS); box(g,100,3,2,62,80,239,W); box(g,100,3,2,62,32,239,W); box(g,2,46,2,111,34,239,W);   // big front window
  box(g,34,81,1,172,0,239.2,W); box(g,4,4,3,166,84,239.5,0xfff6d0); // door + light
  box(g,3,90,3,-5,0,239,W); box(g,3,90,3,212,0,239,W);
  var e=250, ey=90-(e-234)*CH_S+2.6; beam(g,[105,ey,e],[105,188.6,116],222,5,SHINGLE);   // steep front roof
  box(g,222,4,120,-6,186,-2,SHINGLE);                                 // the tall flat-topped back of the roof
  box(g,222,4,2,-6,ey-4,e-1,W);                                       // fascia
  [[40,60],[150,170]].forEach(function(s){ var za=205, zb=168, x=s[0]+(s[1]-s[0])/2;   // two skylights on the slope
    beam(g,[x,chaletY(za)+5.2,za],[x,chaletY(zb)+5.2,zb],26,1.5,W); beam(g,[x,chaletY(za)+6.1,za-1.5],[x,chaletY(zb)+6.1,zb+1.5],22,1,GLASS); });
  var side=[[239,0],[239,90],[118,186],[0,186],[0,0]];
  prof(g,0,side); prof(g,215,side);                                  // its side walls rise above the one-story roofs next door
  if(v%2===0){ box(g,60,40,1,20,-3.4,250,0x6b5a49); }
  [[30,252],[140,254]].forEach(function(s){ ball(g,rr(11,15),s[0],6,s[1],pick([0x24451c,0x2c5222]),1,.8,1); });
}
function chaletMiddle(g,x0){ // between a front and back chalet: a gentle gable across the middle of the building at chalet height
  var top=204, side=[[0,0],[0,186],[ZC,top],[2*ZC,186],[2*ZC,0]];
  beam(g,[x0+105,top+2.5,ZC],[x0+105,186.5,4],222,5,SHINGLE); beam(g,[x0+105,top+2.5,ZC],[x0+105,186.5,2*ZC-4],222,5,SHINGLE);
  prof(g,x0,side); prof(g,x0+215,side);
}
function endWall(g,x0,dir){ // the gable end of the building (the low, wide gable in the Street View from 39 Winding Path)
  prof(g,x0+5,[[2*ZC-239,0],[239,0],[239,90],[ZC,RIDGE],[2*ZC-239,90]]);
  // the storage bump-out on the end with its own gable, white door and a black stovepipe beside it
  var bx=dir<0?x0-40:x0+5, cx=bx+20;
  [[150,1],[2*ZC-150,-1]].forEach(function(q){ var zc=q[0];
    box(g,40,80,60,bx,0,zc-30,SIDING); box(g,1,74,32,dir<0?bx-.5:bx+40,0,zc-16,0xf4f4f0);
    beam(g,[cx,99,zc],[cx,79,zc+34],46,3,SHINGLE); beam(g,[cx,99,zc],[cx,79,zc-34],46,3,SHINGLE);
    cyl(g,4,160,dir<0?bx+6:bx+34,0,zc+q[1]*38,0x1e1e1e,4,10); cyl(g,6,5,dir<0?bx+6:bx+34,160,zc+q[1]*38,0x1e1e1e,6,10); }); }
function pad(g,rx,rz,x,z,y,c){ var m=new T.Mesh(new T.CircleGeometry(1,40),M(c)); m.rotation.x=-Math.PI/2; m.scale.set(rx,rz,1); m.position.set(x,y,z); m.receiveShadow=true; g.add(m); return m; }
/* Outside trees are drawn in the app from real scanned trees (Model/real), so here they're only recorded; set
   DRAW_TREES=true to get the old geometric trees back in the model. */
var TREES=[], DRAW_TREES=false;
function tree(g,x,z,h,kind){ if(!DRAW_TREES){ TREES.push([+x.toFixed(1),+z.toFixed(1),+h.toFixed(0),kind==='pine'?0:1]); return; } var t=-3.5;
  if(kind==='pine'){ cyl(g,2.4,h*.25,x,t,z,0x3b2a1c,1.6,7); for(var k=0;k<3;k++){ cyl(g,h*(.24-k*.06),h*.36,x,t+h*(.18+k*.22),z,pick([0x0f2a12,0x143316,0x0c2410]),0,9); } return; }
  seg(g,[x,t,z],[x+rr(-6,6),t+h*.55,z+rr(-6,6)],h*.035,0x4a3726);
  var c=kind==='fall'?pick([0x7a3a12,0x8f5a14,0x6b4a1a,0x5c2a10]):pick([0x24451c,0x2c5222,0x1f3d18]);
  var c2=kind==='fall'?pick([0x7a3a12,0x8f5a14,0x6b4a1a,0x5c2a10]):pick([0x24451c,0x2c5222,0x1f3d18]);
  for(var b=0;b<6;b++){ var a=rr(0,6.28), r=h*rr(0,.18); ball(g,h*rr(.14,.21),x+Math.cos(a)*r,t+h*rr(.55,.9),z+Math.sin(a)*r,b%3?c:c2,1,rr(.7,.9),1); } }
var ROW0=-7, ROW1=7;   // 15 units per row: 15 x 220 in ≈ 275 ft, the building's length on the satellite
function siteBuild(g){ // both rows, the chalets, building ends, walks and lamp posts
  for(var k=ROW0;k<=ROW1;k++){
    var ch=CHALET_BAYS.indexOf(k)>=0, mir=Math.abs(k)%2===1;
    if(k!==0){ var a=new T.Group(); a.position.x=k*220; g.add(a); if(ch){ chaletShell(a,k+20); } else { unitShell(a,k+20,mir); } }
    var b=new T.Group(); b.position.set(k*220+210,0,2*ZC); b.rotation.y=Math.PI; g.add(b);
    if(ch){ chaletShell(b,k+31); chaletMiddle(g,k*220); } else { unitShell(b,k+31,!mir); }
  }
  endWall(g,ROW0*220-10,-1); endWall(g,ROW1*220+210,1);
  [[350,1],[2*ZC-350,-1]].forEach(function(q){ var zc=q[0], sd=q[1]; box(g,(ROW1-ROW0+1)*220+40,.5,40,ROW0*220-30,-3.3,zc-20,0x8c8a85);   // walk along each row
    for(var k=ROW0;k<=ROW1;k+=2){ var lx=k*220+105; cyl(g,1.6,118,lx,-3.4,zc+sd*34,0x15161a,0,8); box(g,9,13,9,lx-4.5,114,zc+sd*34-4.5,0xf0ecd8); box(g,12,2,12,lx-6,127,zc+sd*34-6,0x15161a); } }); }
/* Surroundings traced from the satellite view (Dec 2026 screenshot, 100 ft = 175 px). Frame: front of Apt 3 faces south, +z south, +x east.
   S(px,py) turns a pixel on that screenshot into model inches; the building there spans px 310-790, py 1085-1225, centred on the ridge at z = ZC. */
function S(px,py){ return [105+(px-550)*6.86, ZC+(py-1155)*6.86]; }   // true scale both ways (the building really is ~80 ft deep)
function flat(g,pts,w,c,y){ for(var i=1;i<pts.length;i++){ var a=S(pts[i-1][0],pts[i-1][1]), b=S(pts[i][0],pts[i][1]); beam(g,[a[0],y,a[1]],[b[0],y,b[1]],w,.4,c); var r=w/2; pad(g,r,r,b[0],b[1],y+.21,c); } }
function oval(g,px,py,rx,rz,rot,c,y){ var s=S(px,py); var m=pad(g,rx*6.86,rz*6.86,s[0],s[1],y,c); m.rotation.z=(rot||0)*Math.PI/180; return m; }
function siteEnv(g){
  seed=77;
  var ASPH=0x2b2c2f, LAWN=0x4c7526, FAIR=0x4f8a2c, GREEN=0x3f9a30, SAND=0xe3d6b6;
  pad(g,11000,11000,105,0,-3.7,0x3d3a22);                                     // woods floor (leaf litter)
  oval(g,580,760,300,400,0,LAWN,-3.6); oval(g,560,1160,300,95,0,LAWN,-3.59);  // lawns around the building
  oval(g,70,380,240,760,6,FAIR,-3.58);  // fairway along the west and north-west
  oval(g,450,800,85,22,-38,0xb59a74,-3.5);                                     // long bunker north-west of the building
  oval(g,230,1980,420,170,-28,FAIR,-3.57); oval(g,520,1680,230,190,0,0x46852b,-3.56);   // fairway + apron south
  oval(g,600,1575,85,80,0,GREEN,-3.5); oval(g,440,1700,125,100,10,GREEN,-3.5);  // the green (two lobes)
  oval(g,505,1560,40,19,-30,SAND,-3.45); oval(g,582,1688,46,25,-12,SAND,-3.45);  // two sand traps
  var pin=S(445,1705); cyl(g,.4,60,pin[0],-3.4,pin[1],0xf4f4f2,.4,6); box(g,.3,10,9,pin[0]+.2,46,pin[1],0xd9342b);
  flat(g,[[0,1990],[160,1860],[300,1810],[450,1795],[560,1800],[610,1850],[590,1930],[520,1990],[420,2040],[250,2110]],70,0x9a968c,-3.4);   // cart path
  flat(g,[[835,-300],[845,0],[862,300],[878,700],[884,1000],[872,1250],[860,1500],[878,1800],[900,2150],[905,2500]],210,ASPH,-3.3);  // Winding Path
  flat(g,[[740,1015],[800,1035],[878,1040]],260,ASPH,-3.31);                   // driveway from the lot to the road
  flat(g,[[330,690],[318,860],[305,1060],[300,1200],[320,1290]],190,ASPH,-3.31); // drive past the west end
  // the long lot north of the east end: an aisle with angled-in stalls on both sides and parked cars
  var a=S(680,60), b=S(730,1015), lot=new T.Group(), L=Math.hypot(b[0]-a[0],b[1]-a[1]);
  lot.position.set((a[0]+b[0])/2,0,(a[1]+b[1])/2); lot.rotation.y=Math.atan2(b[0]-a[0],b[1]-a[1]); g.add(lot);
  box(lot,780,.6,L,-390,-3.62,-L/2,0x1c1d20);
  for(var s=-L/2+60;s<L/2-120;s+=110){ [-1,1].forEach(function(sd){
      box(lot,230,.4,3,sd>0?160:-390,-2.9,s,0xe9e9e6);
      if(rnd()<.62){ var cx=sd*275, cz=s+55, col=pick([0x1b1d22,0x1b1d22,0x7a7d82,0xd9d9d6,0x3a4a66,0x6b1d1d,0xc9c6bd,0x232b38]);
        soft0(lot,172,24,72,cx,-3,cz,M(col),6); soft0(lot,92,18,64,cx-sd*8,19,cz,MP(0x1b2129,80),5); } }); }
  for(var s2=-L/2+300;s2<L/2;s2+=900){ cyl(lot,1.6,150,0,-3.4,s2,0x15161a,0,8); box(lot,10,10,10,-5,148,s2-5,0xf0ecd8); }   // lot lights down the middle island
  // the other building, set at an angle to the north-west
  var c1=S(300,690), c2=S(590,330), nb=new T.Group(), NL=Math.hypot(c2[0]-c1[0],c2[1]-c1[1]);
  nb.position.set((c1[0]+c2[0])/2,0,(c1[1]+c2[1])/2); nb.rotation.y=Math.atan2(-(c2[1]-c1[1]),c2[0]-c1[0]); g.add(nb);
  box(nb,NL,90,600,-NL/2,0,-300,SIDING);
  beam(nb,[0,152,0],[0,84,320],NL+20,5,SHINGLE); beam(nb,[0,152,0],[0,84,-320],NL+20,5,SHINGLE);
  for(var u=-NL/2+60;u<NL/2-120;u+=220){ [-1,1].forEach(function(sd){ var fz=sd>0?300.5:-301.5;
      box(nb,32,80,1,u+120,0,fz,0xf4f4f0); box(nb,48,44,1,u+20,34,fz,GLASS); if(rnd()<.5){ box(nb,24,15,14,u+32,30,sd>0?300:-314,0xe6e6e2); } }); }
  // woods: everywhere that isn't lawn, golf, pavement or building
  function open(px,py){
    function inE(cx,cy,rx,ry){ return Math.pow((px-cx)/rx,2)+Math.pow((py-cy)/ry,2)<1; }
    if(px>280&&px<830&&py>1040&&py<1270) return true;                  // building + its walks
    if(inE(580,760,300,400)||inE(70,380,240,760)||inE(520,1680,250,210)||inE(230,1980,430,180)) return true;
    if(px>600&&px<810&&py>0&&py<1060) return true;                     // lot
    if(Math.abs(px-875)<45) return true;                               // road
    if(px>230&&px<640&&py>280&&py<740&&Math.abs((px-445)*0.78+(py-510)*0.62)<60) return true;   // other building
    if(Math.abs(px-312)<30&&py>650&&py<1300) return true;
    return false; }
  var i=0;
  for(var gx=-120;gx<=1250;gx+=50){ for(var gy=-500;gy<=2650;gy+=50){
      var px=gx+rr(-22,22), py=gy+rr(-22,22); if(open(px,py)) continue;
      var far=Math.hypot(px-550,py-1155); if(far>1000&&rnd()<.5) continue;
      var s=S(px,py); i++; tree(g,s[0],s[1],rr(300,520),i%4===0?'pine':(i%4===1?'green':'fall')); } }
  // the pines and oaks standing in the lawns (from the photos)
  [[270,720],[520,620],[560,730],[600,900],[330,980],[700,860],[470,1020],[640,1030],[380,1050],[800,700],[790,980],[250,1240],[700,1250],[480,1260]].forEach(function(q,j){
    var s=S(q[0],q[1]); tree(g,s[0],s[1],rr(380,560),j%2?'pine':'fall'); });
  return i;
}
var boxFine=box; box=box0;   /* the neighbourhood stays plain boxes: an eased edge can't be seen from that far */
var siteB=new T.Group(); scene.add(siteB); siteBuild(siteB); bake(siteB);
var siteE=new T.Group(); scene.add(siteE); siteEnv(siteE); bake(siteE);
box=boxFine;
/* --- material + texture tables --- */
var MATS=[], mkey={}, TEX=[], timg=new Map();
function texId(t){ if(!t||!t.image){ return -1; } var img=t.image; if(timg.has(img)){ return timg.get(img); } var id=TEX.length; TEX.push(img.toDataURL('image/png')); timg.set(img,id); return id; }
/* surface classes the app turns into real materials */
var WOODS={0x8a623b:1,0xa8743a:1,0x6b4a2e:1,0x3a2f25:1,0xd9c9a8:1,0x4a3320:1,0x3a2d22:1,0xb9773f:1,0x8f5a2a:1,0xcf9550:1,0xbb7f3c:1};
var SOFT_UNITS={p_sofa:1,c_sofa3:1,c_love:1,c_arm:1,c_lsec:1,c_recliner:1,c_ottoman:1,c_beanbag:1};
/* texture repeats per inch: the real size of each scanned material's tile (see tools/make_real_textures.py) */
var GEN={fabric:1/10.6,wood:1/72,leather:1/11.8,siding:1/32,shingle:1/315,grass:1/79,asphalt:1/118,concrete:1/79,leaf:1/40,bark:1/24,paint:1/79};
/* surfaces that came with a drawn picture but get a scanned material laid out in real inches instead */
var WORLD={carpet:1/23.6};
/* outside and wall surfaces by colour (see tools/make_site_textures.py for the textures each class gets) */
var SURF={0xa3a986:'siding',0x2a2b2e:'shingle',0x4c7526:'grass',0x4f8a2c:'grass',0x3f9a30:'grass',0x46852b:'grass',0x3d3a22:'grass',
  0x2b2c2f:'asphalt',0x1c1d20:'asphalt',0x8c8a85:'concrete',0x9a968c:'concrete',
  0x0f2a12:'leaf',0x143316:'leaf',0x0c2410:'leaf',0x7a3a12:'leaf',0x8f5a14:'leaf',0x6b4a1a:'leaf',0x5c2a10:'leaf',0x24451c:'leaf',0x2c5222:'leaf',0x1f3d18:'leaf',0x355e26:'leaf',
  0x3b2a1c:'bark',0x4a3726:'bark',0xa9adb2:'paint',0xf7f7f5:'paint'};   /* texture repeats per inch for surfaces that had no UVs */
function clsOf(m,unitName){
  if(m.userData&&m.userData.cls){ return m.userData.cls; }
  if(m.map){ return m.map.cls||null; }
  if(m.isMeshBasicMaterial||(m.transparent&&m.opacity<1)||!m.color){ return null; }
  var hx=m.color.getHex();
  if(WOODS[hx]){ return 'wood'; }
  if(SURF[hx]){ return SURF[hx]; }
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
  root.traverse(function(o){ if(!o.isMesh||o.isSprite||o.userData.ghost){ return; } if(filter&&!filter(o)){ return; }
    var mx=new T.Matrix4().multiplyMatrices(inv,o.matrixWorld), nm=new T.Matrix3().getNormalMatrix(mx), flip=mx.determinant()<0;
    var g=o.geometry, P=g.attributes.position, N=g.attributes.normal, U=g.attributes.uv, I=g.index, mat=Array.isArray(o.material)?o.material[0]:o.material;
    var cls=clsOf(mat,unitName), id=matId(mat,cls), cast=o.castShadow&&!(mat.transparent&&mat.opacity<1), key=id+(cast?'s':'n'), S=by[key]||(by[key]={m:id,s:cast,tex:mat.map||null,gen:((!mat.map||WORLD[cls])&&cls&&(WORLD[cls]||GEN[cls]))||0,world:!!WORLD[cls],p:[],n:[],u:[],i:[],map:new Map()});
    var v=new T.Vector3(), nn=new T.Vector3(), rep=mat.map?mat.map.repeat:null, ofs=mat.map?mat.map.offset:null;
    function vert(k){ v.fromBufferAttribute(P,k).applyMatrix4(mx); bb.expandByPoint(v); if(N){ nn.fromBufferAttribute(N,k).applyMatrix3(nm).normalize(); } else { nn.set(0,1,0); }
      var uu=0,vv=0; if(U&&S.tex&&!S.world){ uu=U.getX(k)*rep.x+ofs.x; vv=U.getY(k)*rep.y+ofs.y; }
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
  /* markers for real potted plants: [x, y, z, size, kind (0 fern, 1 herb)] in the unit's own frame */
  var pl=[]; root.traverse(function(o){ var d=o.userData&&o.userData.plant; if(d&&(!filter||filter(o))){ var q=new T.Vector3(d[2],d[3],d[4]).applyMatrix4(new T.Matrix4().multiplyMatrices(inv,o.matrixWorld)); pl.push([+q.x.toFixed(2),+q.y.toFixed(2),+q.z.toFixed(2),+d[1].toFixed(2),d[0]]); } });
  var out={subs:subs,bb:bb.isEmpty()?[0,0,0,0,0,0]:[bb.min.x,bb.min.y,bb.min.z,bb.max.x,bb.max.y,bb.max.z].map(function(x){ return +x.toFixed(2); })}; if(pl.length){ out.pl=pl; } return out; }

var OUT={units:{},pieces:[],catalog:[],mats:MATS,tex:TEX,trees:TREES};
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
Object.keys(CAT).forEach(function(k){ var c=CAT[k], inner=new T.Group(); tmp.add(inner); GHOST=c[3]!=='plant'; c[2](inner); GHOST=true; bake(inner); inner.updateMatrixWorld(true);
  var bb=new T.Box3().setFromObject(inner), ce=bb.getCenter(new T.Vector3()); inner.position.set(-ce.x,0,-ce.z); var u=unit(inner,tmp,null,'c_'+k); tmp.remove(inner);
  var kind=c[3]||'', fp=kind==='plant'?[-7,-7,7,7]:r2([bb.min.x-ce.x,bb.min.z-ce.z,bb.max.x-ce.x,bb.max.z-ce.z]);
  OUT.units['c_'+k]=u; OUT.catalog.push({key:k,name:c[0],watts:c[1],kind:kind,fp:[fp],bb:u.bb}); });
var total=chunks.reduce(function(a,b){ return a+b.byteLength; },0), all=new Uint8Array(total), o=0; chunks.forEach(function(b){ all.set(b,o); o+=b.byteLength; });
var bin='', CH=0x8000; for(var i=0;i<all.length;i+=CH){ bin+=String.fromCharCode.apply(null,all.subarray(i,i+CH)); }
OUT.bin=btoa(bin); OUT.binBytes=total;
var pre=document.createElement('pre'); pre.id='exp'; pre.textContent=JSON.stringify(OUT); document.body.appendChild(pre);
})();
</script>
