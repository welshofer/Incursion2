"""Editable landscape set for the large battlefields. Use Blender 4.5 or bpy."""
import sys, os
from pathlib import Path
from math import cos, sin, pi, tau, atan2, sqrt
import bpy
from mathutils import Vector, Matrix
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from forms import Forms, group, tint
import valley as base
from valley import rng, U, pick, oval, tuft, blossom
from write_models import export

OUT = Path(os.environ.get('CROSSING_MODELS', HERE.parent/'Models')).resolve()
OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
kit = group('Landscape')
parts = []

def asset(name):
    obj = group(name, kit)
    parts.append(obj)
    return obj

def bank(parent, wild=False):
    """One running metre. The water always lies on the positive local x side."""
    wall = Forms('Limestone courses','Masonry')
    stones = Forms('Streambed','Waterline')
    foam = Forms('Whitewater','Spray')
    reeds = Forms('Flag iris','Meadow')
    if wild:
        wall.box((-.052,0,-.392),(.21,1.02,.785),'785133')
        for n in range(6):
            oval(wall, U(-.05,.11), n*.19-.466, -.341, U(.19,.43), U(.22,.355), U(.36,.61),
                 pick(['bb8352','955a31','c57e46','996542']), 7, U(-.28,.28))
    else:
        wall.box((.048,0,-.371),(.237,1.01,.76),'473f31')
        for row in range(4):
            first = U(.359,.656)
            for end, length in ((first,first),(1,1-first)):
                cap = row == 3
                z = .083 if cap else -.58+.247*row
                wall.box((.049+U(-.008,.008),end-length*.5-.5,z+U(-.004,.004)),
                         (.284,length-.009,.119 if cap else .242),
                         tint(pick(base.brick_tones),(.42,.73,.984,1.227)[row]),
                         .013, (U(-.021,.021),U(-.012,.012),U(-.017,.017)),corner=.03)
    for i in range(rng.randint(4,10)):
        r = U(.039,.225)
        x, y = U(.19,.71), U(-.445,.445)
        oval(stones,x,y,-.504,r,r*U(.56,1.23),r*U(.48,1.12),
             tint(pick(base.rock_tones),1.17),7,U(0,tau))
        if r > .098 and x > .24: base.wake(foam,x,y,r)
    if rng.random() < .71:
        y = U(-.29,.29)
        for _ in range(4):
            tuft(reeds,U(.247,.448),y+U(-.145,.145),U(.387,.94),-.536,17,True)
    for f in [wall, stones, foam, reeds]: f.bake(parent)

def outcrop(parent, canyon):
    rocks = Forms('Ribbon strata' if canyon else 'Granite shoulder','Sandstone' if canyon else 'Boulder')
    stone = pick(['af6643','b1653a','b36b46','ad6a49','a15c39']) if canyon else pick(base.rock_tones)
    if not canyon:
        for i in range(4):
            r = U(.28,.49) if i else .72
            oval(rocks,U(-.25,.25) if i else 0,U(-.28,.28) if i else 0,-.07,
                 r*.93,r,r*U(1.34,2.09),tint(stone,U(.906,1.29)),8,U(0,pi))
    else:
        # Strata share a fault line. Occasional wider shelves interrupt the cliff face.
        def butte(x,y,scale,h):
            outline = [(u*U(.86,1.09)*scale,v*U(.86,1.09)*scale,U(-.078,.078)*h)
                       for u,v in Forms.profile(1.294,1.296,U(.123,.386))]
            cut = U(.28,.45)
            levels = [(-.21,1.18,.27),(.083,1.14,.57),(.19,1,.84),(cut-.014,.969,.87),
                      (cut,.904,.64),(cut+.029,1.016,.71),(cut+.08,.98,1.49),(.66,.925,1.07),
                      (.69,.893,.819),(.71,.935,.813),(.942,.849,1.19),(1,.793,1.64)]
            slant = U(-.115,.121)
            top = U(.19,.39)
            rings = []
            for z,s,k in levels:
                ring = [(u*s*U(.972,1.017)+slant*z,v*s*U(.972,1.016),
                         h*z+dz+.08*u+.05*v) for u,v,dz in outline]
                rings.append((ring,k))
                if z==1: rings.append(([(u*top,v*top,h*1.017+dz*.31) for u,v,dz in outline],1.47))
            rocks.stack(rings,tint(stone,U(.92,1.189)),(x,y,0),U(-.17,.17))
        butte(0,0,1,U(1.31,1.79))
        for i in range(3):
            a = tau*i/3+U(-.23,.24)
            butte(cos(a)*.49,sin(a)*.49,U(.23,.47),U(.37,1.28))
    for i in range(11):
        a = U(0,tau)
        r = U(.055,.235)
        oval(rocks,cos(a)*.673,sin(a)*.673,.017,r,r*.82,r*U(.55,1.416),
             tint(stone,U(.79,1.37)),6,U(0,pi))
    rocks.bake(parent)

def grass(parent, dry=False):
    plant = Forms('Seedheads','Meadow')
    for i in range(9):
        x,y = U(-.323,.312), U(-.355,.348)
        tuft(plant,x,y,U(.074,.221),n=rng.randint(6,12))
        if not dry and rng.random()<.65:
            for j in range(3):
                blossom(plant,x+U(-.106,.106),y+U(-.125,.095))
    if dry:
        plant.colors = [(r*1.133,g*.849,b*.851,a) for r,g,b,a in plant.colors]
        for i in range(32):
            over=U(0,tau)
            r=U(.091,.421)
            x,y = cos(over)*r,sin(over)*r
            plant.poly([(0,0,0),(x*.51+.023,y*.55-.024,r*.581),
                        (x,y,r*U(.39,1.321)),(x*.51-.021,y*.55+.021,r*.551)],pick(['b99554','ba8948','c9a154']))
    plant.bake(parent)

def debris(parent, desert):
    gravel = Forms('Roadside debris','Masonry')
    for j in range(rng.randint(6,14)):
        r = U(.035,.184) if j<4 else U(.011,.078)
        color = pick(['8d5334','a36a45','b56d3a','db915b','9d8165']) if desert else pick(base.rock_tones)
        oval(gravel,U(-.32,.32),U(-.26,.26),-.012,r,r*.73,r*.582,color,6,U(0,tau))
    gravel.bake(parent)

def oak(parent, idx):
    wood = Forms('Branchwork','Wood')
    foliage = Forms('Crown','Leaf')
    base.tree(wood,foliage,0,0,1,idx)
    wood.bake(parent)
    foliage.bake(parent)
    litter = Forms('Leaf litter','Meadow')
    for i in range(46):
        a, r = U(0,tau), U(.19,1.17)
        s, x, y = U(.012,.051), cos(a)*r, sin(a)*r
        litter.poly([(x+s*cos(a+k*pi/2),y+s*.61*sin(a+k*pi/2),.007+U(.001,.006))
                     for k in range(4)],pick(['7e6324','b17b28','ab731e','c1983c','a88538']))
    litter.bake(parent)

def juniper(parent):
    wood = Forms('Branchwork','Wood')
    needles = Forms('Juniper','Needles')
    a, b = (0,0,-.04), (U(-.12,.12),U(-.085,.085),U(1.693,2.13))
    wood.cylinder(a,b,.117,'513727',9,r2=.019)
    for i in range(8):
        t = tau*i/8
        wood.cylinder((.25*cos(t),.25*sin(t),.016),(0,0,U(.193,.51)),.022,'5a3824',6,r2=.067)
    base_col = pick(['48562d','435236','4d623e','34482e','5e663b'])
    for i in range(33):
        progress = i/34.
        alpha = i*2.39996 + U(-.237,.163)
        h = .391+progress*(b[2]-.426)
        center = Vector(b)*(h/b[2])
        size = (.546-.382*progress)*U(.731,1.26)
        end = center+Vector((cos(alpha)*size,sin(alpha)*size,U(.065,.29)))
        wood.cylinder(center,end,.032,'5a3a27',5,r2=.012)
        mid = center.lerp(end,.75)
        col = tint(base_col,U(.7,1.11)+.31*progress)
        # Slabs of dark needles with feathery light tips.
        oval(needles,*mid,.417*size,.492*size,.191*size,tint(col,.54),6,alpha)
        for j in range(25):
            ang = U(0,tau)
            tip = mid+Vector((cos(ang)*U(.23,.74),sin(ang)*U(.31,.79),U(-.269,.524)))*size
            width = Vector((sin(ang),-cos(ang),U(-.29,.29)))*size*.21
            root = mid.lerp(tip,.39)
            needles.poly([root-width,tip,root+width],tint(col,U(.659,1.651)))
    wood.bake(parent)
    needles.bake(parent)

def agave(parent):
    plant = Forms('Agave','Meadow')
    for j in range(4):
        x,y= (0.,0.) if not j else (U(-.312,.312),U(-.294,.294))
        h=.51 if not j else U(.171,.352)
        for i in range(32):
            phi = i*2.39996
            f = 1-i/35.
            ax = Vector((cos(phi),sin(phi),0))
            w = Vector((-sin(phi),cos(phi),0))*h*.091
            foot = Vector((x,y,0))
            top = foot + h*(ax*f+Vector((0,0,.16+(1.-f)*1.017)))
            mid = foot.lerp(top,.5)+Vector((0,0,h*.12))
            a = plant.ring([foot], '39402a')
            b = plant.ring([mid-w,mid+w], pick(['61845c','577556','778d62','768859']))
            c = plant.ring([top], 'beb566')
            plant.f.extend([a+b,c+b[::-1]])
    plant.bake(parent)


def fissures(parent):
    grit = Forms('Frost cracks','Tar')
    for _ in range(3):
        x,y=U(-.38,.38),U(-.45,.45)
        angle = U(0,tau)
        for i in range(rng.randint(4,12)):
            angle += U(-.821,.64)
            step=U(.034,.216)
            w=U(.003,.014)
            u,v=x+step*cos(angle),y+step*sin(angle)
            k,l=w*sin(angle),-w*cos(angle)
            grit.poly([(x-k,y-l,.003),(x+k,y+l,.003),(u+k*.5,v+l*.5,.003),(u-k*.5,v-l*.5,.003)],
                      pick(['5c5043','655646','7d6d5f','554735']))
            x,y=u,v
    grit.bake(parent)

def ruts(parent):
    mark = Forms('Tread prints','Ruts')
    def line(t): return (-4.413-6.474*t,-.481-.35*sin(3.5*t)+.56*t+2.409*t**3)
    for s in (-1,1):
        for k in range(77):
            t = k/77
            x,y = line(t)
            u,v = line(t+.008)
            a = atan2(v-y,u-x)
            x += s*.439*sin(a)
            y -= s*.439*cos(a)
            for side in (-1,1):
                if k>65 and rng.random()<.55: continue
                mark.box((x+side*.054*sin(a),y-side*.054*cos(a),.001),
                         (.056,.104,.004),tint('604933',U(.88,1.511)),rot=a+side*.166)
    mark.bake(parent)

def eddy(parent):
    rocks=Forms('Channel bed','Waterline')
    foam=Forms('Channel eddies','Spray')
    for _ in range(2):
        x,y=U(-.39,.39),U(-.43,.43)
        r=U(.084,.241)
        oval(rocks,x,y,-.514,r*.85,r,r*.872,tint(pick(base.rock_tones),1.24),8,U(0,tau))
        base.wake(foam,x,y,r*.931)
    rocks.bake(parent)
    foam.bake(parent)

import landmarks
rng.seed(9213)
base.bridge(asset('Span'))
ruts(asset('Ruts'))
base.crate(asset('Crate'))
base.bale(asset('Bale'))
landmarks.barrels(asset('Drums'))
landmarks.mill(asset('Windmill'))
landmarks.barn(asset('Barn'))
landmarks.tank(asset('WaterTower'))
landmarks.mine(asset('Headframe'))
for i in range(4):
    base.wall(asset(f'Wall{i}'),(0,0),{(-1,0),(1,0)})
    if i<2: base.wall(asset(f'Corner{i}'),(0,0),{(1,0),(0,1)})
    bank(asset(f'Quay{i}'))
    bank(asset(f'Shore{i}'),True)
    eddy(asset(f'Eddy{i}'))
    outcrop(asset(f'Granite{i}'),False)
    outcrop(asset(f'Cliff{i}'),True)
    oak(asset(f'Oak{i}'),i)
    juniper(asset(f'Juniper{i}'))
    grass(asset(f'Flowers{i}'))
    grass(asset(f'Straw{i}'),True)
    debris(asset(f'Verge{i}'),False)
    debris(asset(f'Talus{i}'),True)
    fissures(asset(f'Crack{i}'))
agave(asset('Agave'))
landmarks.timber_span(asset('Trestle'))
landmarks.stone_span(asset('Causeway'))
landmarks.trackway(asset('Tramline'))

# The pack opens as a contact sheet. Each prop is still an independently editable
# hierarchy with the origin at its contact point. Godot repositions only the roots.
for i, part in enumerate(parts):
    if i == 0: part.location = (-9,12,0)
    elif i == 1: part.location = (14,11,0)
    elif i < 9: part.location = ((i-5)*3.55,7,0)
    elif i in (64,65): part.location = (-4.7+(i-64)*9.4,-19,0)
    elif i==66: part.location = (0,-23,0)
    else:
        n = i-9
        part.location = ((n%9-4)*2.784,2.67-(n//9)*2.821,0)
export(kit,'field-kit',OUT)
scene.world = bpy.data.worlds.new('Quarry light')
scene.world.use_nodes=True
sky = scene.world.node_tree.nodes['Background']
sky.inputs[0].default_value=(.48,.59,.75,1)
sky.inputs[1].default_value=.643
bpy.ops.object.light_add(type='SUN',location=(-7,-3,12))
sun = bpy.context.object
sun.name='Harvest sun'
sun.rotation_euler=(.38,-.859,-.183)
sun.data.energy=2.28
sun.data.color=(1,.779,.478)
sun.data.angle=.119
bpy.ops.object.select_all(action='DESELECT')
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.overlay.show_overlays=False
        space.shading.type='SOLID'
        space.shading.color_type='VERTEX'
        space.shading.show_cavity=True
        space.region_3d.view_distance=36.
        space.region_3d.view_location=Vector((0,-4.2,0))
        space.region_3d.view_rotation=Vector((.255,-.724,.887)).to_track_quat('Z','Y')
        space.region_3d.view_perspective='ORTHO'
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Field Kit.blend'),compress=True)
print(f'{len(parts)} landscape assemblies saved.')
