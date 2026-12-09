#!/usr/bin/env python3
"""A quick look at the three.js model from any spot, without a Mac: for checking shapes and placement while editing
tools/pieces.js. (How it looks in the app is a different question: materials and light there come from RealityKit;
see the "Shading check (Mac)" workflow for that.)

  python3 tools/preview.py --work /path/to/work --eye 105,60,120 --look 70,60,0 --out /tmp/bar.png [--fov 50] [--loft]

--work is the folder export_model.py uses (planner_local.html + node_modules/three). Coordinates are apartment inches
(x across, y up, z from the back wall toward the front); with --loft, y is measured from the loft floor.
"""
import argparse, os, subprocess
ap = argparse.ArgumentParser()
ap.add_argument('--work', default='.'); ap.add_argument('--eye', required=True); ap.add_argument('--look', required=True)
ap.add_argument('--fov', type=float, default=50); ap.add_argument('--out', required=True); ap.add_argument('--loft', action='store_true')
ap.add_argument('--size', default='900,900'); ap.add_argument('--chrome', default='google-chrome')
a = ap.parse_args()
page = open(os.path.join(a.work, 'planner_local.html')).read()
e = [float(v) for v in a.eye.split(',')]; l = [float(v) for v in a.look.split(',')]
dy = 96 if a.loft else 0
js = """<style>body>*:not(canvas){display:none!important} canvas{position:fixed!important;left:0;top:0;width:100vw!important;height:100vh!important}</style>
<script>
setTimeout(function(){ try{ if(typeof roofs!=='undefined'){ roofs.forEach(function(r){ r.visible=true; }); } }catch(e){}
  renderer.setSize(innerWidth,innerHeight); cam.aspect=innerWidth/innerHeight; cam.fov=%f; cam.near=1; cam.updateProjectionMatrix();
  controls.enabled=false; controls.update=function(){};
  cam.position.set(%f,%f,%f); cam.lookAt(%f,%f,%f); cam.updateMatrixWorld(true); renderer.render(scene,cam); },300);
</script>""" % (a.fov, e[0], e[1] + dy, e[2], l[0], l[1] + dy, l[2])
i = page.rindex('</body>')
tmp = os.path.join(a.work, 'preview_tmp.html')
open(tmp, 'w').write(page[:i] + js + page[i:])
subprocess.run([a.chrome, '--headless=new', '--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
                '--window-size=' + a.size, '--virtual-time-budget=8000', '--screenshot=' + os.path.abspath(a.out), 'file://' + os.path.abspath(tmp)],
               capture_output=True, text=True, timeout=300)
os.remove(tmp)
print('wrote', a.out)
