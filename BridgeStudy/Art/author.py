"""Run using Blender 4.5 in background mode or its official bpy distribution."""
import math, os, sys
from pathlib import Path
import bpy
from mathutils import Vector
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from armor import build_tank
from forms import Forms
from write_models import export

MODELS=Path(os.environ.get("CROSSING_MODELS",HERE.parent/'Models'))
RENDERS=Path(os.environ.get("CROSSING_WORK",HERE.parents[1]/'DerivedData'/'BridgeStudy'))
for folder in (MODELS,RENDERS):
    folder.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
bpy.context.preferences.filepaths.save_version=0
scene.unit_settings.system='METRIC'
scene.render.engine='CYCLES'
scene.cycles.samples=12
scene.cycles.use_denoising=True
scene.cycles.max_bounces=3
scene.render.resolution_x=1586
scene.render.resolution_y=992
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.view_settings.exposure=.26
scene.world=bpy.data.worlds.new('Late harvest')
scene.world.use_nodes=True
sky=scene.world.node_tree.nodes['Background']
sky.inputs[0].default_value=(.38,.48,.67,1)
sky.inputs[1].default_value=.82

def camera(name,at,width,elevation=47,bearing=27):
    a=math.radians(bearing)
    e=math.radians(elevation)
    direction=Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))
    data=bpy.data.cameras.new(name)
    data.type='ORTHO'
    data.ortho_scale=width
    data.clip_end=200
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    obj.location=Vector(at)+direction*40
    obj.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
    return obj

def sun():
    data=bpy.data.lights.new('Amber sunlight','SUN')
    data.energy=4.94
    data.angle=math.radians(5)
    data.color=(1,.815,.584)
    o=bpy.data.objects.new(data.name,data)
    bpy.context.collection.objects.link(o)
    o.location=(-7,2,7)
    o.rotation_euler=Vector((1,-.066,-.634)).to_track_quat('-Z','Y').to_euler()

def render(name,cam,width=1586,height=992,samples=12):
    scene.camera=cam
    scene.render.resolution_x=width
    scene.render.resolution_y=height
    scene.cycles.samples=samples
    scene.render.filepath=str(RENDERS/(name+'.png'))
    bpy.ops.render.render(write_still=True)

sun()
blue=build_tank(False)
red=build_tank(True)
export(blue,'vanguard',MODELS)
export(red,'juggernaut',MODELS)
if '--garage' in sys.argv:
    for i,t in enumerate([blue,red]):
        t.location=((i-.5)*3.05,(i-.5)*1.65,.0)
        t.children[0].rotation_euler.z=(-1.39 if not i else 1.37)
        t.children[1].rotation_euler.z=(-1 if not i else 1.27)
    plinth=Forms('Matte','Masonry')
    plinth.box((0,0,-.18),(40,40,.36),'827867')
    plinth.bake()
    render('garage',camera('Workshop',(0,0,.47),7,37),1392,760,12)
else:
    from valley import valley,LAYOUT
    from finishes import cycles_materials
    environment=valley()
    export(environment,'crossing',MODELS)
    cycles_materials()
    for t,spec in zip([blue,red],LAYOUT["tanks"]):
        t.location=(spec['x'],spec['y'],.018)
        t.children[0].rotation_euler.z=spec["hull"]
        t.children[1].rotation_euler.z=spec["turret"]
    scene.camera=camera('The Crossing',(-2.8,-1.39,0),24)
    camera('Vanguard',(-4.05,-.48,.43),4.95,32,28)
    camera('Juggernaut',(4.15,.47,.47),4.95,34,-112)
    bpy.ops.object.select_all(action='DESELECT')
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                space=area.spaces.active
                space.region_3d.view_perspective='CAMERA'
                space.shading.color_type='VERTEX'
                space.overlay.show_overlays=False
    bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/'The Crossing.blend'),compress=True)
    if '--render' in sys.argv:
        render('valley',scene.camera)
