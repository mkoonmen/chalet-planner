#!/usr/bin/env python3
"""Downloads the chosen Poly Haven models (glTF, 1k textures) into work/<id>/. CC0, Powered by Poly Haven."""
import json, os, urllib.request
UA = {'User-Agent': 'ChaletPlanner/1.0 (personal floor planner; github.com/mkoonmen/chalet-planner)'}
MODELS = ['potted_plant_01', 'potted_plant_02', 'potted_plant_04', 'pachira_aquatica_01']   # indoor plants (real 3D)
IMPOSTORS = ['island_tree_02', 'tree_small_02', 'pine_sapling_small', 'fir_sapling', 'shrub_02', 'shrub_04']   # rendered to cut-outs
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300)
def fetch(aid):
    f = json.load(get(f'https://api.polyhaven.com/files/{aid}'))
    g = f['gltf']['1k']['gltf']
    d = f'work/{aid}'
    os.makedirs(d, exist_ok=True)
    open(f'{d}/{aid}.gltf', 'wb').write(get(g['url']).read())
    for rel, inc in g.get('include', {}).items():
        os.makedirs(os.path.dirname(f'{d}/{rel}') or d, exist_ok=True)
        open(f'{d}/{rel}', 'wb').write(get(inc['url']).read())
    print('fetched', aid)
for a in MODELS + IMPOSTORS:
    try:
        fetch(a)
    except Exception as e:
        print('FAILED', a, e)
json.dump({'models': MODELS, 'impostors': IMPOSTORS}, open('work/list.json', 'w'))
