"""Export the story room to Godot.

blender -b --factory-startup pipeline/scene/climate_shelter_story.blend --python pipeline/godot/export_glb.py

Takes the story scene at frame 1 (shutters shut, cabinet closed, speaker on the
wall, radio broken), drops the baked animation, regroups every interactable
under a `grp_<name>` node, flattens the toon node trees into plain glTF
materials (Godot swaps in its own toon shader by material name/colour), bakes
the inverted-hull outlines into the meshes, and writes:

  assets/shelter.glb       the room
  assets/scene_meta.json   lights, camera rig, start-hidden nodes, group list,
                           crafting mat + build grid (from pipeline/scene/mat_meta.json)
"""
import bpy, json, math
from pathlib import Path
from mathutils import Vector

GODOT = Path(__file__).resolve().parents[2]   # repo root = the Godot project
PIPE_SCENE = GODOT / 'pipeline' / 'scene'
OUT = GODOT / 'assets'
scene = bpy.context.scene
scene.frame_set(1)
objs = bpy.data.objects
WALL_Y, WIN_X, HALF_W = 2.0, -1.5, 5.2


def to_godot(v):
    """Blender Z-up -> Godot Y-up (what the glTF exporter does)."""
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


# ---------------------------------------------------------------- freeze frame 1
for o in objs:
    o.animation_data_clear()
    if o.type == 'LIGHT':
        o.data.animation_data_clear()
for m in bpy.data.materials:
    m.animation_data_clear()
    if m.node_tree:
        m.node_tree.animation_data_clear()

# nodes the game switches on later stay in the file, hidden at start
LATER = [o for o in objs if o.type == 'MESH' and ('speaker_grill_bar' in o.name or 'speaker_panel' in o.name)
         and o.parent and o.parent.name.startswith('02_emergency_weather_radio')]
later_names = {o.name for o in LATER}
for o in list(objs):
    if o.type in ('CAMERA',):
        objs.remove(o)
    elif o.hide_render and o.name not in later_names:
        objs.remove(o)
for o in LATER:
    o.hide_render = o.hide_viewport = False
for c in bpy.data.collections:
    c.hide_render = c.hide_viewport = False

# ---------------------------------------------------------------- groups (mirrors GROUPS in pipeline/scene/story_parts/story_5_render_setup.py)
def kids(root):
    return [o for o in objs[root].children_recursive if o.type == 'MESH'] if root in objs else []


def named(*prefixes):
    return [o for o in objs if o.type == 'MESH' and o.name.startswith(prefixes)]


# the game reads the world map on the microfiche reader; the story video's paper wall map goes
for o in named('pnw_map', 'map_pin_'):
    objs.remove(o, do_unlink=True)

story = bpy.data.collections['Story']
radio = kids('02_emergency_weather_radio') + named('radio_speaker_hole', 'radio_wire_')
GROUPS = {
    'shutters': [o for o in bpy.data.collections['Shutters_Closed'].all_objects if o.type == 'MESH'],
    'cabinet': [o for o in bpy.data.collections['Cabinet_Closed'].all_objects if o.type == 'MESH'],
    'microfiche': kids('14_microfiche_reader'),
    'speaker': [o for o in objs['speaker_rig'].children_recursive if o.type == 'MESH'],
    'radio': radio,
    # the jar of dried mushrooms and the rolling papers: dropped from the game, which takes these two
    # groups out of the room at start-up (scripts/main.gd REMOVED_PROPS). Kept here so they stay removable.
    'jar': named('jar_'),
    'papers': named('papers_'),
    'bench': kids('01_wooden_workbench') + named('cutting_mat'),
    'sky': named('storm_window_emit'),
    'lantern': kids('10_emergency_lantern'),
    'instruments': kids('08_wall_weather_instruments'),
    'power': kids('04_portable_power_station'),
    # the purifier's jerrycan fills while it runs and is taken into the inventory (water_filter.gd)
    'jug': [o for o in kids('07_uv_water_filter') if o.name.startswith('jug_')],
    # the purifier and the rain catcher on the window sill that feeds it
    'filter': kids('07_uv_water_filter') + named('rain_catcher_'),
    'crates': kids('09_supply_crates'),
    'sandbags': kids('06_sandbag_flood_barrier'),
    'flashlight': kids('11_flashlight'),
    # the lead-acid battery lifts out of its dock; the dock and its cord stay
    'battery': [o for o in kids('15_battery_charger') if o.name.startswith('leadacid_')],
    # the spare battery beside it in the dock (the aerator's, scripts/room/reef_fixes.gd)
    'battery2': [o for o in kids('15_battery_charger') if o.name.startswith('leadacid2_')],
    # the hanging lamp over the bench and its pull chain: lights out ends the day
    'pendant': named('pendant_'),
    # the open sack of reef salt mix by the supply cabinet (scripts/room/salt_bag.gd)
    'salt': kids('16_reef_salt_bag'),
}
taken = set()
for name in GROUPS:                                  # an object belongs to the first group that lists it
    GROUPS[name] = [o for o in GROUPS[name] if o.name not in taken]
    taken |= {o.name for o in GROUPS[name]}

bpy.context.view_layer.update()
group_roots = {}
for name, members in GROUPS.items():
    mset = set(members)
    g = objs.new(f'grp_{name}', None)
    scene.collection.objects.link(g)
    roots = set()
    for m in members:
        a = m
        while a.parent and a.parent.type in ('EMPTY', 'MESH') and \
                all(d in mset for d in a.parent.children_recursive if d.type == 'MESH') and \
                (a.parent.type != 'MESH' or a.parent in mset):
            a = a.parent
        roots.add(a)
    for r in roots:
        mw = r.matrix_world.copy()
        r.parent = g
        r.matrix_parent_inverse.identity()
        r.matrix_world = mw
    group_roots[name] = sorted(r.name for r in roots)

# ---------------------------------------------------------------- flatten materials for glTF
def find(nt, idname):
    return next((n for n in nt.nodes if n.bl_idname == idname), None)


mat_info = {}
for m in bpy.data.materials:
    if not m.node_tree:
        continue
    nt = m.node_tree
    diff = find(nt, 'ShaderNodeBsdfDiffuse')
    emit = find(nt, 'ShaderNodeEmission')
    img = find(nt, 'ShaderNodeTexImage')
    info = {'kind': 'toon', 'color': [1, 1, 1], 'strength': 0.0}
    if m.name == 'toon_outline':
        info = {'kind': 'outline', 'color': list(emit.inputs['Color'].default_value)[:3], 'strength': 1.0}
    elif m.name in ('storm_window_emit', 'wall_hole_view'):
        info = {'kind': 'sky', 'color': [0.1, 0.42, 0.95], 'strength': 2.5}
    elif diff:
        info['color'] = list(diff.inputs['Color'].default_value)[:3]
    elif emit:
        info = {'kind': 'emit', 'color': list(emit.inputs['Color'].default_value)[:3],
                'strength': emit.inputs['Strength'].default_value}
    mat_info[m.name] = info
    image = img.image if img else None
    nt.nodes.clear()
    bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(bsdf.outputs[0], out.inputs['Surface'])
    bsdf.inputs['Base Color'].default_value = (*info['color'], 1)
    bsdf.inputs['Roughness'].default_value = 1.0
    if info['kind'] in ('emit', 'outline', 'sky'):
        bsdf.inputs['Emission Color'].default_value = (*info['color'], 1)
        bsdf.inputs['Emission Strength'].default_value = info['strength']
    if image:
        t = nt.nodes.new('ShaderNodeTexImage')
        t.image = image
        nt.links.new(t.outputs['Color'], bsdf.inputs['Base Color'])
        info['texture'] = True

# ---------------------------------------------------------------- lights + camera rig -> json
lights = []
for o in [o for o in objs if o.type == 'LIGHT']:
    d = o.data
    fwd = o.matrix_world.to_3x3() @ Vector((0, 0, -1))
    lights.append({'name': o.name, 'type': d.type, 'pos': to_godot(o.matrix_world.translation),
                   'dir': to_godot(fwd.normalized()), 'color': list(d.color), 'energy': d.energy,
                   'size': getattr(d, 'size', 0.0), 'radius': getattr(d, 'shadow_soft_size', 0.0)})
    objs.remove(o)

# the radio camera view looks at the middle of the transceiver + power-supply front
rcase = [o for o in kids('02_emergency_weather_radio') if o.name.startswith(('transceiver_case', 'power_supply_case'))]
rpts = [o.matrix_world @ Vector(c) for o in rcase for c in o.bound_box]
radio_front = ((min(p.x for p in rpts) + max(p.x for p in rpts)) / 2, min(p.y for p in rpts),
               (min(p.z for p in rpts) + max(p.z for p in rpts)) / 2)

# the microfiche display's screen: the game draws its idle globe from the screen's centre and size
fs = next(o for o in kids('14_microfiche_reader') if o.name.startswith('fiche_screen'))
fpts = [fs.matrix_world @ v.co for v in fs.data.vertices]          # the mesh, not the outline hull
flo = Vector([min(p[i] for p in fpts) for i in range(3)])
fhi = Vector([max(p[i] for p in fpts) for i in range(3)])
fiche_screen = {'center': to_godot((flo + fhi) / 2), 'size': [round(fhi.x - flo.x, 4), round(fhi.z - flo.z, 4)]}

# the cutting mat: centre of its printed top (Godot coords) + the build grid it carries
mat_obj = objs['cutting_mat']
mat_top = max((mat_obj.matrix_world @ v.co for v in mat_obj.data.vertices), key=lambda v: v.z).z
craft = json.loads((PIPE_SCENE / 'mat_meta.json').read_text())
craft['mat_center'] = to_godot((mat_obj.matrix_world.translation.x, mat_obj.matrix_world.translation.y, mat_top))

world = scene.world.node_tree.nodes.get('Background') if scene.world and scene.world.use_nodes else None
TILT, DIST, LOOK_Z = 8.0, 12.0, 1.55
meta = {
    'groups': list(GROUPS),
    'group_roots': group_roots,
    'start_hidden': sorted(later_names),
    'materials': mat_info,
    'lights': lights,
    'world_color': list(world.inputs['Color'].default_value)[:3] if world else [0, 0, 0],
    'camera': {'ortho_width': 6.6, 'tilt_deg': TILT, 'x_left': WIN_X, 'x_right': 2.6,
               'pos_y': LOOK_Z + DIST * math.sin(math.radians(TILT)),
               'pos_z': -(WALL_Y - DIST * math.cos(math.radians(TILT)))},
    'points': {'window': to_godot((WIN_X, WALL_Y, 1.53)),
               'speaker_mount': to_godot(objs['speaker_rig'].matrix_world.translation),
               'radio_front': to_godot(radio_front),
               'fiche_screen': fiche_screen,
               # the hole in the wall under the window: the outside seen through it centres here
               'hole': to_godot(sum((objs['wall_hole_view'].matrix_world @ Vector(c) for c in objs['wall_hole_view'].bound_box),
                                    Vector()) / 8) if 'wall_hole_view' in objs else None},
    'craft': craft,
}

OUT.mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT / 'shelter.glb'), export_format='GLB', export_apply=True,
                          export_lights=False, export_cameras=False, export_animations=False,
                          export_extras=True, export_yup=True, use_visible=False)
(OUT / 'scene_meta.json').write_text(json.dumps(meta, indent=1))
print('EXPORTED', {k: len(v) for k, v in GROUPS.items()})
