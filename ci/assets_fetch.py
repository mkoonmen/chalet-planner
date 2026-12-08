#!/usr/bin/env python3
"""Downloads the Poly Haven assets named in ci/assets.json. CC0, Powered by Poly Haven.
  models / impostors: glTF with 1k textures into work/<id>/ (Blender turns them into .usdz / cut-out pictures)
  textures: 1k colour, normal (OpenGL), roughness and AO maps as JPG into results/tex/<id>_<map>.jpg
  hdris: the 2k .hdr and the tone-mapped JPG into results/hdri/"""
import json, os, urllib.request
UA = {'User-Agent': 'ChaletPlanner/1.0 (personal floor planner; github.com/mkoonmen/chalet-planner)'}
want = json.load(open('ci/assets.json'))
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300)
def files(aid):
    return json.load(get(f'https://api.polyhaven.com/files/{aid}'))
def model(aid):
    g = files(aid)['gltf']['1k']['gltf']
    d = f'work/{aid}'
    os.makedirs(d, exist_ok=True)
    open(f'{d}/{aid}.gltf', 'wb').write(get(g['url']).read())
    for rel, inc in g.get('include', {}).items():
        os.makedirs(os.path.dirname(f'{d}/{rel}') or d, exist_ok=True)
        open(f'{d}/{rel}', 'wb').write(get(inc['url']).read())
def texture(aid):
    f = files(aid)
    os.makedirs('results/tex', exist_ok=True)
    got = []
    for key, short in [('Diffuse', 'diff'), ('nor_gl', 'nor'), ('Rough', 'rough'), ('AO', 'ao'), ('Displacement', 'disp')]:
        m = f.get(key) or f.get(key.lower())
        if not m: continue
        res = m.get('1k') or m.get('2k')
        if not res: continue
        fmt = res.get('jpg') or res.get('png')
        if not fmt: continue
        ext = fmt['url'].rsplit('.', 1)[-1]
        open(f'results/tex/{aid}_{short}.{ext}', 'wb').write(get(fmt['url']).read())
        got.append(short)
    open(f'results/tex/{aid}.json', 'w').write(json.dumps({'maps': got, 'keys': list(f.keys())}))
def hdri(aid):
    f = files(aid)
    os.makedirs('results/hdri', exist_ok=True)
    h = f.get('hdri', {})
    for res in ['2k', '1k']:
        if res in h and 'hdr' in h[res]:
            open(f'results/hdri/{aid}_{res}.hdr', 'wb').write(get(h[res]['hdr']['url']).read()); break
    t = f.get('tonemapped')
    if isinstance(t, dict) and 'url' in t:
        open(f'results/hdri/{aid}_tonemapped.jpg', 'wb').write(get(t['url']).read())
    open(f'results/hdri/{aid}.json', 'w').write(json.dumps({'keys': list(f.keys()), 'hdri': {k: list(v.keys()) for k, v in h.items()}}))
os.makedirs('work', exist_ok=True); os.makedirs('results', exist_ok=True)
log = []
for kind, fn in [('models', model), ('impostors', model), ('textures', texture), ('hdris', hdri)]:
    for a in want.get(kind, []):
        try:
            fn(a); log.append(f'fetched {kind} {a}')
        except Exception as e:
            log.append(f'FAILED {kind} {a}: {e}')
print('\n'.join(log))
open('results/fetch.txt', 'w').write('\n'.join(log) + '\n')
json.dump({'models': want.get('models', []), 'impostors': want.get('impostors', [])}, open('work/list.json', 'w'))
