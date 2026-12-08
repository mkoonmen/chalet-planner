import os,re
pieces=open('pieces.js').read(); ui=open('planner_ui.js').read()
CSS='''
.hud .col{display:flex;flex-direction:column;gap:6px;align-items:flex-end}
#sheet{position:absolute;left:8px;right:8px;bottom:8px;max-height:47vh;overflow:auto;-webkit-overflow-scrolling:touch;background:#fff;border:1px solid var(--rule);border-radius:14px;box-shadow:0 8px 28px rgba(0,0,0,.18);padding:10px 12px 12px;z-index:5;max-width:560px;margin:0 auto}
#sheet[hidden]{display:none} body.sheet .bar{display:none}
.sh-h{display:flex;justify-content:space-between;align-items:center;gap:8px;position:sticky;top:-10px;background:#fff;padding:4px 0 6px;z-index:1}
.sh-h b{font-size:16px}
#sheet p{font-size:13px;color:var(--muted);margin:4px 0 8px;line-height:1.35}
#sheet button{font:inherit;font-size:14px;padding:9px 11px;border-radius:9px;border:1px solid var(--rule);background:#fff;color:var(--ink);cursor:pointer}
#sheet button.pri{background:var(--ink);color:#fff;border-color:var(--ink)} #sheet button.warn{color:#b3261e;border-color:#e0a8a3}
#sheet button:focus-visible,#sheet input:focus-visible,#sheet select:focus-visible{outline:2px solid var(--ink);outline-offset:2px}
.btns{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0}
.note{font-size:13px;padding:8px 10px;border-radius:9px;border:1px solid var(--rule);margin:6px 0;line-height:1.35}
.note.bad{border-color:#e0a8a3;color:#8f1f19;background:#fff5f3} .note.ok{border-color:#a9d3b9;background:#f3faf5}
.row{display:flex;align-items:center;gap:8px;margin:6px 0} .row label{flex:1;font-size:13px;color:var(--muted)}
#sheet input,#sheet select,#sheet textarea{font:inherit;font-size:16px;border:1px solid var(--rule);border-radius:8px;padding:7px 8px;background:#f6f4ef;color:var(--ink);min-width:0}
#sheet input[type=text]{flex:1 1 55%} #sheet input[type=number]{width:84px;text-align:right}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:6px}
.grid button{text-align:left;white-space:normal;line-height:1.2}
.grid small,.mini{display:block;color:var(--muted);font-size:12px;font-weight:400}
#sheet table{width:100%;border-collapse:collapse;font-size:13px} #sheet td,#sheet th{padding:6px 4px;border-top:1px solid var(--rule);text-align:left;vertical-align:top} #sheet th{color:var(--muted);font-weight:600} #sheet td.n{text-align:right;white-space:nowrap}
.clr{display:grid;grid-template-columns:1fr auto;gap:3px 12px;font-size:13px;margin:8px 0} .clr b{font-variant-numeric:tabular-nums;text-align:right}
#sheet textarea{width:100%;height:84px;font-size:12px;font-family:ui-monospace,Menlo,monospace}
'''
HEAD='<meta name="apple-mobile-web-app-capable" content="yes">\n<meta name="mobile-web-app-capable" content="yes">\n<meta name="apple-mobile-web-app-title" content="Chalet">\n<title>Chalet Planner</title>'
os.makedirs('planner_pub',exist_ok=True)
for src,dst in [('empty_approved_local.html','planner_local.html'),('empty_approved_pub.html','planner_pub/index.html')]:
    if not os.path.exists(src): continue   # the _pub page (three.js from a CDN) is only needed for the web version
    t=open(src).read()
    def rep(a,b):
        global t
        assert a in t, a[:60]; t=t.replace(a,b,1)
    rep("/* ---------- merge for speed",pieces+"/* ---------- merge for speed")
    for fn,args,cls in (("speckT","rx,ry,base","carpet"),("tileT","rx,ry,base","tile"),("rugT","a,b,d","rug"),("marbleT","","marble"),("tvT","","screen")):
        rep("function %s(%s){ return tex("%(fn,args),"function %s(%s){ var t=%s0(%s); t.cls='%s'; return t; }\nfunction %s0(%s){ return tex("%(fn,args,fn,args,cls,fn,args))
    rep("bake(G); bake(GL);","bake(G); bake(GL); bake(D0); bake(D1);")
    rep("<title>The Chalet Empty</title>",HEAD)
    rep("<h1>The Chalet, empty</h1>","<h1>Chalet Planner</h1>")
    rep('<button id="loftBtn" type="button">Hide loft</button>','<div class="col"><button id="addBtn" type="button">+ Add</button><button id="powBtn" type="button">Outlets</button><button id="saveBtn" type="button">Save</button><button id="loftBtn" type="button">Hide loft</button></div>')
    rep("function toggleLoft(){ loftOn=!loftOn; GL.visible=loftOn;","function toggleLoft(){ loftOn=!loftOn; GL.visible=loftOn; F1.visible=loftOn;")
    rep("q.position.set(44,0,285); q.rotation.y=1.0; G.add(q);","q.position.set(44,0,285); q.rotation.y=.8; G.add(q);")
    rep('<div class="bar" role="group" aria-label="Views">','<div class="bar" role="group" aria-label="Views"><button class="vb" data-v="planMain" type="button">Plan: main</button><button class="vb" data-v="planLoft" type="button">Plan: loft</button>')
    rep('</style>',CSS+'</style>')
    i=t.rindex('</body>'); t=t[:i]+'<div id="sheet" hidden role="dialog" aria-label="Planner panel"></div>\n<script>'+ui+'</script>\n'+t[i:]
    t=t.replace('aria-label="3D model of the empty Chalet apartment"','aria-label="3D planner of the Chalet apartment"')
    open(dst,'w').write(t)
print('ok')
