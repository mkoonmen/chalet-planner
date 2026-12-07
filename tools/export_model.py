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
manifest = {'units': e['units'], 'pieces': e['pieces'], 'catalog': e['catalog'], 'mats': e['mats'],
            'texCount': len(e['tex']), 'binBytes': e['binBytes'], 'trees': e.get('trees', [])}
json.dump(manifest, open(os.path.join(a.out, 'manifest.json'), 'w'), separators=(',', ':'))
print('wrote', a.out, '-', e['binBytes'], 'bytes of geometry,', len(e['mats']), 'materials,', len(e['tex']), 'textures,',
      len(e['units']), 'units,', len(e['catalog']), 'catalog pieces')
