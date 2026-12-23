"""Editable light tank, field battery, mine and supply cache for Incursion 2.

Run with Blender 4.5's Python. Model forward is +Y. All pivots are in tiles.
"""
import math
import os
import sys
from math import sin, cos, tau, pi
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from armor import undercarriage, STEEL, IRON, EDGE, DEEP, RUBBER, CREAM
from forms import Forms, group, tint
from write_models import export

BRASS = 'dfa855'
NAVY = '16376d'
BLUE = '295cad'
AZURE = '5b98ed'


def scout():
    root = group('Scout')
    hull = group('Hull', root)
    turret = group('Turret', root)
    recoil = group('Recoil', turret)
    running = group('Running gear', hull)
    undercarriage(running, False)
    running.scale = (.843, .86, .889)
    body = Forms('Skirt', 'Enamel')
    hardware = Forms('Tooling')
    # The high nose sits over short tracks, with an exposed engine at the rear.
    body.armor((0, 0, 0), [(.127,.575,1.312,.09,0,.45),(.286,.664,1.52,.091,.014,.75),
                            (.369,.68,1.48,.081,.012,1),(.484,.621,1.162,.096,-.079,1.1)],BLUE)
    for side in (-1, 1):
        x = .379 * side
        body.box((x,-.008,.372),(.244,1.518,.067),NAVY,.012,corner=.07)
        body.box((x,-.021,.404),(.231,1.466,.042),BLUE,.008,corner=.061)
        for y in (-.469,.393):
            body.box((x,y,.433),(.19,.295,.048),AZURE,.012,corner=.017)
            for dy in (-.098,.098):
                hardware.box((x,y+dy,.46),(.192,.014,.009),STEEL)
                hardware.disc(x+.053*side,y+dy,.466,.009,.006,EDGE,8)
        for y in [-.521,-.19,.148,.472]:
            hardware.bar((x+.111*side,y,.393),(x+.111*side,y-.047,.278),.028,.032,STEEL,.004)
        body.box((x,.621,.427),(.206,.066,.009),CREAM,rot=side*.293)
        hardware.cylinder((x,.663,.453),(x,.717,.456),.045,IRON,12,bevel=.007)
        hardware.cylinder((x,.715,.456),(x,.721,.456),.034,CREAM,12)
        hardware.cylinder((x,-.42,.446),(x,-.737,.446),.044,IRON,12,bevel=.003)
        hardware.cylinder((x,-.73,.446),(x,-.745,.446),.032,DEEP,12)
        body.box((side*.196,.558,.46),(.046,.276,.014),CREAM,rot=(-.538,0,0))
    hardware.box((0,-.459,.488),(.48,.343,.028),IRON,.007)
    for j in range(7):
        hardware.box((0,-.58+.04*j,.515),(.408,.021,.024),STEEL,.004,rot=(.38,0,0))
    hardware.disc(0,.005,.47,.314,.043,DEEP,28)
    hardware.disc(0,.005,.512,.297,.024,STEEL,28)
    body.bake(hull)
    hardware.bake(hull)
    cap = Forms('Cupola', 'Enamel')
    fit = Forms('Rangefinder')
    cap.armor((0,0,0),[(.526,.488,.505,.103,.002,.63),(.567,.624,.71,.115,-.014,.844),
                       (.706,.556,.637,.134,.012,1),(.753,.509,.59,.135,.017,1.129)],BLUE)
    cap.box((0,-.315,.627),(.388,.186,.113),NAVY,.017,corner=.034)
    cap.box((0,-.315,.691),(.38,.169,.036),BLUE,.009)
    for x in [-.123,.123]:
        fit.box((x,-.315,.713),(.027,.17,.018),IRON,.004)
    for side in (-1,1):
        cap.box((.28*side,.011,.646),(.035,.104,.14),CREAM,.003,rot=(0,-side*.23,0))
        cap.box((.213*side,.015,.758),(.044,.364,.008),CREAM)
        fit.disc(side*.204,-.228,.714,.028,.057,STEEL)
        fit.cylinder((side*.204,-.228,.771),(side*.242,-.294,1.081+side*.085),.009,IRON,8,.005)
        fit.disc(side*.242,-.294,1.08+side*.085,.009,.018,BRASS,8)
        fit.box((side*.213,.189,.786),(.109,.067,.068),IRON,.012)
        fit.box((side*.213,.224,.786),(.072,.008,.033),'73d3e4',.002)
    fit.disc(-.036,-.049,.753,.166,.035,DEEP,20)
    cap.disc(-.036,-.049,.789,.147,.047,AZURE,20)
    cap.disc(-.036,-.049,.836,.124,.009,BLUE,20)
    fit.box((-.035,-.103,.858),(.106,.018,.025),STEEL,.004)
    cap.box((0,.305,.654),(.253,.192,.221),NAVY,.035,corner=.046)
    fit.cylinder((0,.356,.658),(0,.488,.658),.103,STEEL,16,.086,.008)
    cap.bake(turret)
    fit.bake(turret)
    gun = Forms('Quickfire')
    for a,b,r,c in [(.413,.773,.068,IRON),(.488,.533,.08,EDGE),(.649,.718,.079,STEEL),
                    (.695,1.21,.044,STEEL),(.898,.962,.051,BRASS),(1.126,1.306,.068,IRON),
                    (1.276,1.317,.073,EDGE),(1.316,1.322,.045,DEEP)]:
        gun.cylinder((0,a,.658),(0,b,.658),r,c,14,bevel=.004)
    gun.bake(recoil)
    return root


def battery():
    root = group('Battery')
    intact = group('Emplacement',root)
    turret = group('Traverse',intact)
    wreck = group('Wreck',root)
    base = Forms('Concrete', 'Masonry')
    gear = Forms('Bearing')
    head = Forms('Cast armour','Enamel')
    metal = Forms('Mantlet')
    damaged = Forms('Broken concrete','Masonry')
    scrap = Forms('Wreckage')
    base.disc(0,0,0,.671,.112,'635c4b',12,.023)
    base.cylinder((0,0,.082),(0,0,.48),.622,'a8a08a',12,.51,.025)
    gear.disc(0,0,.461,.527,.064,IRON,24)
    gear.disc(0,0,.519,.496,.056,STEEL,24)
    gear.disc(0,0,.572,.423,.034,DEEP,24)
    damaged.disc(0,0,0,.63,.095,'554c40',12,.013)
    scrap.disc(0,0,.092,.42,.058,DEEP,18)
    for j in range(12):
        a=tau*(j+.5)/12
        x,y=cos(a),sin(a)
        base.box((x*.58,y*.58,.226),(.155,.276,.327),'857862',.014,rot=(0,-.213,a),corner=.025)
        gear.box((x*.533,y*.533,.486),(.025,.113,.043),BRASS if j%2==0 else EDGE,.004,rot=a)
        gear.disc(.447*x,.447*y,.574,.017,.017,EDGE,8)
        damaged.box((x*.507,y*.507,.111),(.234,.252,.195+.119*sin(a*4)),'83745f',.024,rot=(a*.2,.18,a))
        scrap.box((x*.324,y*.324,.159),(.297,.094,.05),IRON,.008,rot=(-a,.22,a+.2))
    scrap.cylinder((-.15,.029,.11),(.428,.254,.323),.095,'47382d',12,.069)
    head.armor((0,0,0),[(.599,.729,.723,.187,0,.61),(.672,.934,.865,.203,-.052,.91),
                         (.882,.787,.777,.222,-.027,1),(.944,.679,.636,.177,-.01,1.16)],'606b61')
    head.box((0,.373,.771),(.463,.24,.312),'444841',.052,corner=.079)
    for side in (-1,1):
        x=side*.168
        metal.box((x,-.193,.964),(.236,.115,.064),IRON,.013)
        for i in range(4):
            metal.box((x,-.226+i*.024,.999),(.195,.009,.008),EDGE)
        head.box((side*.394,-.037,.754),(.037,.234,.211),'d3a449',.009,rot=(0,-side*.32,0))
        metal.disc(side*.3,.139,.925,.053,.047,STEEL,12)
        metal.disc(side*.3,.139,.974,.038,.018,'f7be5e',12)
    metal.disc(0,.036,.934,.158,.047,IRON,16)
    metal.disc(0,.036,.981,.132,.034,'86795b',16)
    for a,b,r,c in [(.403,.61,.142,IRON),(.542,.623,.151,EDGE),(.608,1.112,.074,STEEL),
                    (.733,.789,.089,BRASS),(.985,1.162,.105,IRON),(1.134,1.172,.116,EDGE),
                    (1.172,1.177,.072,DEEP)]:
        metal.cylinder((0,a,.795),(0,b,.795),r,c,16,bevel=.006)
    for shape,parent in [(base,intact),(gear,intact),(head,turret),(metal,turret),(damaged,wreck),(scrap,wreck)]:
        shape.bake(parent)
    return root


def mine():
    root=group('Mine')
    body=Forms('Rim')
    for z,r,h,c in [(0,.225,.038,DEEP),(.035,.244,.043,'806035'),(.079,.23,.026,IRON),
                    (.105,.177,.021,'bc8038'),(.126,.143,.022,'51483b')]:
        body.disc(0,0,z,r,h,c,24)
    for j in range(8):
        a=tau*j/8
        body.box((cos(a)*.219,sin(a)*.219,.086),(.073,.051,.063),EDGE,.006,rot=a)
    body.bake(root)
    light=Forms('Primer','Signal')
    light.disc(0,0,.148,.073,.014,'ff7329')
    light.bake(root)
    return root


def supply():
    root=group('Supply')
    case=Forms('Case')
    case.box((0,0,.18),(.629,.49,.356),'595c53',.026,corner=.052)
    case.box((0,0,.378),(.646,.516,.079),'343838',.012,corner=.037)
    case.box((0,0,.42),(.56,.443,.017),'212931',.004)
    signal=Forms('Clasps','Signal')
    for s in (-1,1):
        case.box((s*.322,0,.227),(.035,.216,.166),DEEP,.007)
        case.box((s*.342,0,.269),(.026,.179,.042),EDGE,.007)
        signal.box((s*.217,0,.227),(.062,.527,.403),CREAM,.011)
        for t in (-1,1):
            case.box((s*.28,t*.222,.108),(.077,.073,.201),STEEL,.009)
            case.box((s*.217,t*.27,.312),(.079,.022,.094),IRON,.004)
            case.box((s*.217,t*.283,.324),(.057,.009,.046),BRASS,.002)
    case.bake(root)
    signal.bake(root)
    for kind in ('health','shield','speed','ammo','attackBoost','nuke'):
        mark=Forms('Mark_'+kind,'Signal')
        def stroke(x,y,w,h,a=0):
            mark.box((x,y,.443),(w,h,.018),CREAM,.003,rot=a)
        if kind=='health':
            stroke(0,0,.294,.085)
            stroke(0,0,.085,.294)
        elif kind=='shield':
            stroke(0,.135,.252,.042)
            for side in (-1,1):
                stroke(.113*side,.046,.043,.19)
                stroke(.062*side,-.082,.046,.168,-side*.92)
        elif kind=='speed':
            for y in [-.049,.075]:
                for side in [-1,1]:
                    stroke(.068*side,y,.163,.05,-side*.607)
        elif kind=='ammo':
            for x in [-.097,0,.097]:
                stroke(x,-.037,.063,.18)
                stroke(x,.077,.043,.063)
        elif kind=='attackBoost':
            stroke(0,0,.063,.31)
            for side in [-1,1]:
                stroke(.061*side,.079,.18,.057,-side*.831)
            stroke(0,-.135,.227,.042)
        else:
            mark.disc(0,0,.439,.041,.023,CREAM)
            for j in range(3):
                a=tau*j/3+.5236
                stroke(.105*cos(a),.105*sin(a),.078,.108,a)
        mark.bake(root)
    return root


if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    models=Path(os.environ.get('CROSSING_MODELS',HERE.parent/'Models'))
    models.mkdir(exist_ok=True,parents=True)
    for i,(name,make) in enumerate([('scout',scout),('battery',battery),('mine',mine),('supply',supply)]):
        item=make()
        export(item,name,models)
        item.location=(i*2,0,0)
    bpy.data.objects['Wreck'].location=(0,-1.8,0)
    for i,kind in enumerate(('health','shield','speed','ammo','attackBoost','nuke')):
        bpy.data.objects['Mark_'+kind].location=(0,i*.59,0)
    bpy.ops.wm.save_as_mainfile(filepath=str(models/'Field Equipment.blend'),compress=True)
