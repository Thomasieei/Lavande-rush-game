#!/usr/bin/env python3
"""Validate logical town plans; does not validate 3D meshes or navmeshes."""
import json, sys, pathlib
p=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'world/plans/reference_town.json')
d=json.loads(p.read_text(encoding='utf-8'))
lots,roads=d['lots'],d['roads']; bounds=d['world_bounds']; plaza=d['plaza']
errors=[]
def overlap(a,b):
    return abs(a['x']-b['x'])*2<a['w']+b['w'] and abs(a['z']-b['z'])*2<a['d']+b['d']
def in_bounds(a):
    return abs(a['x']-bounds['x'])*2+a['w']<=bounds['w'] and abs(a['z']-bounds['z'])*2+a['d']<=bounds['d']
ids=[x['id'] for x in lots+roads+[plaza]]
if len(ids)!=len(set(ids)): errors.append('Duplicate IDs')
for q in lots+roads+[plaza]:
    if min(q['w'],q['d'])<=0 or not in_bounds(q): errors.append('Invalid bounds: '+q['id'])
for i,a in enumerate(lots):
    for b in lots[i+1:]+roads+[plaza]:
        if overlap(a,b): errors.append(a['id']+' overlaps '+b['id'])
    road=next((r for r in roads if r['id']==a['frontage_road']),None)
    if road is None: errors.append('Missing frontage: '+a['id']); continue
    x,z=a['entrance']
    dx=max(0,abs(x-road['x'])-road['w']/2); dz=max(0,abs(z-road['z'])-road['d']/2)
    if (dx*dx+dz*dz)**0.5>8: errors.append('Frontage too far: '+a['id'])
    if abs(x-a['x'])>a['w']/2 or abs(z-a['z'])>a['d']/2: errors.append('Entrance outside lot: '+a['id'])
    if a['yaw'] not in (0,90,180,270): errors.append('Invalid yaw: '+a['id'])
if roads:
    seen={roads[0]['id']}
    while True:
        more={b['id'] for a in roads if a['id'] in seen for b in roads if overlap(a,b)}
        if more<=seen: break
        seen|=more
    if len(seen)!=len(roads): errors.append('Disconnected road network')
if errors:
    print('\n'.join(errors)); sys.exit(1)
print(f'PASS: {len(lots)} non-overlapping lots, {len(roads)} connected roads, frontage <= 8m; 3D validation still required')
