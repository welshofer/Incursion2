"""Architecture for the valley and quarry. The collision footprint is 2 x 2 tiles."""
from math import pi, tau, sin, cos
from mathutils import Vector
from forms import Forms, group, tint
from valley import pick, U, rng, brick_tones

def foundation(mesh):
    mesh.box((0,0,.045),(1.937,1.932,.154),'7d6c5b',.032,corner=.067)
    for k in (-1,1):
        for j in range(5):
            for side in range(2):
                v = [k*.871,(j-2)*.386,.124+U(-.006,.006)]
                if side: v[0],v[1] = v[1],v[0]
                mesh.box(v,(.218,.379,.253),pick(brick_tones),.018,side*pi/2,corner=.032)

def door(wood,x,y,z,width,height,rot=False):
    def pos(u,v,h): return (x+v,y+u,z+h) if rot else (x+u,y-v,z+h)
    yaw = pi/2 if rot else 0
    wood.box(pos(0,0,height*.5),(width,.077,height),'281f18',.004,yaw)
    for n in range(7):
        wood.box(pos((n-3)*width/8,.041,height*.508),(width*.119,.046,height*.94),tint('936037',U(.756,1.16)),.004,yaw)
    for s in [-1,1]:
        wood.box(pos(s*width*.491,.054,height*.503),(.054,.069,height*1.06),'c69e6b',.008,yaw)
        wood.bar(pos(-width*.412,.088,height*(.5+.412*s)),pos(width*.412,.088,height*(.5-.412*s)),
                 .056,.045,'c9aa7c',.006)
        wood.box(pos(0,.061,height*(.5+.49*s)),(width+.1,.081,.079),'ddb179',.007,yaw)
    wood.box(pos(width*.277,.129,.422*height),(.039,.057,.104),'45413b',.004,yaw)

def mill(parent):
    brick = Forms('Whitewashed brick','Masonry')
    wood = Forms('Mill house','Wood')
    metal = Forms('Copper spire','Foundry')
    foundation(brick)
    brick.cylinder((0,0,.116),(0,0,2.41),.881,'8d7e62',22,r2=.599)
    for i in range(16):
        r = .873-i*.018
        z = .231+.141*i
        for j in range(18):
            a = tau*(j+.5*(i%2))/18
            col = pick(['cabc9c','bcab84','d2bc93','d1bb9d','cbb799','e5c994'])
            brick.box((r*cos(a),r*sin(a),z),(.086,.343*r,.142),tint(col,.84 if i<3 else 1),
                      .009,a)
    for z,r in ((.27,.963),(1.26,.842),(2.37,.71)):
        brick.disc(0,0,z,r,.082,'ae966a',18,.009)
    for a in (0,pi/2,pi,3*pi/2):
        for z, r in [(1.713,.742),(.775,.848)]:
            wood.box((cos(a)*r,sin(a)*r,z),(.038,.244,.358),'30291e',.006,a)
            wood.box((cos(a)*(r+.023),sin(a)*(r+.023),z),(.026,.029,.345),'edce92',.003,a)
            for side in (-1,1):
                wood.box((cos(a)*(r+.017),sin(a)*(r+.017),z+side*.187),(.139,.311,.052),'a77848',.006,a)
    door(wood,0,-.867,.123,.583,.915)
    for i in range(6):
        r = .911-.142*i
        z = 2.431+.128*i
        metal.cylinder((0,0,z),(0,0,z+.152),r,tint('6c4230',U(.94,1.33)),18,r2=r-.154)
        metal.disc(0,0,z,r+.011,.029,'a76541',18,0)
    metal.disc(0,0,3.16,.081,.231,'644936',10)
    metal.cylinder((0,-.537,2.51),(0,-1.114,2.51),.173,'503326',16,bevel=.016)
    hub = group('Windshaft',parent,(0,-1.08,2.51))
    sails = Forms('Canvas sails','Canvas')
    for i in range(4):
        angle = pi*.174 + i*pi/2
        def near(u,v,w):
            return (u*cos(angle)-v*sin(angle),w,u*sin(angle)+v*cos(angle))
        sails.bar(near(-.094,0,0),near(1.568,0,0),.081,.092,'774522',.008)
        for v in [-.37, .0]:
            sails.bar(near(.416,v,.023),near(1.551,v,.023),.037,.061,'744623',.004)
        for k in range(8):
            a = .426+.159*k
            if k < 7:
                col = pick(['daca9e','ebd19d','d9c191','e6c789'])
                if k==6: col = '9d4d30'
                sails.poly([near(a,-.342,.027),near(a+.156,-.342,.027),near(a+.156,0,.023),near(a,0,.023)],col)
            sails.bar(near(a,-.413,-.007),near(a,.041,-.007),.026,.03,'956738',.002)
    sails.cylinder((0,.067,0),(0,-.128,0),.16,'76532d',12,bevel=.011)
    sails.cylinder((0,-.123,0),(0,-.188,0),.092,'b5a477',8,bevel=.009)
    sails.bake(hub)
    for f in (brick,wood,metal): f.bake(parent)

def barn(parent):
    foot = Forms('Stone sill','Masonry')
    wood = Forms('Painted clapboard','Wood')
    roof = Forms('Galvanised ridges','Foundry')
    foundation(foot)
    wood.box((0,0,.722),(1.732,1.796,1.124),'502d21')
    for s in (-1,1):
        for i in range(17):
            u = .104*(i-8)
            h = 1.1+.643*(1-abs(u)/.91)
            col = pick(['a9452b','9a3a27','bd5734','a4442a','b15030'])
            wood.box((u,s*.902,h*.5+.212),(.1,.064,h),col,.005)
            wood.box((s*.862,u,.756),(.06,.101,1.07),col,.005)
        for t in (-1,1):
            wood.box((s*.874,t*.901,.741),(.071,.081,1.151),'d5ae83',.009)
        roof.box((s*.51,0,1.632),(1.269,2.117,.098),'515557',.009,(0,s*.613,0))
        for k in range(20):
            y = (k-9.5)*.108
            roof.bar((s*.049,y,2.033),(s*1.051,y,1.331),.035,.023,tint('838184',U(.68,1.12)),.004)
        for y in (-1.042,1.042):
            wood.bar((0,y,1.991),(s*1.054,y,1.261),.104,.072,'d5bb88',.006)
        wood.box((0,s*.949,1.287),(1.871,.07,.067),'cfaf81',.008)
    roof.box((0,0,2.031),(.114,2.161,.077),'967252',.012)
    for k in (-1,1): door(wood,k*.358,-.947,.102,.682,1.132)
    door(wood,0,-.938,1.393,.389,.336)
    for k in (-1,1):
        wood.box((.913,k*.474,.825),(.059,.528,.413),'392c1b',.006)
        for i in range(4):
            wood.box((.95,k*.474+.169*(i-1.5),.825),(.036,.024,.386),'ecc98b',.004)
        for i in (-1,0,1): wood.box((.952,k*.474,.825+.191*i),(.047,.551,.03),'dbb381',.004)
    for f in (foot,wood,roof): f.bake(parent)

def scaffold(wood,metal,height,top):
    for s in (-1,1):
        for t in (-1,1):
            x,y = s*.765,t*.765
            wood.bar((x,y,.104),(s*top,t*top,height),.154,.154,'815532',.012)
            metal.box((x,y,.291),(.182,.184,.16),'44433d',.008)
            for n in [0,1]:
                def point(k,side,flip):
                    r = .765+(top-.765)*k
                    pos = [side*r,s*(r+.07),.292+(height-.376)*k]
                    if flip: pos[0],pos[1]=pos[1],pos[0]
                    return pos
                for flip in [True,False]:
                    wood.bar(point(.5*n,t,flip),point(.5*(n+1),-t,flip),.085,.072,'ab7644',.008)
                    if t==1: wood.bar(point(.5*n,t,flip),point(.5*n,-t,flip),.088,.095,'98683e',.006)
    for i in range(14):
        wood.box((0,(i-6.5)*.137,height),(1.937,.133,.114),tint('98683c',U(.874,1.23)),.007)
    for x in (-.693,-.36):
        metal.cylinder((x,-.971,.031),(x,-.971,height+.47),.023,'53493c',8)
    for j in range(int(height/.153)+3):
        z = j*.153+.103
        metal.cylinder((-.692,-.97,z),(-.36,-.97,z),.018,'b4a07c',7)

def tank(parent):
    foot = Forms('Granite base','Masonry')
    wood = Forms('Timber trestle','Wood')
    metal = Forms('Reservoir','Foundry')
    foundation(foot)
    scaffold(wood,metal,1.69,.621)
    metal.disc(0,0,1.756,.794,1.076,'704535',28,.016)
    for i in range(28):
        a = i*tau/28
        metal.box((.796*cos(a),.796*sin(a),2.304),(.047,.176,1.113),
                  tint('b64d2d',U(.73,1.19)),.004,a)
        for z in (1.866,2.725):
            metal.cylinder((.829*cos(a),.829*sin(a),z),(.849*cos(a),.849*sin(a),z),
                           .017,'cdad78',6)
    for z in (1.832,2.012,2.712):
        metal.disc(0,0,z,.835,.058,'584d40',28,.009)
    metal.disc(0,0,2.213,.828,.236,'eed8a0',28,.004)
    metal.cylinder((0,0,2.82),(0,0,3.26),.944,'526368',24,r2=.074)
    for i in range(16):
        a=i*tau/16
        metal.cylinder((cos(a)*.931,sin(a)*.931,2.833),(0,0,3.289),.012,'91a191',6)
    metal.disc(0,0,3.238,.127,.123,'6a6252',10)
    metal.disc(0,0,3.35,.177,.046,'83745f',12)
    metal.disc(0,0,2.794,.958,.051,'ae885e',28)
    metal.disc(.078,.03,.226,.089,1.526,'58574a',12)
    metal.cylinder((.078,.03,.553),(.078,-.897,.553),.084,'7e5640',12)
    metal.cylinder((.078,-.895,.457),(.078,-.895,.637),.086,'71503f',12)
    for f in (foot,wood,metal): f.bake(parent)


def mine(parent):
    foot = Forms('Stone footings','Masonry')
    wood = Forms('Winding house','Wood')
    metal = Forms('Pit wheels','Foundry')
    foundation(foot)
    scaffold(wood,metal,1.916,.61)
    for s in (-1,1):
        for t in (-1,1):
            wood.bar((s*.61,t*.61,1.939),(s*.508,t*.337,2.762),.131,.131,'976538',.008)
            wood.bar((s*.61,t*.61,1.953),(-s*.503,t*.351,2.739),.061,.071,'87542a',.006)
            wood.box((0,t*.378,2.779),(1.416,.163,.142),'a77038',.009)
        metal.box((s*.531,0,2.91),(.167,.366,.183),'534039',.019)
        wood.box((0,s*.775,1.86),(1.967,.147,.187),'603c23',.012)
    metal.cylinder((-.74,0,2.963),(.74,0,2.963),.064,'b2a688',12)
    for x in (-.29,.29):
        for i in range(24):
            a,b = tau*i/24,tau*(i+1)/24
            p,q = (x,cos(a)*.417,2.963+sin(a)*.417),(x,cos(b)*.417,2.963+sin(b)*.417)
            metal.bar(p,q,.129,.067,'b66433',.007)
            if i%3==0: metal.cylinder((x,0,2.963),p,.027,'b58d50',6)
        metal.cylinder((x-.091,0,2.963),(x+.091,0,2.963),.123,'865337',12,bevel=.013)
        metal.cylinder((x,-.439,.391),(x,-.439,2.984),.024,'383931',6)
        metal.cylinder((x,.427,2.962),(x,.849,.371),.024,'393831',6)
    metal.box((0,-.673,1.714),(1.225,.073,.194),'353934',.013)
    for j in range(7):
        metal.box((.177*(j-3),-.718,1.717),(.069,.013,.194),'f2a937',.001,(0,.496,0))
    for f in (foot,wood,metal): f.bake(parent)

def barrels(parent):
    metal = Forms('Water drums','Foundry')
    for i in [-1,1]:
        for j in [-1,1]:
            x, y = i*.222,j*.223
            pigment = pick(['b45332','a64124','91522f','a4502f','585840'])
            metal.disc(x,y,.01,.201,.571,pigment,18,.011)
            for h in (0.,.141,.412,.576):
                metal.disc(x,y,h,.211,.026,'504a3c',18,.005)
            metal.disc(x,y,.226,.204,.112,'e1c186',18,.004)
            metal.disc(x,y,.593,.191,.009,tint(pigment,1.16),18,.003)
            metal.disc(x+.079*i,y-.071,.598,.038,.019,'635442',10,.004)
    metal.bake(parent)


def timber_span(parent):
    """A double-bent timber trestle at the mill, with a replaceable plank deck."""
    wood=Forms('Trestle','Wood')
    iron=Forms('Fishplates','Foundry')
    stripe=Forms('Abutment paint','Ochre')
    for i in range(29):
        x=(i-14)*.174
        h=U(-.003,.003)
        c=pick(['b78a58','b58657','ad7746','bb965f','b28653','bc8650','ca9d6a'])
        wood.box((x,0,-.038+h),(.169,3.928,.091),c,.006,rot=U(-.004,.004))
        for s in (-1,1):
            for v in (.693,1.751):
                iron.disc(x,s*v,.011,.017,.012,'413e33',6,0)
            if i%3==0:
                wood.box((x+U(-.039,.039),s*U(.32,1.734),.013),(.009,U(.096,.411),.004),'69462e')
    for i in range(-3,4):
        wood.box((0,i*.624,-.149),(5.212,.169,.192),'825331',.011)
    for s in (-1,1):
        iron.box((s*2.447,0,.013),(.144,3.817,.019),'5e5953',.006)
        for i in range(21):
            iron.disc(s*2.445,(i-10)*.173,.023,.023,.019,'baaa89',8,.003)
        for v in (-1,1):
            for j in range(3):
                stripe.box((s*2.306,v*(1.136+j*.272),.021),(.127,.142,.006),'faca5d')
        for x in (-1.785,-.73,.73,1.785):
            wood.box((x,s*1.811,-.445),(.224,.216,.817),'805333',.014)
            wood.bar((x,s*1.794,-.611),(x*.61,s*1.794,-.112),.121,.138,'a67749',.009)
        wood.box((0,s*1.942,.069),(5.224,.131,.161),'967048',.009)
        for i in range(-3,4):
            iron.box((i*.822,s*1.945,.081),(.193,.146,.171),'5f5548',.011)
            iron.disc(i*.822,s*1.945,.166,.032,.026,'a28b68',8)
            if i%2!=0:
                wood.box((i*.822,s*1.952,.114),(.169,.174,.529),'80502e',.012)
                iron.box((i*.822,s*1.952,.367),(.192,.187,.091),'878073',.009)
        for i in [-2,0,2]:
            for j in range(12):
                def rope(k):
                    t=k/12
                    return ((i-1+t*2)*.821,s*1.952,.308-.091*sin(pi*t))
                iron.cylinder(rope(j),rope(j+1),.016,'4a4034',6)
    for m in (wood,iron,stripe): m.bake(parent)

def stone_span(parent):
    """The orchard causeway has cobbled setts, dressed voussoirs and white bollards."""
    stone=Forms('Masonry arch','Masonry')
    shield=Forms('Road barriers','Foundry')
    stone.box((0,0,-.096),(5.12,3.817,.149),'584f40',.007)
    for j in range(14):
        start=-2.565
        while start<2.55:
            width=U(.361,.742)
            if j%2 and start< -2.5: width=.227
            if start+width>2.374: width=2.565-start
            col=pick(['998571','938271','b39f86','a39079','aa957a','827a70'])
            stone.box((start+width*.5,(j-6.5)*.268,-.028+U(-.004,.004)),(width-.008,.263,.081),
                      tint(col,U(.936,1.117)),.009,corner=.027)
            start+=width
    for s in (-1,1):
        for i in range(11):
            stone.box(((i-5)*.459,s*1.944,.021),(.456,.212,.293),pick(brick_tones),.011)
            stone.box(((i-5)*.459,s*1.944,.164),(.455,.223,.066),'c6b497',.009)
        for x in (-2.355,0,2.355):
            stone.box((x,s*1.925,-.115),(.349,.349,.916),'867664',.018,corner=.042)
            stone.box((x,s*1.924,.352),(.371,.369,.104),'d6bd92',.011)
            shield.box((x,s*1.923,.24),(.352,.352,.082),'4d4a3e',.001)
        for center in (-1.172,1.172):
            for j in range(14):
                a,b=j*pi/14,(j+1)*pi/14
                def corner(theta,r): return (center+cos(theta)*r,s*1.964,-.857+sin(theta)*r*.708)
                stone.bar(corner(a,1.011),corner(b,1.011),.313,.218,pick(brick_tones),.016)
    for m in [stone,shield]: m.bake(parent)

def trackway(parent):
    rails=Forms('Narrow gauge rail','Foundry')
    sleepers=Forms('Rail ties','Wood')
    for i in range(32):
        x=(i-15.5)*.421
        sleepers.box((x,0,.002),(.17,1.417,.013),tint('835936',U(.82,1.19)),.004,rot=U(-.037,.037))
        for s in (-1,1):
            rails.box((x,s*.47,.011),(.14,.224,.012),'67665b',.003)
            for t in [-1,1]: rails.disc(x,s*.47+t*.079,.016,.017,.012,'5d4836',6,0)
    for y in (-.47,.47):
        for i in range(5):
            rails.box(((i-2)*2.7,y,.017),(2.696,.067,.034),'907553',.007)
            rails.box(((i-2)*2.7,y,.033),(2.683,.041,.008),'b6ac95',.001)
    sleepers.bake(parent)
    rails.bake(parent)
