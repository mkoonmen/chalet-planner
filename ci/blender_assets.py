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
lo, hi = bounds()
info = {'size_m': [hi.x - lo.x, hi.y - lo.y, hi.z - lo.z]}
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
    w, h = hi.x - lo.x, hi.z - lo.z
    res = 768
    sc.render.resolution_x = int(res * min(1, w / h)) if h > w else res
    sc.render.resolution_y = res if h > w else int(res * h / w)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = max(w, h) * 1.02
    cam.location = ((lo.x + hi.x) / 2, lo.y - 50, (lo.z + hi.z) / 2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    world = bpy.data.worlds.new('w'); sc.world = world; world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (0.75, 0.82, 0.9, 1)
    world.node_tree.nodes['Background'].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30)); sc.collection.objects.link(sun)
    sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    info['aspect'] = w / h
json.dump(info, open(out + '.json', 'w'))
print('done', out, info)
