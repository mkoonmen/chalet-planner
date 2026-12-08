#!/usr/bin/env python3
"""Lists Poly Haven's CC0 assets (models, surface textures, sky/room HDRIs) with their size, tags and popularity, so real
scanned ones can be chosen for the planner. Writes results/models.txt, textures.txt, hdris.txt. Powered by Poly Haven."""
import json, urllib.request, os
UA = {'User-Agent': 'ChaletPlanner/1.0 (personal floor planner; github.com/mkoonmen/chalet-planner)'}
def get(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60))
os.makedirs('results', exist_ok=True)
for kind in ['models', 'textures', 'hdris']:
    try:
        assets = get(f'https://api.polyhaven.com/assets?t={kind}')
    except Exception as e:
        open(f'results/{kind}.txt', 'w').write(f'FAILED {e}\n'); continue
    lines = []
    for aid, a in sorted(assets.items(), key=lambda kv: -int(kv[1].get('download_count') or 0)):
        cats = ','.join(a.get('categories', []))
        tags = ','.join(a.get('tags', [])[:10])
        lines.append(f"{aid}\t{a.get('name')}\t{cats}\t{tags}\tdl={a.get('download_count')}\tdims={a.get('dimensions')}\tpoly={a.get('polycount')}\tevs={a.get('evs_cap')}")
    open(f'results/{kind}.txt', 'w').write('\n'.join(lines) + '\n')
    print(len(lines), kind)
    # the shape of the files endpoint for the most popular one of each kind
    if assets:
        ex = max(assets, key=lambda k: int(assets[k].get('download_count') or 0))
        try:
            f = get(f'https://api.polyhaven.com/files/{ex}')
            def shape(v, depth=0):
                if isinstance(v, dict) and depth < 4: return {k: shape(x, depth + 1) for k, x in list(v.items())[:12]}
                return v if not isinstance(v, (dict, list)) else '...'
            open(f'results/files-{kind}.json', 'w').write(json.dumps({ex: shape(f)}, indent=1)[:30000])
        except Exception as e:
            open(f'results/files-{kind}.json', 'w').write(f'FAILED {e}')
