"""Portable Cycles materials. Godot has its own moving-water and visibility shaders."""
from pathlib import Path
import bpy
from forms import material

class Nodes:
    def __init__(self, finish):
        self.tree = material(finish).node_tree
        self.p = self.tree.nodes.get('Principled BSDF')
        self.p.location = (400, 0)
        self.tree.nodes.get('Material Output').location = (780, 0)
        self.column = {}

    def node(self, kind, label, depth):
        n = self.tree.nodes.new('ShaderNode'+kind)
        n.label = label
        y = self.column.get(depth, 900)
        n.location = (-depth*244,y)
        self.column[depth] = y-310
        return n

    def feed(self, target, source):
        if isinstance(source,bpy.types.NodeSocket):
            self.tree.links.new(source,target)
        else:
            target.default_value=source

    def op(self, kind, label, depth, a, b=None):
        n = self.node('Math',label,depth)
        n.operation=kind
        self.feed(n.inputs[0],a)
        if b is not None:
            self.feed(n.inputs[1],b)
        return n.outputs[0]

    def mix(self,a,b,k,name,depth,mode='MIX'):
        n=self.node('MixRGB',name,depth)
        n.blend_type=mode
        for i,source in enumerate([k,a,b]):
            self.feed(n.inputs[i],source)
        return n.outputs[0]

    def atlas(self, image, uv, name, size, offset, depth):
        # Mirror at each quadrant boundary instead of repeating the whole atlas.
        scale=self.node('VectorMath',name+' pitch',depth+4)
        scale.operation='SCALE'
        self.feed(scale.inputs[0],uv)
        scale.inputs['Scale'].default_value=size/2
        wrap=self.node('VectorMath','Mirror',depth+3)
        wrap.operation='FRACTION'
        self.feed(wrap.inputs[0],scale.outputs[0])
        remap=self.node('VectorMath','Center',depth+2)
        remap.operation='SUBTRACT'
        self.feed(remap.inputs[0],wrap.outputs[0])
        remap.inputs[1].default_value=(.5,.5,0)
        mirror=self.node('VectorMath','Fold',depth+1)
        mirror.operation='ABSOLUTE'
        self.feed(mirror.inputs[0],remap.outputs[0])
        region=self.node('VectorMath','Atlas',depth)
        region.operation='MULTIPLY_ADD'
        self.feed(region.inputs[0],mirror.outputs[0])
        region.inputs[1].default_value=(.99,-.99,0)
        region.inputs[2].default_value=(.0025+offset[0],.9975-offset[1],0)
        tile=self.node('TexImage',name,depth-1)
        tile.image=image
        self.feed(tile.inputs[0],region.outputs[0])
        return tile.outputs['Color']

def cycles_materials():
    path=Path(__file__).resolve().parents[2]/'GodotGame/assets/terrain-albedo-v2.png'
    image=bpy.data.images.load(str(path))
    image.pack()
    foam=Nodes('Spray')
    color=next(n for n in foam.tree.nodes if n.type=='VERTEX_COLOR')
    foam.tree.links.remove(foam.p.inputs['Base Color'].links[0])
    foam.p.inputs['Base Color'].default_value=(.35,.65,.68,1)
    sep=foam.node('SeparateXYZ','Wake distance',4)
    foam.feed(sep.inputs[0],color.outputs['Color'])
    alpha=foam.op('SUBTRACT','Fade',2,1,sep.outputs[0])
    foam.feed(foam.p.inputs['Alpha'],foam.op('MULTIPLY','Mist',1,alpha,.47))
    n=Nodes('Soil')
    uv=n.node('TexCoord','Local meters',12).outputs['Object']
    xyz=n.node('SeparateXYZ','Bank coordinates',11)
    n.feed(xyz.inputs[0],uv)
    x,y=xyz.outputs[:2]
    math=n.op
    main=math('SUBTRACT','Carriageway',9,math('ABSOLUTE','Channel',10,y),1.975)
    east=math('GREATER_THAN','Northern approach',10,y,0)
    east=math('ADD','East bank',8,math('MULTIPLY','Jog',9,east,3.78),5.63)
    west=math('ABSOLUTE','West lane',8,math('ADD','West bank',9,x,4.74))
    fork=math('ABSOLUTE','East lane',6,math('SUBTRACT','Fork',7,x,east))
    side=math('SUBTRACT','Lanes',4,math('MINIMUM','Lateral roads',5,fork,west),1.32)
    distance=math('MINIMUM','Junction',3,side,main)
    noise=n.node('TexNoise','Broken edges',7)
    n.feed(noise.inputs[0],uv)
    noise.inputs['Scale'].default_value=1.51
    noise.inputs['Detail'].default_value=5.
    shoulder=math('ADD','Verges',2,distance,math('SUBTRACT','Wear',4,noise.outputs[0],.5))
    def transition(label,lo,hi):
        step=n.node('MapRange',label,1)
        step.clamp=True
        step.inputs['From Min'].default_value=lo
        step.inputs['From Max'].default_value=hi
        n.feed(step.inputs[0],shoulder)
        return step.outputs[0]
    road=n.atlas(image,uv,'Pavement',.097,(0,0),7)
    soil=n.atlas(image,uv,'Shoulder',.21,(.5,0),7)
    grass=n.atlas(image,uv,'Meadow',.19,(0,.5),7)
    grass=n.mix(grass,(.74,1.1,.59,1),1,'Autumn green',5,'MULTIPLY')
    road=n.mix(road,soil,transition('Earth',-.22,.16),'Edge',0)
    albedo=n.mix(road,grass,transition('Grass',-.06,.337),'Banks',0)
    n.feed(n.p.inputs['Base Color'],albedo)
    bump=n.node('Bump','Grit',0)
    n.feed(bump.inputs['Height'],albedo)
    bump.inputs['Strength'].default_value=.32
    bump.inputs['Distance'].default_value=.039
    n.feed(n.p.inputs['Normal'],bump.outputs[0])
    for finish in ('Deck','Masonry','Boulder','Wood','Waterline','Enamel','Foundry','River'):
        n=Nodes(finish)
        tex=n.node('TexCoord','Local meters',9).outputs['Object']
        col=n.tree.nodes.get('Color Attribute') or next(node for node in n.tree.nodes if node.type=='VERTEX_COLOR')
        base=col.outputs['Color']
        if finish=='River':
            noise=n.node('TexNoise','Current',4)
            n.feed(noise.inputs[0],tex)
            noise.inputs['Scale'].default_value=2.35
            noise.inputs['Detail'].default_value=4.8
            base=n.mix((.003,.017,.021,1),(.049,.201,.182,1),noise.outputs[0],'Teal',2)
        else:
            patina=n.atlas(image,tex,'Surface wear',.25,(0,0),5)
            weight=.47 if finish in ('Deck','Masonry','Boulder','Waterline') else .19
            base=n.mix(base,patina,weight,'Patina',1,'MULTIPLY')
        n.feed(n.p.inputs['Base Color'],base)
