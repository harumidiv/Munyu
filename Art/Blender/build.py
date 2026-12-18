"""Create editable Blender scenes or export their evaluated geometry. See README.md."""
import argparse
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
from mesh import Model
import cast
import residents
import scenery
import platforms
import props
from usdz import pack

RECIPES = {
    'Characters/Munyu': cast.rider,
    **{'Enemies/'+name: recipe for name, recipe in residents.recipes.items()},
    'Enemies/Guard': lambda: cast.guard(False),
    'Enemies/King': lambda: cast.guard(True),
    'Enemies/Mochi': lambda: cast.sweet('Mochi'),
    'Enemies/Ghost': lambda: cast.sweet('Ghost'),
    'Enemies/Konpeito': lambda: cast.sweet('Konpeito'),
    'Collectibles/MunyuBerry': props.berry,
    'Collectibles/Drop': props.drop,
    'Environment/Gate': props.gate,
    'Environment/Bridge': props.bridge,
    'Environment/Lollipop': props.lollipop,
    'Environment/Portal': props.portal,
    'Environment/Castle': scenery.castle,
    'Environment/Windmill': scenery.windmill,
    'Environment/Tree': lambda: scenery.tree(False),
    'Environment/Matcha': lambda: scenery.tree(True),
    'Platforms/Pudding': platforms.pudding,
    'Platforms/Macaron': platforms.macaron,
    'Platforms/Foam': platforms.foam,
    'Platforms/Jelly': lambda: platforms.gummy(False),
    'Platforms/Slime': lambda: platforms.gummy(True),
    'Platforms/Wax': lambda: platforms.bonbon(False),
    'Platforms/WaxCracked': lambda: platforms.bonbon(True),
}


def to_blender(p):
    return p[0], -p[2], p[1]


def to_game(p):
    return p[0], p[2], -p[1]


def create_scene(model, source):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = model.name
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 32
    scene.unit_settings.system = 'METRIC'
    pivots = {}
    for name, (parent, pos) in model.parts.items():
        obj = bpy.data.objects.new(name, None)
        scene.collection.objects.link(obj)
        obj.empty_display_size = .052
        obj.parent = pivots.get(parent)
        obj.location = to_blender(pos)
        pivots[name] = obj
    paints = {}
    for name, (rgb,rough,metal,alpha) in model.paints.items():
        mat = bpy.data.materials.new(name)
        if bpy.app.version < (5, 0, 0):
            mat.use_nodes = True
        mat.diffuse_color = (*rgb,alpha)
        shader = mat.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Base Color'].default_value = mat.diffuse_color
        shader.inputs['Roughness'].default_value = rough
        shader.inputs['Metallic'].default_value = metal
        shader.inputs['Alpha'].default_value = alpha
        paints[name] = mat
    for (part, paint), (verts, faces) in model.meshes.items():
        mesh = bpy.data.meshes.new('P_'+part+'_'+paint)
        mesh.from_pydata([to_blender(v) for v in verts], [], faces)
        mesh.update()
        mesh.materials.append(paints[paint])
        for face in mesh.polygons:
            face.use_smooth = len(face.vertices) == 4
        obj = bpy.data.objects.new(mesh.name, mesh)
        scene.collection.objects.link(obj)
        obj.parent = pivots[part]
    bpy.context.view_layer.update()
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            from mathutils import Vector
            view.region_3d.view_rotation = Vector((-.37,1,-.27)).to_track_quat('-Z','Y')
            view.shading.color_type = 'MATERIAL'
            view.overlay.show_extras = False
            view.region_3d.view_distance = 13 if model.name == 'Castle' else 5
            view.region_3d.view_location.z = {'Castle':4,'Windmill':2.5,'Munyu':1.15,
                                            'Tree':1.8,'Matcha':1.8}.get(model.name,.3)
    source.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)


# Only these pivots and material slots are referenced by name in Swift.
# Geometry and all other materials come directly from the edited .blend.
PIVOTS = {
    'Munyu': {'Coil':'Root', 'Rider':'Root', 'Head':'Rider',
              'EarL':'Head', 'EarR':'Head', 'EyeL':'Head', 'EyeR':'Head'},
    **{name: {'ArmL': 'Root', 'ArmR': 'Root'}
       for name in ('HoneyBee', 'SodaCrab', 'Walrus', 'MoonOwl')},
    'LavaDrake': {'Flame': 'Root'},
    'EmberPudding': {'Flame': 'Root'},
    'Guard': {'Lid':'Root'},
    'King': {k:'Root' for k in ('Lid','FistL','FistR','Jewel0','Jewel1','Jewel2')},
    'Mochi': {'Face':'Root'},
    'Ghost': {'Face':'Root'},
    'Konpeito': {'Face':'Root', 'Core':'Root', 'Spikes':'Root'},
    'Portal': {'Sheet':'Root'},
    'Windmill': {'Wheel':'Root', 'Lock':'Root'},
}
SLOTS = {
    'Guard': {('Lid','Brass')},
    'King': {('Lid','Brass')},
    'Konpeito': {('Core','Candy'), ('Spikes','Candy')},
    'Portal': {('Sheet','Jelly')},
    'Tree': {('Root','Tint')},
    'MunyuBerry': {('Root','Berry')},
    'Drop': {('Root','Amber')},
}
FINISHES = {'biscuit','cream','custard','caramel','wax','syrup','gel','film','glint'}


def read_scene(path):
    """Export in pivot space, including edits, mesh transforms and applied modifier results."""
    import bpy
    model = Model(Path(path).name)
    graph = bpy.context.evaluated_depsgraph_get()
    origins = {}
    pivots = {'Root': None, **PIVOTS.get(model.name, {})}
    for name, parent in pivots.items():
        pivot = bpy.context.scene.objects[name]
        if pivot.type != 'EMPTY' or (pivot.parent.name if pivot.parent else None) != parent:
            raise ValueError('Required pivot hierarchy changed: '+name)
        point = pivot.matrix_world.translation.copy()
        origins[name] = point
        if parent:
            model.part(name, to_game(point-origins[parent]), parent)
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH' or obj.hide_render:
            continue
        pivot = obj.parent
        while pivot and pivot.name not in origins:
            pivot = pivot.parent
        if not pivot:
            raise ValueError('Parent mesh to a named pivot: '+obj.name)
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            by_slot = {}
            for tri in mesh.loop_triangles:
                by_slot.setdefault(tri.material_index, []).append(tuple(tri.vertices))
            for index, triangles in by_slot.items():
                mat = evaluated.material_slots[index].material
                name = mat.name
                if not re.fullmatch('[A-Za-z0-9_]+',name):
                    raise ValueError('Use alphanumeric material names: '+name)
                shader = next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
                inputs = shader.inputs
                model.paints[name] = (tuple(inputs['Base Color'].default_value[:3]),
                                      inputs['Roughness'].default_value,
                                      inputs['Metallic'].default_value, inputs['Alpha'].default_value)
                verts, faces = model.meshes.setdefault((pivot.name,name),([],[]))
                ids = {}
                flip = evaluated.matrix_world.to_3x3().determinant() < 0
                for tri in triangles:
                    for i in tri:
                        if i not in ids:
                            ids[i] = len(verts)
                            p = evaluated.matrix_world @ mesh.vertices[i].co
                            verts.append(to_game(p-origins[pivot.name]))
                    faces.append(tuple(ids[i] for i in (tri[::-1] if flip else tri)))
        finally:
            evaluated.to_mesh_clear()
    empty = set(pivots) - {p for p, _ in model.meshes} - set(pivots.values())
    if empty:
        raise ValueError(f'Empty model parts: {empty}')
    if path.startswith('Platforms/') and not model.paints.keys() <= FINISHES:
        raise ValueError(f'Unsupported layer: {model.paints.keys()-FINISHES}')
    missing = SLOTS.get(model.name,set()) - model.meshes.keys()
    if missing:
        raise ValueError(f'Missing mesh or renamed material: {missing}')
    return model


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['create','export'])
    parser.add_argument('paths', nargs='*', help='e.g. Characters/Munyu')
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:])
    import bpy
    if not bpy.app.background:
        raise RuntimeError('Run with --background so no unsaved work is closed')
    for path in args.paths or RECIPES:
        source = HERE/(path+'.blend')
        dest = HERE.parents[1]/'Munyu/Models'/(path+'.usdz')
        if args.action == 'create' and source.exists():
            print('Keeping existing source:',source)
            continue
        if path not in RECIPES:
            raise ValueError('Unknown model: '+path)
        if args.action == 'create' or (path == 'Collectibles/MunyuBerry' and not source.exists()):
            create_scene(RECIPES[path](),source)
        elif args.action == 'export':
            bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False)
        pack(read_scene(path),dest)


if __name__ == '__main__':
    main()
