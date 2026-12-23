"""One autumn ford. The layout file also defines the playable cells in the Swift host."""
import json
from math import sin,cos,pi,tau,sqrt,atan2,exp
from pathlib import Path
from random import Random
from mathutils import Vector,Matrix
import bpy
from forms import Forms,group,material,tint

LAYOUT=json.loads(Path(__file__).with_name('layout.json').read_text())
rng=Random(2786)
U=rng.uniform
pick=rng.choice
rock_tones=['857964','736855','988c76','6c675a','706044','878174','a69376']
brick_tones=['837461','756854','756857','8c795e','9b876b','a58f76','978575','846d53']

def oval(mesh,x,y,z,w,d,h,col,n=7,angle=0):
    # Weathered edges, flat facets and darker undersides.
    outline=[(cos(i*tau/n)*w*U(.83,1.1),sin(i*tau/n)*d*U(.83,1.1)) for i in range(n)]
    dx,dy=U(-.28,.28)*w,U(-.28,.28)*d
    mesh.stack([([(u*f+dx*k,v*f+dy*k,h*(e+U(-.113,.113))) for u,v in outline],gain)
        for f,k,e,gain in [(.79,0,-.66,.34),(1,0,-.04,.69),(.78,.5,.65,.98),(.42,1,.92,1.24)]],
        col,(x,y,z),angle)

def bridge(parent):
    steel=Forms('Girders','Foundry')
    deck=Forms('Riveted spans','Deck')
    edge=Forms('Parapets','Masonry')
    paint=Forms('Hazard stripes','Ochre')
    steel.box((0,0,-.101),(5.17,4.02,.18),'38332c',.009)
    for j in range(-2,3):
        steel.box((j,0,-.214),(.142,4.04,.265),'494236',.012)
    for s in (-1,1):
        steel.box((0,s*2,-.183),(5.1,.105,.262),'544d46',.01)
        for z in (-.29,-.069):
            steel.box((0,s*2,z),(5.19,.165,.047),'81705c',.006)
        for i in range(11):
            x=(i-5)*.495
            steel.box((x,s*2.068,-.182),(.065,.048,.21),'685542',.006)
            steel.cylinder((x,s*2.094,-.184),(x,s*2.109,-.184),.018,'b3a285',6)
        edge.box((0,s*1.972,.066),(5.25,.139,.135),'998265',.013)
        steel.box((0,s*1.893,.015),(5.26,.034,.05),'7c6b57',.003)
        for i in range(7):
            edge.box(((i-3)*.751,s*1.972,.143),(.746,.161,.039),pick(brick_tones[3:]),.007)
        for x in (-1.68,-.795,.795,1.68):
            edge.box((x,s*1.872,-.46),(.281,.312,.578),'746653',.012,corner=.041)
            edge.box((x,s*1.872,-.325),(.36,.368,.12),'98866d',.01)
    for i in range(5):
        for j in range(6):
            x,y=(i-2)*1.04,(j-2.5)*.627
            col=pick(['897865','897c6a','95846d','8e7c67','927e6a'])
            deck.box((x,y,-.008),(1.032,.619,.04),col,.005)
            if j in (0,5) or i in (0,4):
                for a in (-1,1):
                    for b in (-1,1):
                        u,v=x+a*.46,y+b*.251
                        steel.disc(u,v,.011,.034,.007,'4e4233',9,0)
                        steel.disc(u,v,.017,.023,.01,'af9e84',6,.002)
    for s in (-1,1):
        for t in (-1,1):
            for i in range(3):
                # Worn bridge approach bars turn toward the wheel lanes.
                for j in range(11):
                    x0=1.913+.053*j
                    x1=x0+.054
                    y0=.719+i*.352+.294*j/11
                    y1=y0+.294/11
                    h=.153*U(.83,1.08)
                    pts=[(s*x,t*y,.0145) for x,y in
                       [(x0,y0),(x1,y1),(x1,y1+h),(x0,y0+h)]]
                    paint.poly(pts if s*t==1 else pts[::-1],tint('e6ac3e',U(.88,1.06)))
    for f in (steel,edge,deck,paint):
        f.bake(parent)

def wake(mesh,x,y,r):
    """Vertices carry cross-stream distance and direction for the foam shader."""
    sectors=23
    lo=[]
    hi=[]
    for i in range(sectors):
        a=tau*i/sectors
        direction=.5+.5*sin(a)
        dr=(1+.11*cos(a*3+11*x)+.09*sin(7*a+5*y))
        for layer,k,f in ((lo,0.,.65),(hi,1.,2.01)):
            pos=(x+cos(a)*r*f*dr,y+sin(a)*r*f*dr*(1+.41*(1.-direction)),-.471)
            layer.extend(mesh.ring([pos],(k,direction,.72)))
    for i in range(sectors):
        mesh.f.append([lo[i-1],hi[i-1],hi[i],lo[i]])

def quay(parent):
    walls=Forms('Canal limestone','Masonry')
    rocks=Forms('Water stones','Waterline')
    foam=Forms("Slipstreams","Spray")
    bed=Forms('Banks','Soil')
    river=Forms('Running water','River')
    river.poly([(-2.12,-24,-.474),(2.12,-24,-.474),(2.12,24,-.474),(-2.12,24,-.474)],'1e6663')
    bed.poly([(-2.2,-24,-.812),(2.2,-24,-.812),(2.2,24,-.812),(-2.2,24,-.812)],'6e664a')
    for s in (-1,1):
        bed.box((s*14.047,0,-.61),(24.094,48,1.215),'b4a677')
        for t in (-1,1):
            # Battered retaining wall, cap stones and occasional mossy gaps.
            walls.box((s*1.949,t*12,-.37),(.237,20,.763),'473f31')
            for course in range(3):
                y=2.05
                while y<21.97:
                    length=U(.35,.761)
                    x=1.949+U(-.008,.008)
                    z=-.58+.247*course
                    walls.box((s*x,t*(y+length*.5),z),(.28,length-.009,.242),
                        tint(pick(brick_tones),(.44,.75,.98)[course]),.013,
                        (0,U(-.016,.016),U(-.018,.018)),corner=.036)
                    y+=length
            y=2.045
            while y<22:
                length=U(.358,.595)
                walls.box((s*1.95,t*(y+length*.5),.081+U(-.006,.006)),(.285,length-.008,.12),
                    tint(pick(brick_tones),1.18),.012,rot=(U(-.021,.021),0,U(-.013,.013)),corner=.026)
                y+=length
            walls.box((s*1.959,t*2.18,.075),(.321,.317,.297),'9e8866',.02,corner=.036)
            for k in range(22):
                y=t*U(1.85,15)
                x=s*U(1.3,1.88)
                for j in range(rng.randint(2,6)):
                    r=U(.041,.21)*(1 if not j else .64)
                    px,py=x+U(-.177,.177),y+U(-.32,.32)
                    oval(rocks,px,py,-.497,r,r*U(.56,1.293),
                         r*U(.421,1.12),tint(pick(rock_tones),1.11),7,U(0,tau))
                    if r>.095 and abs(px)<1.77:
                        wake(foam,px,py,r)
            for k in range(7):
                x,y=s*U(.53,1.387),t*U(2.2,13)
                r=U(.087,.244)
                oval(rocks,x,y,-.524,r*.86,r,r*.88,tint(pick(rock_tones),1.27),8,U(0,tau))
                wake(foam,x,y,r*.924)
    for f in (walls,rocks,bed,river,foam):
        f.bake(parent)

def crate(parent):
    wood=Forms('Packing timber','Wood')
    iron=Forms('Bindings','Foundry')
    wood.box((0,0,.376),(.85,.85,.732),'3f2a1c',.008)
    for i in range(7):
        v=.118*(i-3)
        shade=tint('a16735',U(.83,1.18))
        wood.box((0,v,.749),(.817,.115,.039),shade,.004)
        for s in (-1,1):
            wood.box((s*.429,v,.371),(.026,.115,.65),shade,.004)
            wood.box((v,s*.429,.371),(.115,.026,.65),shade,.004)
    for s in (-1,1):
        for t in (-1,1):
            wood.box((s*.418,t*.418,.406),(.086,.086,.793),'8b5931',.006)
            for z in (.106,.753):
                iron.box((s*.419,t*.419,z),(.102,.102,.114),'4a4238',.006)
                iron.disc(s*.419,t*.419,z+.057,.022,.012,'b8ab91',8,0)
            for z in (.088,.73):
                wood.box((s*.429,0,z),(.066,.811,.086),'ac7543',.007)
                wood.box((0,t*.429,z),(.811,.066,.086),'ac7543',.007)
        wood.bar((s*.45,-.355,.144),(s*.45,.355,.681),.035,.062,'956133',.004)
        wood.bar((-.355,s*.45,.144),(.355,s*.45,.681),.035,.062,'956133',.004)
        wood.bar((s*.35,-.35,.784),(-s*.35,.35,.784),.086,.026,'c19159',.005)
        iron.box((s*.389,0,.782),(.019,.765,.025),'493624',.003)
        iron.box((0,s*.389,.782),(.765,.019,.025),'493624',.003)
        wood.box((s*.343,0,.796),(.042,.69,.041),'bd8c50',.004)
        wood.box((0,s*.343,.796),(.69,.042,.041),'b98752',.004)
        for t in (-1,1):
            wood.box((s*.349,t*.428,.414),(.041,.05,.624),'996537',.005)
            iron.box((s*.416,t*.458,.398),(.027,.021,.728),'463729',.003)
            iron.box((s*.458,t*.416,.398),(.021,.027,.728),'463729',.003)
    wood.bake(parent)
    iron.bake(parent)

def bale(parent):
    hay=Forms('Bales','Straw')
    cords=Forms('Twine','Wood')
    for j in range(2):
        for i in range(3):
            x,z=(i-1)*.279,.152+.306*j
            col=tint(pick(['d1ac66','cab177','d7b573','e6c78c']),U(.88,1.07))
            hay.box((x,0,z),(.282,.887,.311),col,.037,corner=.05)
            for k in range(11):
                dx=U(-.109,.109)
                hay.box((x+dx,0,z+.154),(.021,U(.793,.928),U(.013,.044)),tint(col,U(.62,1.36)))
                for s in (-1,1):
                    hay.box((x+dx,s*.44,z+U(-.081,.081)),(.039,.025,.079),tint(col,U(.59,1.25)))
                    if i!=1:
                        hay.box((x+(i-1)*.138,0,z+dx),(.021,U(.73,.886),.029),tint(col,U(.68,1.11)))
            for s in (-1,1):
                cords.box((x,s*.235,z),(.297,.018,.349),'775436',.005,corner=.012)
    hay.bake(parent)
    cords.bake(parent)

def wall(parent,cell,occupied):
    block=Forms('Fieldstone','Masonry')
    x,y=cell
    horizontal=any((x+s,y) in occupied for s in (-1,1))
    vertical=any((x,y+s) in occupied for s in (-1,1))
    if not any([horizontal,vertical]):
        horizontal=True
    for i in range(3):
        z=.091+i*.186
        for vertical_run in (False,True):
            if not (vertical if vertical_run else horizontal):
                continue
            for j in (0,1):
                if vertical_run and horizontal and ((x,y+(2*j-1)) not in occupied):
                    continue
                v=(2*j-1)*.25
                if i==2 and rng.random()<.21:
                    continue
                block.box((U(-.017,.017) if vertical_run else v,v if vertical_run else U(-.017,.017),z+U(-.009,.009)),
                          (.481,.416,.199),tint(pick(brick_tones),1.13 if i==2 else .87),
                          U(.018,.041),rot=(U(-.062,.062),U(-.05,.05),U(-.061,.061)+vertical_run*pi/2),corner=U(.034,.081))
                # Chips and shards break up the straight top edge without changing collision.
                if i>=1:
                    for k in range(5):
                        dx,dy=(U(-.179,.179),U(-.143,.145))
                        sx,sy=(v+dx,dy) if not vertical_run else (dy,v+dx)
                        r=U(.019,.062)
                        oval(block,sx,sy,z+.091,r,r*.851,r*.563,pick(brick_tones),5,U(0,tau))
    for k in range(9):
        r=U(.04,.096)
        oval(block,U(-.49,.49),U(-.47,.471),.018,r,r*.781,r*.733,pick(brick_tones),5,U(0,tau))
    block.bake(parent)

def cover(parent):
    occupied={tuple(q) for q in LAYOUT['stone']}
    for kind in ('crates','straw','stone'):
        for x,y in LAYOUT[kind]:
            tile=(32+x)+(32+y)*64
            obj=group('Cover_'+str(tile),parent,(x+.5,y+.5,0),0 if kind=='stone' else U(-.073,.073))
            if kind=='crates':
                crate(obj)
            elif kind=='straw':
                bale(obj)
            else:
                wall(obj,(x,y),occupied)

def leaf_spray(mesh,center,size,base,count=140):
    x,y,z=center
    w,d,h=size
    for i in range(count):
        dz=U(-.913,.997)
        angle=U(0,tau)
        f=sqrt(1-dz*dz)*U(.77,1.21)
        p=Vector((x+cos(angle)*f*w,y+sin(angle)*f*d,z+h*dz))
        # Two oblique triangles sharing a midrib, coloured by distance above the crown.
        n=Vector((cos(angle)*.58,sin(angle)*.58,U(.28,1.04)+dz*.26)).normalized()
        a=Vector((sin(angle),-cos(angle),U(-.56,.56))).normalized()
        b=n.cross(a).normalized()
        r=U(.026,.071)*(w+.45)
        q=p-a*r
        t=p+a*r
        l=p-b*r*.50-n*.013
        v=p+b*r*.542-n*.009
        sun=max(0.,.48*dz-.59*cos(angle)+.12*sin(angle))
        pigment=tint(base,U(.418,1.287)*(.65+dz*.37+sun*.91))
        if i%11==0 or (sun>.547 and i%4==0):
            pigment=tint("edb932",U(.41,1.56)*(.439+sun*.951))
        mesh.poly([q,l,t],pigment)
        mesh.poly([q,t,v],tint(pigment,1.13))

def tree(wood,leaves,x,y,scale,seed):
    # Oak silhouettes are a loose canopy on actual branching trunks.
    col=pick(['777314','70721b','595d16','647121','787c23','918324','747615','978622'])
    if seed%4==1:
        col='a48c23'
    s=scale
    foot=Vector((x,y,-.026))
    mid=foot+Vector((U(-.109,.109)*s,U(-.104,.104)*s,s*.665))
    top=mid+Vector((s*U(-.132,.132),s*U(-.097,.107),s*.61))
    wood.cylinder(foot,mid,.103*s,'46321e',10,r2=.061*s)
    wood.cylinder(mid,top,.068*s,'61442b',9,r2=.037*s)
    for i in range(7):
        a=tau*i/7+U(-.263,.263)
        root=foot+Vector((cos(a)*(.204+.052*sin(3*a))*s,sin(a)*.22*s,.031))
        knee=foot.lerp(mid,.163)+Vector((cos(a)*.095*s,sin(a)*.097*s,0))
        wood.cylinder(root,knee,.019*s,'64492c',6,r2=.048*s)
        wood.cylinder(knee,foot.lerp(mid,.64),.051*s,'624529',6,r2=.074*s)
        start=mid.lerp(top,U(-.24,.66))
        elbow=start+Vector((cos(a)*s*.269,sin(a)*s*.269,s*.31))
        end=elbow+Vector((cos(a)*s*.231,sin(a)*s*.231,s*U(.19,.43)))
        wood.cylinder(start,elbow,.051*s,'493726',7,r2=.033*s)
        wood.cylinder(elbow,end,.035*s,'5a3d23',7,r2=.018*s)
        for j in (-1,1):
            wood.cylinder(elbow,end+Vector((j*sin(a)*.246,j*cos(a)*.246,.083)),.018*s,'4a3822',5,r2=.006)
        size=U(.318,.477)*s
        green=tint(col,U(.81,1.33))
        for j in (-1,1):
            twig=end+Vector((.214*s*sin(a)*j,.236*s*cos(a)*j,s*U(-.126,.19)))
            wood.cylinder(end,twig,.014*s,'655032',5,r2=.005)
            small=U(.47,.812)*size
            oval(leaves,*twig,.69*small,.69*small,.51*small,tint(green,.24),7,a)
            leaf_spray(leaves,twig,(small,small*.89,small*.79),tint(green,U(.85,1.28)),104)
        leaf_spray(leaves,end,(size,size*.934,size*.822),green,117)
    top.z+=s*.51
    oval(leaves,*top,s*.31,s*.32,s*.231,tint(col,.39),9,.3)
    leaf_spray(leaves,top,(.555*s,.543*s,.409*s),tint(col,1.04),431)

def tuft(mesh,x,y,h,z=.0,n=8,reeds=False):
    for i in range(n):
        a=U(0,tau)
        rad=U(.014,.13) if reeds else U(.01,.09)
        p=Vector((x+rad*cos(a),y+rad*sin(a),z))
        d=Vector((-sin(a),cos(a),0))*U(.006,.018)
        side=Vector((cos(a),sin(a),0))*h*U(.086,.373)
        height=Vector((0,0,h*U(.44,1.15)))
        a0=p-d
        a1=p+d
        b=p+height*.68+side*.403
        top=p+height+side
        col=pick(['a8a245','9e902b','8b802e','929a3d','7c7e21','c8ad56','746723'])
        lower=mesh.ring([a0,a1],tint(col,.34))
        upper=mesh.ring([b-d*.65,b+d*.65],tint(col,.85))
        tip=mesh.ring([top],tint(col,1.49))
        mesh.f.append([lower[0],lower[1],upper[1],upper[0]])
        mesh.f.append([upper[0],upper[1],tip[0]])

def blossom(mesh,x,y):
    h=U(.076,.17)
    r=U(.014,.033)
    col=pick(['efc144','f8e490','e6af29','e7ab36','edd4a3','f8edd8'])
    mesh.poly([(x-r*.241,y,.01),(x+r*.241,y,.01),(x,y,h)],'878636')
    for j in range(4):
        a=j*pi*.5
        mesh.poly([(x,y,h),(x+r*cos(a),y+r*sin(a),h+r*.67),
                   (x+r*cos(a+1.21),y+r*sin(a+1.21),h+r*.73)],col)

def bank_road(x,y):
    # Slightly staggered side roads, clear of the stacks of supplies.
    return abs((x + 4.74) if x<0 else (x - (5.63 if y<0 else 9.41))) - 1.32

def distance(x,y):
    return min(abs(y)-1.975,bank_road(x,y))

def garden(parent):
    meadow=Forms('Wild barley','Meadow')
    flowers=Forms('Buttercups','Meadow')
    trees=Forms('Branchwork','Wood')
    leaves=Forms('Canopies','Leaf')
    stones=Forms('Granite','Boulder')
    scree=Forms('Shingle','Masonry')
    reeds=Forms('Rushes','Meadow')
    fallen=Forms('Leaf litter','Meadow')
    rng.seed(357)
    for i,(x,y) in enumerate(LAYOUT['oak']):
        tree(trees,leaves,x+.5,y+.5,U(.841,1.19),i)
        for j in range(55):
            a=U(0,tau)
            r=U(.34,1.69)
            px,py=x+.5+cos(a)*r,y+.5+sin(a)*r
            if abs(px)<2.12:
                continue
            size=U(.013,.048)
            fallen.poly([(px+size*cos(a+k*pi/2),py+size*.63*sin(a+k*pi/2),.008+U(.001,.009))
                     for k in range(4)],pick(['7e6324','b17b28','ab731e','c1983c','a88538']))
    rng.seed(5834)
    for s in (-1,1):
        for i in range(51):
            x,y=s*U(2.18,13.91),U(-10.7,10.7)
            if distance(x,y)<.035:
                continue
            for j in range(rng.randint(2,7)):
                r=U(.041,.204)
                oval(scree,x+U(-.34,.34),y+U(-.23,.23),-.016,r,r*.73,.58*r,pick(rock_tones),6,U(0,tau))
        for k in range(395):
            x,y=s*U(2.141,14),U(-11,11)
            if distance(x,y)<-.137:
                continue
            for j in range(5):
                px,py=x+U(-.381,.381),y+U(-.35,.35)
                if abs(px)<2.11:
                    continue
                tuft(meadow,px,py,U(.059,.209),n=rng.randint(5,10))
                if k%2==0:
                    for _ in range(3):
                        blossom(flowers,px+U(-.096,.096),py+U(-.09,.09))
        for t in (-1,1):
            for j in range(12):
                y=t*U(2.159,11.92)
                for k in range(4):
                    tuft(reeds,s*U(1.434,1.76),y+U(-.178,.178),U(.389,.93),-.539,17,True)
            # The stone escarpment marks the playable boundary.
            for i in range(31):
                x,y=(s*U(14.31,14.82),t*U(0,11.21)) if i<15 else (s*U(2.24,14.31),t*U(11.33,11.81))
                oval(stones,x,y,0,U(.51,.92),U(.63,.92),U(.68,1.62),pick(rock_tones),8,U(0,tau))
            for j in range(11):
                x,y=s*(2.51+1.086*j),t*11.58
                oval(stones,x,y,0,.802,.612,U(.79,1.53),pick(rock_tones),9,U(0,tau))
                x,y=s*14.59,t*(.51+1.04*j)
                oval(stones,x,y,0,.791,.902,U(.79,1.42),pick(rock_tones),9,U(0,tau))
    for f in (meadow,flowers,trees,leaves,stones,scree,reeds,fallen):
        f.bake(parent)

def wear(parent):
    gravel=Forms('Road grit','Masonry')
    fissure=Forms('Frost cracks','Tar')
    rut=Forms('Churned earth','Ruts')
    # Curved tracks lead to the opening tableau.
    def lane(t):
        return (-4.49-6.51*t, -.474-.35*sin(t*3.5)+.55*t+2.589*t**3)
    for s in (-1,1):
        for i in range(74):
            t=i/74
            x,y=lane(t)
            dx,dy=lane(t+.01)
            a=atan2(dy-y,dx-x)
            x+=s*.443*sin(a)
            y-=s*.443*cos(a)
            for j in (-1,1):
                if i>62 and rng.random()<.5:
                    continue
                v=U(.031,.069)
                rut.box((x+j*.056*sin(a),y-j*.056*cos(a),.001),(.057,.104,.004),
                        tint('5c482f',U(.88,1.53)),rot=a+j*.17)
            if rng.random()<.55:
                rut.box((x,y,.001),(.061,.028,.005),'665039',rot=a)
    for s in (-1,1):
        for i in range(1540):
            y=U(-10.88,10.88)
            x=U(2.277,13.91)*s
            d=distance(x,y)
            if d<-.4 or (d>.612 and i%3==0):
                continue
            r=U(.011,.057)
            gravel.poly([(x+r*cos(k*1.256),y+r*.79*sin(k*1.256),U(.003,.012)) for k in range(5)],
                tint(pick(rock_tones),U(.91,1.49)))
        for i in range(89):
            x,y=U(2.729,13.99)*s,U(-10,10)
            if distance(x,y)>0:
                continue
            a=U(0,tau)
            w=U(.004,.015)
            for j in range(rng.randint(8,29)):
                a+=U(-.697,.697)
                b,c=x+cos(a)*U(.044,.189),y+sin(a)*U(.039,.141)
                if abs(b)<2.61 or distance(b,c)>.114:
                    break
                u,v=w*sin(a),-w*cos(a)
                fissure.poly([(x-u,y-v,.002),(x+u,y+v,.002),(b+u,c+v,.002),(b-u,c-v,.002)],pick(['564331','4e4535','604d3b']))
                x,y=b,c
                w*=.957
    for f in (gravel,fissure,rut):
        f.bake(parent)

def valley():
    root=group('Crossing')
    quay(root)
    bridge(root)
    cover(root)
    garden(root)
    wear(root)
    return root
