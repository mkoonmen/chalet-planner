#!/usr/bin/env python3
"""Rebuilds Model/ (manifest.json, models.bin, texN.png) from the web model.

Run from a work folder that holds:
  planner_local.html   the three.js planner page (made by build_web_model.py from the approved empty model + pieces.js)
  node_modules/three   three.js r128  (npm install three@0.128.0)
and pass the repo's export_native.js and Model/ folder:

  python3 tools/export_model.py --work /path/to/work --out Model

It adds export_native.js to the page, runs it in headless Chrome, and writes the result.
"""
import argparse, base64, json, os, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument('--work', default='.')
ap.add_argument('--out', default='Model')
ap.add_argument('--exporter', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'export_native.js'))
ap.add_argument('--chrome', default='google-chrome')
a = ap.parse_args()

page = open(os.path.join(a.work, 'planner_local.html')).read()
i = page.rindex('</body>')
js = open(a.exporter).read()
if not js.lstrip().startswith('<script'):
    js = '<script>\n' + js + '\n</script>\n'
page = page[:i] + js + page[i:]
exp = os.path.join(a.work, 'exp.html')
open(exp, 'w').write(page)

dom = subprocess.run([a.chrome, '--headless=new', '--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
                      '--ignore-gpu-blocklist', '--window-size=600,900', '--virtual-time-budget=60000', '--dump-dom',
                      'file://' + os.path.abspath(exp)], capture_output=True, text=True, timeout=600).stdout
j = dom.rfind('<pre id="exp">')
if j < 0:
    sys.exit('the export did not run (no <pre id="exp"> in the page)')
raw = dom[j + len('<pre id="exp">'):dom.index('</pre>', j)]
raw = raw.replace('&lt;', '<').replace('&gt;', '>').replace('&quot;', '"').replace('&amp;', '&')
e = json.loads(raw)

os.makedirs(a.out, exist_ok=True)
open(os.path.join(a.out, 'models.bin'), 'wb').write(base64.b64decode(e['bin']))
for n, url in enumerate(e['tex']):
    open(os.path.join(a.out, 'tex%d.png' % n), 'wb').write(base64.b64decode(url.split(',', 1)[1]))
# A finer mesh (rounder legs, eased edges) can move a piece's outline by a fraction of an inch. The layout rules and every
# saved layout are built on the outlines already shipped, so an outline or centre within half an inch of the shipped one
# keeps the shipped numbers exactly; only a real change of size goes through.
old_path = os.path.join(a.out, 'manifest.json')
if os.path.exists(old_path):
    old = json.load(open(old_path))
    def close(u, v, tol=0.5):
        return len(u) == len(v) and all(len(r) == len(s) and all(abs(x - y) <= tol for x, y in zip(r, s)) for r, s in zip(u, v))
    was = {p['id']: p for p in old.get('pieces', [])}
    for p in e['pieces']:
        q = was.get(p['id'])
        if q and close(p['fp'], q['fp']) and abs(p['x'] - q['x']) <= 0.5 and abs(p['z'] - q['z']) <= 0.5:
            if (p['fp'], p['x'], p['z']) != (q['fp'], q['x'], q['z']): print('kept the shipped outline of', p['id'])
            p['fp'], p['x'], p['z'] = q['fp'], q['x'], q['z']
        # (and the same for its overall size box, which the app sizes and resizes the piece by: a different bottle or
        # plant on it can nudge the box or pull it in, and that is not a change of size; only growing past it is)
        if q and len(p.get('bb', [])) == 6 and len(q.get('bb', [])) == 6:
            n, o = p['bb'], q['bb']
            if all(n[i] >= o[i] - 1.0 for i in range(3)) and all(n[i] <= o[i] + 1.0 for i in range(3, 6)):
                if n != o: print('kept the shipped size box of', p['id'])
                p['bb'] = o
    wasc = {c['key']: c for c in old.get('catalog', [])}
    for c in e['catalog']:
        q = wasc.get(c['key'])
        if q and close(c['fp'], q['fp']):
            if c['fp'] != q['fp']: print('kept the shipped outline of catalog', c['key'])
            c['fp'] = q['fp']

# the average colour of each drawn texture (linear), so the app can tint a scanned material to match it
from PIL import Image
import numpy as np
def avg(path):
    c = np.asarray(Image.open(path).convert('RGB'), dtype=np.float64) / 255
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return [round(float(x), 4) for x in lin.reshape(-1, 3).mean(0)]
tex_avg = [avg(os.path.join(a.out, 'tex%d.png' % n)) for n in range(len(e['tex']))]
manifest = {'units': e['units'], 'pieces': e['pieces'], 'catalog': e['catalog'], 'mats': e['mats'], 'texAvg': tex_avg,
            'texCount': len(e['tex']), 'binBytes': e['binBytes'], 'trees': e.get('trees', [])}
json.dump(manifest, open(os.path.join(a.out, 'manifest.json'), 'w'), separators=(',', ':'))
print('wrote', a.out, '-', e['binBytes'], 'bytes of geometry,', len(e['mats']), 'materials,', len(e['tex']), 'textures,',
      len(e['units']), 'units,', len(e['catalog']), 'catalog pieces')
