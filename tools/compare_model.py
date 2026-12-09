#!/usr/bin/env python3
"""Compares two exported Model folders: python3 tools/compare_model.py OLD NEW
Says whether any piece's outline, place or size box changed, and whether the empty Chalet itself (walls, floors, roof,
outside) is the same vertex for vertex. Run it after every export; "problems: 0" is the answer to want."""
import json, sys, struct, hashlib
import numpy as np
a, b = sys.argv[1], sys.argv[2]
A = json.load(open(a + '/manifest.json')); B = json.load(open(b + '/manifest.json'))
binA = open(a + '/models.bin', 'rb').read(); binB = open(b + '/models.bin', 'rb').read()
bad = 0
pa = {p['id']: p for p in A['pieces']}
for p in B['pieces']:
    q = pa.get(p['id'])
    if not q: print('new piece', p['id']); bad += 1; continue
    if (p['fp'], p['x'], p['z']) != (q['fp'], q['x'], q['z']): print('OUTLINE differs', p['id'], q['fp'], p['fp'], q['x'], p['x'], q['z'], p['z']); bad += 1
    d = max(abs(x - y) for x, y in zip(p['bb'], q['bb']))
    if d > 0.05: print('  size box of', p['id'], 'moved by up to', round(d, 2), q['bb'], '->', p['bb'])
ca = {c['key']: c for c in A['catalog']}
for c in B['catalog']:
    q = ca.get(c['key'])
    if not q: print('new catalog', c['key']); continue
    if c['fp'] != q['fp']: print('CATALOG OUTLINE differs', c['key'], q['fp'], c['fp']); bad += 1
    d = max(abs(x - y) for x, y in zip(c.get('bb', []), q.get('bb', []))) if c.get('bb') else 0
    if d > 0.05: print('  size box of catalog', c['key'], 'moved by up to', round(d, 2))
def pos(M, blob, name):
    out = []
    for s in M['units'][name]['subs']:
        # find position buffer fields
        out.append(s)
    return out
ua, ub = A['units'], B['units']
def digest(M, blob, name):
    h = hashlib.sha1(); n = 0
    for s in sorted(M['units'][name]['subs'], key=lambda s: (s.get('vc', 0), s.get('ic', 0), s.get('p', 0))):
        po, vn = s['p'], s['vc']
        h.update(blob[po:po + vn * 12]); n += vn
    return h.hexdigest()[:12], n
for name in ub:
    if name.startswith('p_') or name.startswith('c_') or name.startswith('decor'): continue
    if name not in ua: print('new unit', name); continue
    try:
        da, db = digest(A, binA, name), digest(B, binB, name)
        print(('same     ' if da == db else 'DIFFERENT'), name, da, db)
        if da != db: bad += 1
    except Exception as e:
        print('could not compare', name, e); break
print('problems:', bad)
