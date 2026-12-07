"""Run inside Blender: blender -b --python ci/blender_assets.py -- <mode> <gltf> <out>
mode 'model': trims the polygon count and writes a .usdz standing on its base, Y up, metres.
mode 'impostor': renders the model from the side on a transparent background (a photo-real cut-out for trees)."""
import bpy, sys, json, math
from mathutils import Vector
mode, src, out = sys.argv[sys.argv.index('--') + 1:][:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
def bounds():
    lo = Vector((1e9, 1e9, 1e9)); hi = Vector((-1e9, -1e9, -1e9))
    for o in meshes:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    return lo, hi
def box(o):
    ws = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return (min(w.x for w in ws), min(w.y for w in ws), min(w.z for w in ws), max(w.x for w in ws), max(w.y for w in ws), max(w.z for w in ws))
# Poly Haven files often hold several variants side by side: group meshes whose footprints overlap into one plant/tree each
boxes = {o.name: box(o) for o in meshes}
parent = {o.name: o.name for o in meshes}
def find(a):
    while parent[a] != a:
        parent[a] = parent[parent[a]]; a = parent[a]
    return a
names = list(boxes)
for i, a in enumerate(names):
    for b in names[i + 1:]:
        A, B = boxes[a], boxes[b]
        if A[0] <= B[3] and B[0] <= A[3] and A[1] <= B[4] and B[1] <= A[4]:
            parent[find(a)] = find(b)
clusters = {}
for n in names: clusters.setdefault(find(n), []).append(n)
clusters = sorted(clusters.values(), key=lambda c: -max(boxes[n][5] - boxes[n][2] for n in c))
def cbounds(c):
    return (Vector((min(boxes[n][0] for n in c), min(boxes[n][1] for n in c), min(boxes[n][2] for n in c))),
            Vector((max(boxes[n][3] for n in c), max(boxes[n][4] for n in c), max(boxes[n][5] for n in c))))
if mode == 'model':
    # keep one variant (the tallest)
    keep = set(clusters[0])
    for o in list(meshes):
        if o.name not in keep: bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
lo, hi = bounds()
info = {'size_m': [hi.x - lo.x, hi.y - lo.y, hi.z - lo.z], 'variants': len(clusters)}
if mode == 'model':
    faces = sum(len(o.data.polygons) for o in meshes)
    target = 45000
    if faces > target:
        for o in meshes:
            m = o.modifiers.new('dec', 'DECIMATE'); m.ratio = target / faces
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='dec')
    # stand it on its base, centred
    for o in meshes:
        o.location -= Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    kw = dict(filepath=out, export_textures=True, export_materials=True, generate_preview_surface=True, selected_objects_only=False)
    try:
        bpy.ops.wm.usd_export(convert_orientation=True, export_global_forward_selection='NEGATIVE_Z', export_global_up_selection='Y', **kw)
        info['up'] = 'Y'
    except TypeError:
        bpy.ops.wm.usd_export(**kw)
        info['up'] = 'Z'
    info['faces'] = sum(len(o.data.polygons) for o in meshes)
else:
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 32; sc.cycles.device = 'CPU'
    sc.render.film_transparent = True
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = 'ORTHO'
    world = bpy.data.worlds.new('w'); sc.world = world; world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (0.75, 0.82, 0.9, 1)
    world.node_tree.nodes['Background'].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30)); sc.collection.objects.link(sun)
    sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
    info['variants'] = []
    base = out[:-4]
    for k, c in enumerate(clusters[:4]):
        for o in meshes: o.hide_render = o.name not in c
        clo, chi = cbounds(c)
        w, h = chi.x - clo.x, chi.z - clo.z
        if h < 0.05: continue
        res = 768
        sc.render.resolution_x = max(8, int(res * w / h)) if h >= w else res
        sc.render.resolution_y = res if h >= w else max(8, int(res * h / w))
        cam.data.ortho_scale = max(w, h) * 1.02
        cam.location = ((clo.x + chi.x) / 2, clo.y - 50, (clo.z + chi.z) / 2)
        cam.rotation_euler = (math.radians(90), 0, 0)
        sc.render.filepath = f'{base}_{k}.png'
        bpy.ops.render.render(write_still=True)
        info['variants'].append({'file': f'{base.split("/")[-1]}_{k}.png', 'aspect': w / h, 'height_m': h})
json.dump(info, open(out + '.json', 'w'))
print('done', out, info)
