"""Hard-surface and landscape forms for The Crossing, authored in Blender units (1 tile = 1 m)."""
import math
from functools import lru_cache
from math import cos, sin, pi, tau
import bpy
from mathutils import Vector, Euler, Matrix

@lru_cache(None)
def linear(s):
    def chan(i):
        v = int(s[i:i+2],16)/255
        return v/12.92 if v < .04045 else ((v+.055)/1.055)**2.4
    return tuple(chan(i) for i in (0,2,4))

def tint(s, strength=1):
    c = linear(s) if isinstance(s,str) else s
    return tuple(min(1, v*strength) for v in c)

def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    p = nt.nodes.get('Principled BSDF')
    color = nt.nodes.new('ShaderNodeVertexColor')
    color.layer_name = 'Pigment'
    color.location = (-700,240)
    nt.links.new(color.outputs['Color'],p.inputs['Base Color'])
    rough,metal = {'Enamel':(.36,.30), 'Foundry':(.43,.48), 'Tracks':(.70,.21),
                   'Glass':(.13,.52), 'River':(.15,.34), 'Deck':(.68,.13),
                   'Waterline':(.48,.11)}.get(name,(.87,.0))
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    if name in ('Leaf','Meadow','Splash'):
        mat.use_backface_culling = False
    if name in ('Enamel','Deck','Masonry','Boulder','Wood','River','Waterline','Foundry'):
        # Fine surface grain gives the editable Blender scene a scale cue in close-up.
        noise = nt.nodes.new('ShaderNodeTexNoise')
        noise.location = (-730,-100)
        noise.inputs['Scale'].default_value = 8 if name=='River' else 42 if name in ('Enamel','Foundry') else 19
        noise.inputs['Detail'].default_value = 5
        coord = nt.nodes.new('ShaderNodeTexCoord')
        coord.location = (-1000,-100)
        nt.links.new(coord.outputs['Object'], noise.inputs['Vector'])
        bump = nt.nodes.new('ShaderNodeBump')
        bump.location = (-340,-100)
        bump.inputs['Strength'].default_value = .42 if name=='River' else .17
        bump.inputs['Distance'].default_value = .063 if name in ('River','Masonry','Boulder') else .009
        nt.links.new(noise.outputs['Fac'],bump.inputs['Height'])
        nt.links.new(bump.outputs['Normal'],p.inputs['Normal'])
    return mat

def group(name,parent=None,pos=(0,0,0),rot=0):
    obj = bpy.data.objects.new(name,None)
    obj.empty_display_type='PLAIN_AXES'
    obj.empty_display_size=.22
    bpy.context.collection.objects.link(obj)
    obj.parent=parent
    obj.location=pos
    obj.rotation_euler.z=rot
    return obj

def rotmat(a):
    if isinstance(a, (int,float)):
        return Matrix.Rotation(a,3,'Z')
    if isinstance(a,Matrix):
        return a
    return Euler(a).to_matrix()

def align(v):
    return Vector(v).to_track_quat('Z','Y').to_matrix()

class Forms:
    """Build a component as independent, editable mesh islands in a single draw surface."""
    def __init__(self,name,finish='Foundry'):
        self.name=name
        self.finish=finish
        self.v=[]
        self.f=[]
        self.colors=[]
        self.smooth=[]
    def ring(self, points, color):
        start=len(self.v)
        self.v.extend(points)
        self.colors.extend([tint(color)+(1,)]*(len(self.v)-start))
        return list(range(start,len(self.v)))
    def poly(self,points,color):
        self.f.append(self.ring(points,color))
    def link(self,lower,upper,smooth=False):
        for n,(i,j) in enumerate(zip(lower,upper)):
            if smooth:
                self.smooth.append(len(self.f))
            self.f.append((lower[n-1],i,j,upper[n-1]))
    def stack(self,rings,color,pos=(0,0,0),rot=0,smooth=False):
        mat=rotmat(rot) if rot else None
        base=Vector(pos)
        last=None
        for points,gain in rings:
            pts=[base+mat@Vector(p) for p in points] if mat else [base+Vector(p) for p in points]
            layer=self.ring(pts,tint(color,gain))
            if last:
                self.link(last,layer,smooth)
            else:
                self.f.append(layer[::-1])
            last=layer
        self.f.append(last)
    @staticmethod
    def profile(w,d,c=0):
        x,y=w*.5,d*.5
        if c==0:
            return [(-x,-y),(x,-y),(x,y),(-x,y)]
        c=min(c,x*.96,y*.96)
        return [(-x+c,-y),(x-c,-y),(x,-y+c),(x,y-c),
                (x-c,y),(-x+c,y),(-x,y-c),(-x,-y+c)]
    def armor(self,pos,layers,color,rot=0):
        # Stations are z, width, depth, corner radius, fore-aft offset, brightness.
        self.stack([([(x,y+dy,z) for x,y in self.profile(w,d,c)],gain)
                for z,w,d,c,dy,gain in layers],color,pos,rot)
    def box(self,pos,dims,color,bevel=0,rot=0,corner=0):
        w,d,h=dims
        b=min(bevel,.39*min(dims))
        c=corner or b
        a=self.profile(w,d,c)
        z=h*.5
        if b:
            outer=self.profile(w-2*b,d-2*b,max(.00001,c-b*.57))
            rings=[(outer,-z,.67),(a,b-z,.82),(a,z-b,1.0),(outer,z,1.18)]
        else:
            rings=[(a,-z,.81),(a,z,1.0)]
        self.stack([([(x,y,k) for x,y in p],g) for p,k,g in rings],color,pos,rot)
    def cylinder(self,a,b,r,color,n=12,r2=None,bevel=0,smooth=False):
        a,b=Vector(a),Vector(b)
        l=(b-a).length
        end=r if r2 is None else r2
        bevel=min(bevel,l*.43,r*.6,end*.6)
        sections=[(r,0,.77),(end,l,1.07)]
        if bevel:
            sections=[(r-bevel,0,.69),(r,bevel,.9),(end,l-bevel,1),(end-bevel,l,1.23)]
        xy=[(cos(tau*i/n),sin(tau*i/n)) for i in range(n)]
        self.stack([([(x*rad,y*rad,z) for x,y in xy],gain)
                        for rad,z,gain in sections],color,a,align(b-a),smooth)
    def disc(self,x,y,z,r,h,color,n=16,bevel=.004):
        self.cylinder((x,y,z),(x,y,z+h),r,color,n,bevel=bevel)
    def bar(self,p,q,w,d,color,bevel=0):
        a,b=Vector(p),Vector(q)
        self.box((a+b)/2,(w,d,(a-b).length),color,bevel,align(b-a))
    def bake(self,parent=None):
        if not self.f:
            return
        data=bpy.data.meshes.new(self.name)
        data.from_pydata(self.v,[],self.f)
        color=data.color_attributes.new(name="Pigment",type="FLOAT_COLOR",domain="POINT")
        import numpy as np
        color.data.foreach_set('color',np.asarray(self.colors,dtype=np.float32).ravel())
        data.color_attributes.active_color=color
        data.materials.append(material(self.finish))
        for index in self.smooth:
            data.polygons[index].use_smooth = True
        data.update()
        obj=bpy.data.objects.new(self.name,data)
        bpy.context.collection.objects.link(obj)
        obj.parent=parent
        return obj
