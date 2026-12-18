"""Blender Cycles contact sheets for the editable assets, in Preview/Models."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector

here = Path(__file__).resolve().parent
output = here.parents[1]/'Preview/Models'


def place(path,x,y,z,size=1,turn=0):
    with bpy.data.libraries.load(str(here/(path+'.blend')),link=False) as (source,dest):
        names = list(source.objects)
        dest.objects = names[:]
    parts = dict(zip(names,dest.objects))
    for obj in parts.values():
        bpy.context.scene.collection.objects.link(obj)
    root = parts['Root']
    root.location = (x,y,z)
    root.scale = (size,)*3
    root.rotation_euler.z = turn
    if path.endswith('/Munyu'):
        parts['Head'].rotation_euler.x = -.095
        parts['EarL'].rotation_euler.y = -.32
        parts['EarR'].rotation_euler.y = .32
    if 'Wheel' in parts:
        parts['Wheel'].rotation_euler.y = -.63


def point_at(obj,target):
    obj.rotation_euler = (Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()


def light(position,power,size,color):
    bpy.ops.object.light_add(type='AREA',location=position)
    lamp = bpy.context.object
    lamp.data.energy = power
    lamp.data.color = color
    lamp.data.shape = 'DISK'
    lamp.data.size = size
    point_at(lamp,(0,0,1))


def render(sheet):
    berry = here/'Collectibles/MunyuBerry.blend'
    if sheet == 'Cast' and not berry.exists():
        sys.path.insert(0, str(here))
        from build import create_scene
        from props import berry as make_berry
        create_scene(make_berry(), berry)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'Khronos PBR Neutral'
    world = bpy.data.worlds.new('Softbox')
    world.color = (.56,.59,.68)
    if world.node_tree:
        bg = world.node_tree.nodes.get("Background")
        bg.inputs["Color"].default_value = (.61,.698,.883,1)
        bg.inputs["Strength"].default_value = .69
    scene.world = world
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.012))
    floor = bpy.data.materials.new('Backdrop')
    floor.diffuse_color = (.56,.758,.891,1) if sheet != 'Platforms' else (.98,.788,.711,1)
    if floor.node_tree:
        bsdf = floor.node_tree.nodes.get('Principled BSDF')
        bsdf.inputs['Base Color'].default_value = floor.diffuse_color
        bsdf.inputs['Roughness'].default_value = .74
    bpy.context.object.data.materials.append(floor)
    light((-4,-4,7),605,5,(1,.89,.81))
    light((5,-2,5),335,4,(.8,.9,1))
    light((1,5,6),730,3,(1,.92,.87))
    if sheet=='Cast':
        place('Characters/Munyu',-2.27,-.27,0,1.43,.407)
        place('Enemies/Guard',-.28,-1.89,0,1.19,-.39)
        place('Enemies/King',2.016,-1.67,0,1.394,-.41)
        place('Enemies/Mochi',-.274,1.99,0,1.061,.23)
        place('Enemies/Ghost',1.293,2.31,.33,1.13,-.21)
        place('Enemies/Konpeito',2.934,2.76,0,1.089,-.38)
        place('Collectibles/MunyuBerry',-.94,-.395,3.13,.73,-.18)
        place('Collectibles/Drop',-.131,-.345,2.936,.65,.34)
        width,height,angle = 8.59,1.33,.517
    elif sheet=='Residents':
        for i,(chief,foe) in enumerate([('HoneyBee','Sprout'),('SodaCrab','SodaFish'),
                                        ('Walrus','Penguin'),('LavaDrake','EmberPudding'),
                                        ('MoonOwl','Comet')]):
            x = (i-2)*2.75
            place('Enemies/'+chief,x,2.1,.27 if i in (0,4) else 0,
                  [1.24,1.22,1.15,1.23,1.17][i],.31 if i<2 else -.31)
            place('Enemies/'+foe,x,-2,.37 if i in (1,4) else 0,1.15,.42 if i<2 else -.42)
        width,height,angle = 14.2,1.06,.54
        scene.render.resolution_y = 584
    elif sheet=='Platforms':
        for i,name in enumerate(['Pudding','Macaron','Foam','Slime','Jelly','Wax','WaxCracked']):
            x = (i-1)*2.43 if i<3 else (i-4.5)*2.36
            place('Platforms/'+name,x,1.62 if i<3 else -1.55,.425,.759,.073)
        width,height,angle = 10.29,.42,.779
    elif sheet=='Village':
        place('Environment/Castle',-1.452,1.64,0,.45,.26)
        place('Environment/Windmill',2.34,1.76,0,.639,-.359)
        place('Environment/Tree',-3.37,-.61,0,.53,.25)
        place('Environment/Matcha',3.85,-.50,0,.569,0)
        place('Environment/Gate',-1.803,-1.84,0,.396,-1.25)
        place('Environment/Lollipop',-.53,-1.8,0,.69,.26)
        place('Environment/Portal',2.667,-1.61,0,.58,-.31)
        place('Environment/Bridge',.84,-1.82,.179,.5,.18)
        width,height,angle = 9.74,1.52,.491
    else:
        raise ValueError(sheet)
    bpy.ops.object.camera_add(location=(0,-14,14*angle+height))
    scene.camera = bpy.context.object
    point_at(scene.camera,(0,0,height))
    scene.camera.data.type = 'ORTHO'
    scene.camera.data.ortho_scale = width
    scene.render.filepath = str(output/(sheet+'.png'))
    bpy.ops.render.render(write_still=True)


if not bpy.app.background:
    raise RuntimeError('Use --background')
output.mkdir(parents=True,exist_ok=True)
for sheet in sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['Cast','Village','Platforms','Residents']:
    render(sheet)
