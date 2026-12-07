#!/usr/bin/env python3
"""Lists Poly Haven's CC0 models (furniture, plants, trees, decor) with their size and the file formats offered,
so real scanned models can be chosen for the planner. Writes results/assets.txt. Powered by Poly Haven."""
import json, urllib.request, os
UA = {'User-Agent': 'ChaletPlanner/1.0 (personal floor planner; github.com/mkoonmen/chalet-planner)'}
def get(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60))
os.makedirs('results', exist_ok=True)
assets = get('https://api.polyhaven.com/assets?t=models')
lines = []
for aid, a in sorted(assets.items()):
    cats = ','.join(a.get('categories', []))
    tags = ','.join(a.get('tags', [])[:8])
    dims = a.get('dimensions')
    lines.append(f"{aid}\t{a.get('name')}\t{cats}\t{tags}\tpoly={a.get('polycount')}\tdims={dims}")
open('results/assets.txt', 'w').write('\n'.join(lines) + '\n')
# file formats for one example, to see the shape of the files endpoint
ex = next(iter(assets))
f = get(f'https://api.polyhaven.com/files/{ex}')
open('results/files-example.json', 'w').write(json.dumps({k: (list(v.keys()) if isinstance(v, dict) else v) for k, v in f.items()}, indent=1))
open('results/files-example-full.json', 'w').write(json.dumps(f, indent=1)[:20000])
print(len(lines), 'models')
