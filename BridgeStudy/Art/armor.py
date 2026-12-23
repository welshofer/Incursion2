"""Original Vanguard and Juggernaut models. Both face Blender +Y and articulate at the ring."""
from math import cos,sin,tau,pi,atan2
from mathutils import Matrix
from forms import Forms, group, tint

STEEL='525354'
IRON='353537'
EDGE='a19680'
DEEP='191e24'
RUBBER='232328'
CREAM='f9ecd0'

def undercarriage(hull,heavy):
    side=.505 if heavy else .443
    w=.293 if heavy else .235
    length=.762 if heavy else .677
    metal=Forms('Axles','Foundry')
    metal.box((0,0,.29),(2*side-.045,2*length+.23,.31),IRON,.041,corner=.11)
    for sign in (-1,1):
        x=side*sign
        belt=Forms('Port' if sign<0 else 'Starboard','Tracks')
        wheels=Forms('Wheels L' if sign<0 else 'Wheels R','Foundry')
        # Twin continuous bands with chamfered end runs and individually pinned road shoes.
        r=.191
        belt.box((x,0,.216),(w*.91,2*length,.357),DEEP,.021)
        for y in (-length,length):
            belt.cylinder((x-w*.46,y,.216),(x+w*.46,y,.216),r-.009,DEEP,22)
        total=4*length+tau*r
        for j in range(round(total/.077)):
            u=total*j/round(total/.077)
            if u<2*length:
                y,z,a=-length+u,.216+r,0
            elif u<2*length+pi*r:
                a=-(u-2*length)/r
                y,z=length-r*sin(a),.216+r*cos(a)
            elif u<4*length+pi*r:
                y,z,a=3*length+pi*r-u,.216-r,-pi
            else:
                a=-pi-(u-4*length-pi*r)/r
                y,z=-length-r*sin(a),.216+r*cos(a)
            belt.box((x,y,z),(w,.072,.032),IRON if j%3 else '43403b',rot=(a,0,0))
            belt.box((x,y-.018*sin(a),z+.018*cos(a)),(w*.89,.027,.012),'716552',rot=(a,0,0))
            belt.box((x+sign*w*.49,y,z),(.021,.033,.024),'857358')
        count=5 if heavy else 4
        for idx in range(count+2):
            end=idx in (0,count+1)
            y=(-length if idx==0 else length) if end else ((idx-.5)/count*2-1)*(length-.127)
            radius=.128 if end else .14 if heavy else .132
            z=.226 if end else .205
            for rad,dep,offset,color in [(radius,.024,.453,RUBBER),(radius*.86,.01,.539,'827765'),
                  (radius*.73,.01,.580,IRON),(radius*.53,.006,.615,STEEL),
                  (radius*.3,.013,.64,DEEP),(radius*.18,.009,.679,EDGE)]:
                start=x+sign*offset*w
                wheels.cylinder((start,y,z),(start+sign*dep,y,z),rad,color,14)
            for j in range(6):
                a=tau*j/6
                p=(x+sign*.632*w,y+radius*.592*sin(a),z+radius*.592*cos(a))
                wheels.box(p,(.01,.014,.014),DEEP)
        belt.bake(hull)
        wheels.bake(hull)
    metal.bake(hull)

def build_tank(heavy=False):
    root=group('Juggernaut' if heavy else 'Vanguard')
    hull=group('Hull',root)
    turret=group('Turret',root)
    gun=group('Recoil',turret)
    p='bf3925' if heavy else '2459b0'
    dark='802619' if heavy else '153366'
    light='e86437' if heavy else '568de2'
    undercarriage(hull,heavy)
    body=Forms('Glacis','Enamel')
    fittings=Forms('Fittings')
    stripe=Forms('Identification','Enamel')
    x=.51 if heavy else .443
    l=.994 if heavy else .887
    w=.83 if heavy else .72
    # Armoured tub sits inside the fenders. Ramp plate tapers toward the crew ring.
    body.armor((0,0,0),[(.186,w*.93,2*l-.11,.07,0,.36),(.31,w+ .04,2*l+.024,.055,.013,.70),
                  (.409,w+.05,2*l-.03,.04,0,1),(.566,w,2*l-.33,.047,-.112,1.05)],p)
    for s in (-1,1):
        body.box((s*x,-.02,.448),(.33 if heavy else .29,2*l-.037,.078),p,.013,corner=.045)
        fittings.box((s*(x+(.161 if heavy else .145)),-.012,.431),(.022,2*l-.095,.053),STEEL,.005)
        fittings.box((s*x,l-.159,.49),(.244,.203,.04),IRON,.008)
        for k in range(4):
            fittings.box((s*x,l-.232+.046*k,.512),(.232,.019,.015),STEEL,.003)
        if heavy:
            for i in range(4):
                y=(i-1.5)*.456
                body.box((s*.671,y,.309),(.076,.442,.354),tint(p,.85+i*.052),.018,corner=.022)
                fittings.box((s*.712,y,.466),(.016,.411,.025),'7b493b',.004)
                for sy in (-.15,.15):
                    fittings.box((s*.72,y+sy,.417),(.015,.033,.03),EDGE)
            for i in range(6):
                body.box((s*x,-.811+i*.259,.497),(.289,.24,.052),p,.011)
        else:
            for y in (-.48,.55):
                body.box((s*x,y,.487),(.267,.282,.065),dark,.01)
                body.box((s*x,y,.523),(.261,.274,.019),p,.006)
                fittings.box((s*x,y,.537),(.023,.284,.008),STEEL)
        # A steel rub strip and two rivets protect the front deck.
        fittings.bar((s*.322,l-.254,.555),(s*.322,l-.046,.430),.016,.017,EDGE)
        for u in (.213,.077):
            fittings.disc(s*.287,l-u,.417+(u-.016)*.6-.012,.014,.013,STEEL,6,0)
        # Towing lugs, headlights and bumpers.
        fittings.bar((s*.24,l+.011,.308),(s*.24,l+.032,.391),.066,.032,IRON,.004)
        fittings.cylinder((s*.315,l-.055,.414),(s*.315,l-.015,.414),.05,IRON,12,bevel=.004)
        stripe.cylinder((s*.315,l-.016,.414),(s*.315,l-.01,.414),.034,'fbe0a1',12)
        fittings.box((s*.216,-l+.133,.575),(.292,.232,.058),IRON,.009)
        for i in range(7):
            fittings.box((s*.216,-l+.044+i*.029,.607),(.273,.013,.02),STEEL,.002)
        fittings.box((s*x,-l+.123,.492),(.226,.235,.063),STEEL,.014)
        fittings.cylinder((s*x,-l+.062,.507),(s*x,-l-.106,.507),.069,IRON,10,bevel=.008)
        fittings.cylinder((s*x,-l-.108,.507),(s*x,-l-.116,.507),.051,DEEP,10)
        # Paired raised enamel chevron points at the actual nose even when aiming backwards.
        rot=-atan2(.157,.262)
        stripe.box((s*.115,l-.14,.4895),(.303,.081,.009),CREAM,.002,
                   rot=(Matrix.Rotation(rot,3,'X') @
                        Matrix.Rotation(-s*.559,3,'Z')))
        for y in [-.775,-.32,.32,.705]:
            fittings.disc(s*(x+.103),y,.486 if not heavy else .521,.013,.01,EDGE,6,0)
    # Ribbed fenders, steel cap strips and small emergency stowage.
    for s in (-1,1):
        outside=.664 if heavy else .579
        fittings.bar((s*outside,-l+.069,.489),(s*outside,l-.108,.489),.016,.015,'968266')
        for i in range(4):
            sign=1 if i%2 else -1
            yy=sign*(.176 if i<2 else .657)
            fittings.box((s*outside,yy,.462),(.029,.049,.061),'755e42',.005)
        for y in (-.407,-.262,-.158,.157,.31,.466):
            fittings.disc(s*(outside-.033),y,.521 if heavy else .482,.012,.014,'b2a184',6,0)
        if not heavy:
            for y in (-.371,-.575):
                fittings.box((s*x,y,.531),(.235,.016,.021),'706352',.003)
            fittings.box((s*.438,-.016,.489),(.223,.498,.036),dark,.006)
            body.box((s*.438,-.016,.509),(.197,.456,.028),p,.005)
            fittings.box((s*.511,-.016,.529),(.042,.109,.016),'806e4c',.003)
            fittings.box((s*.504,-.016,.539),(.024,.074,.009),IRON)
            for k in range(4):
                fittings.box((s*.545,-.162+.095*k,.536),(.009,.051,.014),EDGE)
        else:
            for k in range(3):
                y=-.458+.479*k
                fittings.box((s*.719,y,.272),(.014,.342,.009),'905237')
                fittings.box((s*.722,y,.188),(.013,.216,.044),'65271d',.003)
            fittings.box((s*.706,-.615,.297),(.019,.189,.066),CREAM,.004)
    fittings.disc(0,0,.56,.441,.041,DEEP,36)
    fittings.disc(0,0,.599,.412,.023,STEEL,36)
    for mesh in (body,fittings,stripe):
        mesh.bake(hull)
    # Lighter cast turret and the heavier, faceted slab-sided turret use different profiles.
    shell=Forms('Cast armour' if not heavy else 'Welded armour','Enamel')
    trim=Forms('Turret hardware')
    idents=Forms('Squadron','Enamel')
    if heavy:
        shell.armor((0,0,0),[(.613,.861,1.055,.123,-.061,.53),(.67,1.011,1.175,.137,-.045,.87),
              (.892,.969,1.091,.15,-.059,1.04),(.995,.791,.892,.087,-.098,1.2)],p)
        shell.box((0,-.635,.782),(.948,.242,.33),p,.025,corner=.066)
        shell.box((0,-.642,.963),(.886,.21,.043),dark,.01)
        for s in (-1,1):
            for i in range(3):
                y=.232-.251*i
                shell.box((s*.504,y,.796),(.107,.24,.288),p,.016,rot=(0,-s*.064,0))
                trim.box((s*.53,y,.941),(.045,.133,.019),EDGE,.004)
            trim.bar((s*.274,-.496,.99),(s*.274,.254,.99),.017,.017,IRON)
            for j in range(5):
                trim.disc(s*.36,-.402+.15*j,.988,.013,.018,EDGE,6,0)
        for i in range(3):
            shell.box((.005,-.617+.312*i,.993),(.39,.233,.059),p,.013)
        trim.box((-.208,-.05,1.009),(.225,.306,.051),dark,.015)
        shell.box((-.208,-.05,1.04),(.198,.265,.047),light,.011)
        idents.box((.114,.193,1.026),(.256,.063,.012),CREAM)
        z=.782
    else:
        for radius,base,h,col in [(.463,.61,.077,dark),(.448,.687,.031,light)]:
            shell.disc(0,0,base,radius,h,col,20,.013)
        shell.armor((0,0,0),[(.662,.937,.898,.235,-.015,.55),(.737,.934,.908,.234,-.017,.95),
                   (.921,.797,.751,.203,-.027,1.1),(.955,.686,.663,.19,-.029,1.28)],p)
        for s in (-1,1):
            idents.box((s*.431,.063,.828),(.011,.152,.071),CREAM,0,(0,-s*.36,0))
            trim.box((s*.437,-.161,.788),(.049,.085,.142),STEEL,.008,rot=(0,-s*.221,0))
            trim.bar((s*.331,-.097,.964),(s*.331,.089,.964),.019,.019,EDGE)
            for y in (-.097,.089):
                trim.disc(s*.331,y,.912,.009,.052,IRON,6,0)
        for hx,hy,r in [(-.167,-.12,.138),(.158,-.053,.149)]:
            trim.disc(hx,hy,.946,r+.013,.055,DEEP,18)
            shell.disc(hx,hy,1,r,.038,light,18,.008)
            trim.disc(hx,hy,1.035,r-.03,.014,STEEL,16)
            shell.disc(hx,hy,1.048,r-.05,.014,p,16)
            trim.box((hx,hy-.014,1.067),(.069,.024,.018),EDGE,.004)
        trim.disc(-.30,-.25,.917,.034,.09,IRON)
        trim.cylinder((-.30,-.25,1.006),(-.306,-.283,1.43),.007,'62574b',7,r2=.002)
        z=.785
    # Cast seams, a gun sight and two-piece hatch clasps read at the play camera.
    for s in (-1,1):
        if not heavy:
            trim.bar((s*.319,.193,.922),(s*.206,.308,.922),.016,.017,EDGE)
            for k in range(4):
                trim.disc(s*(.15+.036*k),.225-.026*k,.947,.012,.015,EDGE,7,0)
        else:
            trim.box((s*.318,-.672,.994),(.157,.021,.029),STEEL,.004)
            trim.box((s*.32,-.681,.78),(.05,.206,.084),IRON,.007)
    # Continuous seams and broken edge highlights follow the sloping turret stations.
    for width,depth,c,dy,height,col in ([(.986,1.104,.161,-.062,.888,IRON),
            (.812,.913,.098,-.095,.987,'ca7448')] if heavy else
            [(.923,.898,.236,-.019,.751,'1d3352'),(.81,.766,.206,-.026,.916,'8aa2ba')]):
        pts=[(u,v+dy,height) for u,v in Forms.profile(width,depth,c)]
        for j,a in enumerate(pts):
            trim.cylinder(pts[j-1],a,.008,col,6)
    for s in (-1,1):
        if not heavy:
            trim.bar((s*.103,.282,.95),(s*.103,.325,.902),.023,.028,IRON)
            trim.box((s*.383,-.049,.932),(.05,.149,.017),'193153',.003,rot=(0,s*.423,0))
            trim.bar((s*.466,-.06,.741),(s*.407,-.06,.922),.011,.014,STEEL)
            for y in (-.189,.144):
                trim.disc(s*.311,y,.936,.015,.016,EDGE,6)
            trim.disc(s*.148,.172,.954,.034,.024,IRON,10)
            trim.disc(s*.148,.172,.977,.024,.009,EDGE,10)
        else:
            trim.box((s*.347,-.492,1.004),(.069,.121,.028),'702d23',.004)
            trim.box((s*.347,-.492,1.021),(.046,.072,.017),'b35836',.003)
            for k in range(6):
                trim.box((s*.279,-.33+.044*k,1.004),(.089,.018,.017),'7a3928',.004)
            trim.box((s*.311,.288,.973),(.144,.038,.058),IRON,.007)
            trim.box((s*.311,.292,1.001),(.119,.021,.018),EDGE,.003)
    # Guns slide in their mantlets. Distance from pivot to bore end is available to the renderer.
    for a,b,r,c in [(.305,.51,.171,dark),(.484,.552,.158,p),(.55,.645,.115,STEEL),(.638,.68,.12,IRON)]:
        trim.cylinder((0,a,z),(0,b,z),r,c,16,bevel=.007)
    steel=Forms('Barrel')
    bore=Forms('Bore','Tracks')
    r=.086 if heavy else .067
    end=1.511 if heavy else 1.65
    steel.cylinder((0,.512,z),(0,end-.073,z),r*1.24,'696865',18,r2=r*.87,bevel=.007,smooth=True)
    for y,d,radius,c in [(.67,.084,r*1.275,IRON),(.753,.024,r*1.25,EDGE),
                            (end-.335,.183,r*.993,IRON if heavy else CREAM)]:
        steel.cylinder((0,y,z),(0,y+d,z),radius,c,18,bevel=.004)
    if heavy:
        steel.box((0,end-.148,z),(.212,.298,.201),'665846',.019,corner=.011)
        for s in (-1,1):
            for i in range(3):
                bore.box((s*.107,end-.238+i*.081,z),(.009,.048,.115),DEEP,.003)
            bore.box((s*.04,end-.101,z+.101),(.047,.068,.005),DEEP)
    else:
        steel.cylinder((0,end-.163,z),(0,end,z),r*1.14,IRON,18,bevel=.009)
        steel.cylinder((0,end-.179,z),(0,end-.157,z),r*1.13,EDGE,18,bevel=.002)
    for y in (.794,end-.369):
        steel.cylinder((0,y,z),(0,y+.021,z),r*1.21,STEEL,18,bevel=.004)
    bore.cylinder((0,end,z),(0,end+.003,z),r*.775,'110f0d',16)
    for mesh in (shell,trim,idents):
        mesh.bake(turret)
    for mesh in (steel,bore):
        mesh.bake(gun)
    return root
