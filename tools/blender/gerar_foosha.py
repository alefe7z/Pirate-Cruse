"""Gera a cena editável de Foosha Village e exporta o cenário estático para o Godot.

Na raiz do projeto: blender -b --factory-startup -P tools/blender/gerar_foosha.py
"""
import json
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.noise import noise

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot/assets/foosha"
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(404)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

ROUTES = [
    [(-3,-72),(-2,-56),(3,-39),(2,-28),(-5,-17),(-4,-7),(8,7),(10,18),(4,33),(0,46),(0,67),(0,80)],
    [(-43,-38),(-30,-32),(-17,-27),(-5,-17),(9,-14),(24,-10),(38,-4),(59,2)],
    [(-48,17),(-35,22),(-19,27),(-5,28),(4,33),(19,36),(35,39),(53,31)],
    [(-48,43),(-32,47),(-20,53),(0,54),(19,49),(36,50),(49,44)],
    [(2,-28),(17,-31),(32,-30),(48,-25)],
]
SEGMENTS = [(ax,ay,bx-ax,by-ay) for route in ROUTES for (ax,ay),(bx,by) in zip(route,route[1:])]

def road_distance(x,y):
    distance = 1e6
    for ax,ay,dx,dy in SEGMENTS:
        t = max(0,min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)))
        distance = min(distance,(x-ax-t*dx)**2+(y-ay-t*dy)**2)
    return math.sqrt(distance)

def field(x,y,scale):
    return noise(Vector((x*scale,y*scale,0.42)))

def coast(x,y):
    angle = math.atan2(y+3,x)
    return math.hypot(x/79,(y+3)/82)-(1+.055*math.sin(5*angle)+.055*math.cos(3*angle)+.042*field(x,y,.079))

def height(x,y):
    edge = coast(x,y)
    shore = max(-4,min(5.3,-edge*25))
    hill = 7*math.exp(-((x+45)**2+(y+8)**2)/920)+9*math.exp(-((x-45)**2+(y+28)**2)/840)
    return shore+max(0,min(1,-edge*6))*(hill+1.55*math.sin(x*.084+y*.031)+1.12*math.cos(y*.08)+1.2*field(x,y,.12))

def tint(hex_color):
    v = [int(hex_color[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in v)

def blend(a,b,t):
    t=max(0,min(1,t))
    return tuple(x+(y-x)*t for x,y in zip(a,b))

def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)

def collection(name):
    group = bpy.data.collections.new(name)
    scene.collection.children.link(group)
    return group

LAND=collection("01 · Terreno e estradas")
BUILDINGS=collection("02 · Casas, armazéns e praça")
MILLS=collection("03 · Moinhos de vento")
GARDEN=collection("04 · Bosques, pastos e flores")
HARBOR=collection("05 · Porto e costa")
VIEWS=collection("06 · Câmeras e iluminação")
PALETTE = {name:tint(code) for name,code in {
    "wood":"895b36","beam":"694838","warm":"ae794a","sand":"eac98e","grass":"95c64c",
    "cream":"f7dfae","stone":"a28a78","mortar":"c1a690","leaf":"67a84a","pine":"346c45",
    "glass":"528997","frame":"edce91","roof":"b7462a","tile":"d87041","green":"637e3d",
    "canvas":"fcf1cf","iron":"333b3e","white":"f3e6c2","rose":"d29da1","yellow":"ecc36d",
    "dark":"3b2a24","blue":"98c3c8","violet":"c6acd0"
}.items()}

def color(key):
    return PALETTE[key] if isinstance(key,str) and key in PALETTE else tint(key) if isinstance(key,str) else key

def material(name, use_noise=True):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    tree=m.node_tree
    bsdf=tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value=.88
    bsdf.inputs["Specular IOR Level"].default_value=.24
    source=tree.nodes.new("ShaderNodeVertexColor")
    source.layer_name="Pintura"
    tree.links.new(source.outputs["Color"],bsdf.inputs["Base Color"])
    if use_noise:
        tex=tree.nodes.new("ShaderNodeTexNoise")
        coord=tree.nodes.new("ShaderNodeTexCoord")
        tex.inputs["Scale"].default_value=7.5
        tex.inputs["Detail"].default_value=3
        tree.links.new(coord.outputs["Object"],tex.inputs["Vector"])
        mix=tree.nodes.new("ShaderNodeMixRGB")
        mix.blend_type="MULTIPLY"
        mix.inputs[0].default_value=.23
        tree.links.new(source.outputs["Color"],mix.inputs[1])
        tree.links.new(tex.outputs["Fac"],mix.inputs[2])
        tree.links.new(mix.outputs[0],bsdf.inputs["Base Color"])
    return m

PAINT=material("Pintura do cenário")
SURFACE=material("Relva, areia e solo")
EXPORT_PAINT=material("Pintura por vértice",False)

class Mesh:
    def __init__(self):
        self.vertices=[]
        self.polygons=[]
        self.colors=[]
        self.smooth=[]
    def add(self,verts,faces,key,variation=.08,rounded=False):
        begin=len(self.vertices)
        self.vertices.extend(verts)
        base=color(key)
        for indices in faces:
            self.polygons.append(tuple(begin+i for i in indices))
            factor=rng.uniform(1-variation,1+variation)
            self.colors.append(tuple(min(1,c*factor) for c in base)+(1,))
            self.smooth.append(rounded)
    def box(self,x,y,z,w,d,h,key,yaw=0):
        cs,sn=math.cos(yaw),math.sin(yaw)
        verts=[(x+px*cs-py*sn,y+px*sn+py*cs,z+pz) for px,py,pz in
               [(-w/2,-d/2,-h/2),(w/2,-d/2,-h/2),(w/2,d/2,-h/2),(-w/2,d/2,-h/2),
                (-w/2,-d/2,h/2),(w/2,-d/2,h/2),(w/2,d/2,h/2),(-w/2,d/2,h/2)]]
        self.add(verts, [(3,2,1,0),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)],key)
    def round(self,x,y,z,rings,sides,key,rounded=False):
        # Rings run from bottom to top as (height, x radius, y radius).
        verts=[(x+rx*math.cos(i*math.tau/sides),y+ry*math.sin(i*math.tau/sides),z+h)
               for h,rx,ry in rings for i in range(sides)]
        faces=[tuple(range(sides-1,-1,-1))]
        for row in range(len(rings)-1):
            for i in range(sides):
                a=row*sides+i
                b=row*sides+(i+1)%sides
                faces.append((a,b,b+sides,a+sides))
        faces.append(tuple(range(len(verts)-sides,len(verts))))
        self.add(verts,faces,key,.13,rounded)
    def ball(self,x,y,z,rx,ry,rz,key,sides=9):
        self.round(x,y,z,[(rz*math.sin(a),rx*math.cos(a),ry*math.cos(a))
                         for a in [-1.53,-1.0,-.45,.12,.66,1.16,1.53]],sides,key,True)
    def beam(self,a,b,w,key,depth=None):
        axis=Vector(b)-Vector(a)
        frame=axis.to_track_quat("Z","Y")
        center=(Vector(a)+Vector(b))/2
        d=depth or w
        h=axis.length
        verts=[tuple(center+frame@Vector(v)) for v in
              [(-w/2,-d/2,-h/2),(w/2,-d/2,-h/2),(w/2,d/2,-h/2),(-w/2,d/2,-h/2),
               (-w/2,-d/2,h/2),(w/2,-d/2,h/2),(w/2,d/2,h/2),(-w/2,d/2,h/2)]]
        self.add(verts,[(3,2,1,0),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)],key)
    def object(self,name,group,mat=PAINT,origin=(0,0,0),point_colors=False):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices,[],self.polygons)
        mesh.update()
        if point_colors:
            attr=mesh.color_attributes.new(name="Pintura",type="BYTE_COLOR",domain="POINT")
            attr.data.foreach_set("color",[ch for rgba in self.colors for ch in rgba])
        else:
            attr=mesh.color_attributes.new(name="Pintura",type="BYTE_COLOR",domain="CORNER")
            values=[]
            for face,rgba,rounded in zip(mesh.polygons,self.colors,self.smooth):
                face.use_smooth=rounded
                values.extend(rgba*face.loop_total)
            attr.data.foreach_set("color",values)
        mesh.materials.append(mat)
        ob=bpy.data.objects.new(name,mesh)
        group.objects.link(ob)
        ob.location=origin
        return ob

def build_terrain():
    grid=Mesh()
    n=247
    step=.8
    green=tint("82bc41")
    dark=tint("42813c")
    pale=tint("abd253")
    road=tint("e1bb7b")
    sand=tint("dfc08e")
    cliff=tint("948469")
    for row in range(n):
        y=(row-n//2)*step
        for col in range(n):
            x=(col-n//2)*step
            z=height(x,y)
            grid.vertices.append((x,y,z))
            broad=field(x,y,.085)
            brush=field(x,y,.54)
            grass=blend(blend(green,dark,smooth(.10,.63,-broad)),pale,smooth(-.05,.66,broad+.20*brush))
            ground=blend(cliff,grass,smooth(.05,2.25,z))
            shore=blend(sand,cliff,smooth(-.13,.47,broad))
            ground=blend(shore,ground,smooth(.30,1.5,z))
            path=1-smooth(1.35,2.95,road_distance(x,y)+.50*brush)
            dirt=blend(road,tint("b48551"),smooth(.04,.60,brush)*.7)
            ground=blend(ground,dirt,path*smooth(.05,.60,z))
            grid.colors.append(ground+(1,))
            if row and col:
                a=row*n+col
                grid.polygons.extend([(a-n-1,a-n,a),(a-n-1,a,a-1)])
    terrain=grid.object("Terreno",LAND,SURFACE,point_colors=True)
    for face in terrain.data.polygons:
        face.use_smooth=True

def window(m,x,y,z,w,h):
    m.box(x,y,z,w+.17,.14,h+.17,"dark")
    m.box(x,y-.085,z,w,.065,h,"glass")
    for dx in [-w/2,0,w/2]:
        m.box(x+dx,y-.145,z,.069,.07,h+.06,"frame")
    for dz in [-h/2,0,h/2]:
        m.box(x,y-.146,z+dz,w+.03,.074,.065,"frame")
    m.box(x,y-.14,z-h/2-.11,w+.27,.37,.13,"stone")

def house(name,x,y,w,d,h,wall,roof,yaw=0,floors=1):
    m=Mesh()
    z=min(height(x+dx,y+dy) for dx in [-w/2,w/2] for dy in [-d/2,d/2])-.35
    m.box(0,0,.75,w+.13,d+.11,1.5,"stone")
    m.box(0,0,1.35+h/2,w,d,h,wall)
    e=1.35+h
    r=w*.27
    m.add([(-w/2,-d/2,e),(w/2,-d/2,e),(0,-d/2,e+r),
           (-w/2,d/2,e),(w/2,d/2,e),(0,d/2,e+r)],[(0,1,2),(5,4,3)],wall)
    m.box(0,-d/2-.075,1.35,w+.08,.15,.21,"wood")
    m.box(0,-d/2-.075,e-.02,w+.18,.18,.24,"beam")
    for xx in [-w/2+.13,w/2-.13]:
        m.box(xx,-d/2-.075,1.35+h/2,.24,.20,h,"beam")
        m.beam((xx,-d/2-.05,e),(0,-d/2-.05,e+r),.22,"beam")
    m.box(0,-d/2-.083,2.4,1.38,.16,2.1,"dark")
    for i in range(7):
        m.box((i-3)*.16,-d/2-.19,2.4,.147,.075,1.96,"wood")
    m.box(.38,-d/2-.25,2.40,.085,.09,.085,"yellow")
    for ix in [-1,1]:
        for floor in range(floors):
            window(m,ix*w*.30,-d/2-.055,2.53+floor*2.24,min(w*.19,1.18),.91)
    if floors==2:
        m.box(0,-d/2-.11,3.74,w,.13,.19,"beam")
        window(m,0,-d/2-.055,4.77,.76,.90)
    m.box(w/2+.065,0,e-1,.13,d-.19,.17,"beam")
    for xx in [-w/4,w/4]:
        m.box(xx,d/2+.08,2.61,.96,.165,1.12,"beam")
        m.box(xx,d/2+.181,2.64,.72,.047,.77,"glass")
        m.box(xx,d/2+.215,2.64,.075,.05,.82,"frame")
        m.box(xx,d/2+.215,2.64,.76,.05,.075,"frame")
    for yy in [-d/4,d/4]:
        m.box(w/2+.09,yy,2.62,.16,.94,1.18,"beam")
        m.box(w/2+.185,yy,2.67,.045,.68,.8,"glass")
        m.box(w/2+.213,yy,2.67,.042,.72,.066,"frame")
    roof_c=color(roof)
    half=w/2+.47
    span=d+.80
    for side in [-1,1]:
        outer=side*half
        gable=[(0,-span/2,e+r+.16),(outer,-span/2,e-.11),(outer,span/2,e-.11),(0,span/2,e+r+.16)]
        m.add(gable,[tuple(reversed(range(4))) if side<0 else (0,1,2,3)],roof_c)
        for row in range(9):
            x0=side*(row/9)*half
            x1=side*((row+1)/9)*half
            top0=e+r+.20-(r+.27)*row/9
            top1=e+r+.20-(r+.27)*(row+1)/9
            count=math.ceil(span/.43)
            for col in range(count):
                y0=-span/2+col*span/count
                y1=y0+span/count-.018
                key=blend(roof_c,tint("eeaf6b"),rng.uniform(0,.23))
                verts=[(x0,y0+.019,top0),(x1,y0,top1+.021),(x1,y1,top1+.021),(x0,y1-.017,top0)]
                m.add(verts,[(3,2,1,0) if side<0 else (0,1,2,3)],key,.07)
        m.beam((outer,-span/2,e-.13),(outer,span/2,e-.13),.17,"wood")
        m.beam((0,-span/2,e+r+.12),(outer,-span/2,e-.12),.19,"warm")
    m.beam((0,-span/2-.025,e+r+.24),(0,span/2+.025,e+r+.24),.18,roof_c)
    m.box(-w*.20,d*.22,e+r*.76,.66,.69,2,"stone")
    m.box(-w*.20,d*.22,e+r*.76+1,.85,.85,.16,"mortar")
    ob=m.object(name+"-col",BUILDINGS,origin=(x,y,z))
    ob.rotation_euler.z=yaw

build_terrain()
houses=[
    ("Casa do caminho", -15,-34,8.5,7.3,5.1,"cream","roof",-.11,2),
    ("Celeiro lilás",-34,-35,5.5,6.4,3,"violet","green",-.27,1),
    ("Casa da horta",-29,-19,6.3,5.3,3.1,"yellow","roof",-.23,1),
    ("Casa verde",11,-22,5.5,5.9,3.0,"blue","green",.13,1),
    ("Casa da colina",34,-20,5.7,5.4,3.0,"cream","tile",-.20,1),
]
for x,y,w,d,h,wall,roof,yaw in [
    (-14,-1,6,6,3.4,"cream","tile",.14),(-26,3,6,5,3,"blue","roof",-.12),
    (18,2,6,5.8,3.5,"cream","green",.2),(30,4,6,6,3,"violet","roof",-.06),
    (-16,13,7,6.2,5.0,"yellow","roof",.19),(22,18,6,5,3,"cream","tile",.25),
    (-8,23,7,6,3,"blue","roof",.17),(0,24,5.5,5.3,3,"cream","green",-.1),
    (-14,37,7,6,4.9,"cream","roof",.12),(13,31,5.6,6,3,"yellow","tile",.05),
    (23,29,8,6,5,"cream","roof",-.14),(-25,37,5,6,3,"violet","green",-.3),
    (-34,48,7,8,4.9,"blue","roof",.3),(-19,46,6,6,3,"cream","tile",-.1),
    (12,43,7,6,4.9,"yellow","roof",.08),(22,42,6.7,6,3,"cream","green",.22),
    (33,42,7,7,3,"blue","roof",-.05),(-12,62,7.5,6,4.9,"cream","roof",3.06),
    (10,61,6,6,3,"violet","roof",3.16),(23,58,8,6,4.9,"cream","tile",3.10),
    (-26,57,9,7,4.9,"cream","roof",3.0),(34,52,6,7,3,"yellow","roof",2.87),
    (-44,32,5.5,6,3,"yellow","tile",.15),(46,18,6.5,6,3,"cream","roof",.10)
]:
    houses.append((f"Casa {len(houses)+1:02d}",x,y,w,d,h,wall,roof,yaw,2 if h>4 else 1))
for spec in houses:
    house(*spec)

rotors=[]
for count,(x,y,scale) in enumerate([(18,-40,1.0),(-32,14,.83),(36,10,.89),(42,-23,.72),(-16,48,.69)],1):
    foot=height(x,y)-.7
    tower=Mesh()
    tower.round(0,0,0,[(0,3.05,3.05),(.6,3,3),(10.7,2.38,2.38),(11.1,2.5,2.5)],24,"rose",True)
    for center,radius in [(1.0,3.08),(4.18,2.90),(10.95,2.57)]:
        tower.round(0,0,0,[(center-.16,radius,radius),(center+.16,radius,radius)],24,"stone")
    for row in range(17):
        z=.75+row*.59
        radius=3.02-(z/11)*.65
        for i in range(24):
            if rng.random()>.45:
                continue
            th=math.tau*(i+row*.5)/24
            tower.box(math.cos(th)*radius,math.sin(th)*radius,z,.48,.13,.20,
                      blend(color("rose"),color("stone"),rng.uniform(.12,.60)),th+math.pi/2)
    tower.round(0,0,0,[(11.0,2.71,2.71),(11.53,2.60,2.60),(12.6,2.20,2.20),
                       (13.55,1.52,1.52),(13.91,.65,.65),(14.02,.16,.16)],24,"green",True)
    for level,r in [(11.3,2.68),(12,2.43),(12.70,2.14),(13.31,1.69),(13.79,1.02)]:
        tower.round(0,0,0,[(level-.035,r,r),(level+.035,r,r)],32,"green")
    for z,r in [(4.31,3.38),(5.22,3.38),(1.04,3.24),(1.86,3.24)]:
        tower.round(0,0,0,[(z-.061,r,r),(z+.061,r,r),(z+.07,r-.16,r-.16)],24,"beam")
    for z,r in [(4.76,3.31),(1.45,3.21)]:
        for i in range(24):
            a=math.tau*i/24
            tower.box(r*math.cos(a),r*math.sin(a),z,.14,.14,.92,"beam",a)
    for z,y_front in [(3,-2.92),(7,-2.64),(9.47,-2.50)]:
        window(tower,0,y_front,z,.55,.93)
    tower.box(1.30,-2.75,1.32,1.08,.20,2.35,"wood")
    tower_ob=tower.object(f"Moinho {count:02d}-col",MILLS,origin=(x,y,foot))
    tower_ob.scale=(scale,)*3
    sail=Mesh()
    for i in range(4):
        a=i*math.tau/4+math.radians(26-5*count)
        u=Vector((math.sin(a),0,math.cos(a)))
        v=Vector((math.cos(a),0,-math.sin(a)))
        def pt(r,t):
            return tuple(u*r+v*t)
        sail.beam(pt(-.5,0),pt(9.65,0),.24,"green",.28)
        corners=[pt(2.45,.03),pt(9.55,.03),pt(9.59,2.30),pt(2.45,2.06)]
        fabric = [(x, y+offset, z) for offset in [-.048,.048] for x,y,z in corners]
        sail.add(fabric,[(0,1,2,3),(7,6,5,4),(4,5,1,0),(5,6,2,1),(6,7,3,2),(7,4,0,3)],"canvas",.025)
        for p,q in zip(corners,corners[1:]+corners[:1]):
            sail.beam(p,q,.14,"green",.12)
        sail.beam(pt(2.45,1.03),pt(9.56,1.18),.078,"warm",.088)
        for j in range(1,7):
            r=2.45+j
            sail.beam(pt(r,.03),pt(r,2.06+.035*j),.075,"warm",.088)
    sail.ball(0,0,0,.49,.38,.49,"iron")
    rotor=sail.object(f"Rotor{count:02d}",MILLS,origin=(x,y-3.15*scale,foot+11.19*scale))
    rotor.scale=(scale,)*3
    rotors.append(rotor)

fences=Mesh()
def fence(points):
    last=None
    for (ax,ay),(bx,by) in zip(points,points[1:]):
        count=max(2,round(math.hypot(bx-ax,by-ay)/2.8))
        for i in range(count):
            t=i/count
            x,y=ax+(bx-ax)*t,ay+(by-ay)*t
            z=height(x,y)
            if last:
                for rail in [.48,1.04]:
                    fences.beam((last[0],last[1],last[2]+rail),(x,y,z+rail),.115,"wood",.16)
            fences.round(x,y,z,[(.01,.17,.18),(1.44,.14,.16),(1.55,.06,.09)],7,"warm")
            for rail in [.48,1.04]:
                for strip in range(3):
                    r=rail+(strip-1)*.062
                    fences.round(x,y,z,[(r,.172,.182),(r+.031,.173,.183)],8,"beam")
            last=(x,y,z)
    x,y=points[-1]
    z=height(x,y)
    for rail in [.48,1.04]:
        fences.beam((last[0],last[1],last[2]+rail),(x,y,z+rail),.115,"wood",.16)
    fences.round(x,y,z,[(0,.17,.18),(1.45,.15,.15)],7,"warm")

fence([(-6,-70),(-6,-55),(-1,-41),(-5,-31),(-11,-27),(-23,-27),(-35,-30),(-43,-37)])
fence([(2,-70),(2,-54),(7,-42),(7,-34),(13,-29),(19,-28)])
fence([(22,-50),(35,-47),(44,-41),(47,-29)])
fence([(-38,24),(-30,26),(-20,30),(-17,33)])
fence([(12,24),(23,23),(33,27),(39,32)])
fence([(-27,53),(-21,58),(-17,62)])
fences.object("Cercas-col",GARDEN)

forest=Mesh()
grass=Mesh()
flowers=Mesh()
rocks=Mesh()
TREES=[]
for i in range(300):
    x=rng.uniform(-77,77)
    y=rng.uniform(-65,76)
    if coast(x,y)>-.083 or road_distance(x,y)<4.5:
        continue
    if any(abs(x-k[1])<k[3]*.66+2 and abs(y-k[2])<k[4]*.65+2 for k in houses):
        continue
    if any(math.hypot(x-bx,y-by)<8 for bx,by in [(18,-40),(-32,14),(36,10),(42,-23),(-16,48)]):
        continue
    if (-22<x<14 and y<-42) or (i<170 and abs(x)<34):
        continue
    size=rng.uniform(.67,1.36)
    z=height(x,y)-.16
    # As copas agora vêm de gerar_arvores.py; aqui só se registra onde plantar.
    # Os sorteios abaixo seguem consumindo o rng para não mudar o resto da vila.
    rng.uniform(0,.72)
    for j in range(11):
        rng.uniform(0,math.tau); rng.uniform(.96,1.64); rng.uniform(3.15,5.6); rng.uniform(0,.52)
    TREES.append({"x":round(x,3),"y":round(z+.16,3),"z":round(-y,3),"tamanho":round(size,3)})
(OUT/"arvores.json").write_text(json.dumps(TREES,indent=0))

for i in range(13100):
    x=rng.uniform(-71,71)
    y=rng.uniform(-72,72)
    if coast(x,y)>-.024 or road_distance(x,y)<2.45+rng.uniform(-.4,.74):
        continue
    if field(x,y,.25)<-.24 and rng.random()<.75:
        continue
    z=height(x,y)-.020
    if i%23==0 and y<44:
        z+=.29
        flowers.beam((x,y,z-.31),(x,y,z),.021,"leaf")
        hue="yellow" if rng.random()<.54 else "white"
        for k in range(5):
            angle=k*math.tau/5
            flowers.ball(x+math.cos(angle)*.067,y+math.sin(angle)*.067,z,.061,.052,.025,hue,5)
        flowers.ball(x,y,z+.024,.032,.035,.025,"tile",5)
# Thin curved blades with a point color gradient and UV.y as the bend weight.
grass_rng = random.Random(930)
blade_uv = []
for i in range(48000):
    close = i >= 28000
    x = grass_rng.uniform(-18, 18) if close else grass_rng.uniform(-72, 72)
    y = grass_rng.uniform(-73, -30) if close else grass_rng.uniform(-74, 74)
    if coast(x,y)>-.038 or road_distance(x,y)<2.75+.45*field(x,y,.7):
        continue
    if grass_rng.random() < .50-.48*smooth(-.3,.55,field(x,y,.26)):
        continue
    if any(abs(x-k[1])<k[3]*.53 and abs(y-k[2])<k[4]*.53 for k in houses):
        continue
    z=height(x,y)-.025
    ground_tone=smooth(-.4,.55,field(x,y,.24))
    for j in range(3):
        angle=grass_rng.uniform(0,math.tau)
        h=grass_rng.uniform(.12,.43)
        width=grass_rng.uniform(.009,.030)
        lean=grass_rng.uniform(.035,.18)
        ax,ay=math.cos(angle),math.sin(angle)
        start=len(grass.vertices)
        tip=blend(tint("728d36"),tint("b0ca65"),.6*ground_tone+.4*grass_rng.random())
        root=blend(tint("314a21"),tint("5c792c"),ground_tone)
        for t,w in [(0,1),(.36,.83),(.70,.53),(1,.035)]:
            for side in [-1,1]:
                edge=width*w*side
                grass.vertices.append((x+ax*lean*t*t-ay*edge,y+ay*lean*t*t+ax*edge,z+h*t))
                grass.colors.append(blend(root,tip,t**.62)+(1,))
                blade_uv.append(((side+1)*.5,t))
        for level in range(3):
            a=start+level*2
            grass.polygons.append((a,a+1,a+3,a+2))
relva=grass.object("RelvaComVento",GARDEN,point_colors=True)
uv=relva.data.uv_layers.new(name="Altura das folhas")
uv.data.foreach_set("uv",[c for loop in relva.data.loops for c in blade_uv[loop.vertex_index]])
base=relva.shape_key_add(name="Base")
for axis,name in enumerate(("Vento · seno","Vento · cosseno")):
    key=relva.shape_key_add(name=name)
    key.slider_min=-1
    for i,point in enumerate(key.data):
        x,y,z=base.data[i].co
        phase=x*.67+y*.39
        flex=(math.sin(phase) if axis==0 else math.cos(phase))*blade_uv[i][1]**2
        point.co.x+=flex*.105
        point.co.y-=flex*.036
    driver=key.driver_add("value").driver
    driver.expression=("cos" if axis==0 else "sin")+"(frame * .18)"
flowers.object("Flores silvestres",GARDEN)

for i in range(190):
    a=rng.uniform(0,math.tau)
    scale=rng.uniform(.93,1.08)
    x,y=77*math.cos(a)*scale,80*math.sin(a)*scale-3
    if abs(x)<10 and y>0:
        continue
    z=height(x,y)
    width=rng.uniform(.45,2.4)
    rocks.ball(x,y,z+.27,width,width*.76,width*.52,blend(color("stone"),color("mortar"),rng.random()),7)
rocks.object("Rochas do litoral",HARBOR)

dock=Mesh()
for low,high,x in [(66,93,0),(82.4,86.6,-9),(88.8,93.2,8)]:
    if x==0:
        for i in range(round((high-low)/.32)):
            y=low+(i+.5)*.32
            z=1.28+max(0,73-y)*.59
            dock.box(0,y,z,4.4,.30,.17,blend(color("wood"),color("warm"),rng.random()))
        for i in range(9):
            y=67+i*3.14
            for dx in [-2.0,2.0]:
                dock.round(dx,y,-1.75,[(0,.23,.20),(3.7+max(0,73-y)*.59,.19,.19)],8,"beam")
    else:
        for i in range(52):
            dx=(i+.5)*.21*math.copysign(1,x)
            dock.box(dx,(low+high)/2,1.27,.20,high-low,.17,blend(color("wood"),color("warm"),rng.random()))
        # A estaca i=0 ficaria no meio da passarela principal (x=0).
        for i in range(1,4):
            for y in [low+.24,high-.24]:
                dock.round(i*3.1*math.copysign(1,x),y,-1.7,[(0,.20,.20),(3.53,.16,.16)],8,"beam")
dock.object("Cais-col",HARBOR)

def harbor_landmarks():
    m=Mesh()
    # The painted navigation tower marks the headland.
    x,y=-45,50
    z=height(x,y)-.35
    for lower,upper,key in [(0,2,"stone"),(2,5,"cream"),(5,6.65,"roof"),
                            (6.65,9.5,"cream"),(9.5,10.2,"roof"),(10.2,11,"stone")]:
        ra=2.18-lower*.062
        rb=2.18-upper*.062
        m.round(x,y,z,[(lower,ra,ra),(upper,rb,rb)],16,key)
    m.round(x,y,z,[(10.82,1.42,1.42),(11.10,1.22,1.22),(12.76,1.22,1.22)],12,"glass")
    m.round(x,y,z,[(12.67,1.48,1.48),(13.91,.14,.14),(14.08,.08,.08)],12,"roof")
    for i in range(12):
        a=i*math.tau/12
        m.box(x+1.19*math.cos(a),y+1.19*math.sin(a),z+11.9,.10,.10,1.7,"beam",a)
    for a in [-1.4,0,1.5]:
        for floor in [3.6,7.6]:
            r=2.18-floor*.062
            m.box(x+r*math.cos(a),y+r*math.sin(a),z+floor,.16,.59,1.05,"dark",a)
    m.object("Farol da enseada-col",HARBOR)
    for index,(bx,by,angle) in enumerate([(-11.1,86.2,.31),(11.7,91.5,-.33)],1):
        hull=Mesh()
        hull.round(0,0,0,[(-.30,.28,1.06),(-.12,.67,1.86),(.26,.88,2.34),(.45,.92,2.46)],18,"wood")
        hull.round(0,0,0,[(.455,.93,2.46),(.50,.94,2.47)],18,"warm")
        hull.round(0,0,0,[(.501,.77,1.97),(.503,.80,2.04)],18,"dark")
        for yy in [-.84,.12,1.02]:
            hull.box(0,yy,.55,1.48,.23,.101,"warm")
        boat=hull.object(f"Bote {index}",HARBOR,origin=(bx,by,0))
        boat.rotation_euler.z=angle

harbor_landmarks()

def cow(name,x,y,yaw):
    m=Mesh()
    m.ball(0,0,1.26,.61,1.02,.63,"white",14)
    for dx,dy,z,w,d,h in [(.49,-.23,1.39,.15,.43,.40),(-.49,.28,1.43,.14,.44,.37),
                          (.43,.46,1.65,.20,.31,.23),(-.30,-.52,1.69,.22,.32,.22)]:
        m.ball(dx,dy,z,w,d,h,"dark",9)
    m.ball(0,-.88,1.62,.39,.44,.39,"white")
    m.ball(0,-1.22,1.48,.34,.25,.20,"rose")
    for dx in [-1,1]:
        m.ball(dx*.36,-.88,1.77,.21,.13,.077,"dark")
        m.beam((dx*.24,-.87,1.88),(dx*.31,-.85,2.12),.089,"frame")
        m.ball(dx*.227,-1.107,1.70,.049,.043,.059,"dark")
        for dy in [-.56,.59]:
            m.beam((dx*.37,dy,.98),(dx*.37,dy,.18),.184,"white")
            m.box(dx*.37,dy,.135,.20,.235,.17,"dark")
    m.beam((0,.86,1.50),(.09,1.23,.72),.049,"dark")
    ob=m.object(name,GARDEN,origin=(x,y,height(x,y)-.05))
    ob.rotation_euler.z=yaw

for i,(x,y,a) in enumerate([(-12,-51,-.64),(-18,-49,.62),(-14,-58,.13),(10,-51,-.30),(14,-55,.85)]):
    cow(f"Vaca {i+1:02d}",x,y,a)

def lake():
    m=Mesh()
    m.add([(-1100,-1100,0), (1100,-1100,0),(1100,1100,0),(-1100,1100,0)],[(0,1,2,3)],"blue")
    ob=m.object("Oceano · render do Blender",HARBOR)
    water=bpy.data.materials.new("Água azul costeira")
    water.use_nodes=True
    tree=water.node_tree
    p=tree.nodes.get("Principled BSDF")
    p.inputs["Roughness"].default_value=.36
    coord=tree.nodes.new("ShaderNodeTexCoord")
    tex=tree.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value=.35
    tex.inputs["Detail"].default_value=4
    tex.inputs["Roughness"].default_value=.61
    tree.links.new(coord.outputs["Object"],tex.inputs["Vector"])
    ramp=tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position=.25
    ramp.color_ramp.elements[0].color=tint("2169a8")+(1,)
    ramp.color_ramp.elements[1].position=.80
    ramp.color_ramp.elements[1].color=tint("56b9d6")+(1,)
    tree.links.new(tex.outputs["Fac"],ramp.inputs[0])
    tree.links.new(ramp.outputs[0],p.inputs["Base Color"])
    bump=tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value=.21
    bump.inputs["Distance"].default_value=.11
    tree.links.new(tex.outputs["Fac"],bump.inputs["Height"])
    tree.links.new(bump.outputs[0],p.inputs["Normal"])
    ob.data.materials[0]=water
    return ob

water=lake()
with bpy.data.libraries.load(str(ROOT/"blender/thousand-sunny-mar-natural.blend"),link=False) as (orig,dest):
    dest.worlds=orig.worlds[:1]
scene.world=dest.worlds[0]

def camera(name,place,target,lens):
    cam=bpy.data.cameras.new(name)
    cam.lens=lens
    cam.clip_end=1600
    obj=bpy.data.objects.new(name,cam)
    VIEWS.objects.link(obj)
    obj.location=place
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    return obj

scene.camera=camera("Estrada do moinho",(-3,-72,height(-3,-72)+2.5),(4,-27,12.0),25)
camera("Mapa aéreo do porto",(95,155,146),(0,8,3),38)
sun=bpy.data.lights.new("Sol de verão","SUN")
sun.energy=2.3
sun.angle=.065
light=bpy.data.objects.new("Sol de verão",sun)
VIEWS.objects.link(light)
light.rotation_euler=(-Vector((-85,-95,118))).to_track_quat("-Z","Y").to_euler()
scene.render.engine="CYCLES"
scene.cycles.samples=24
scene.cycles.use_denoising=False
scene.render.resolution_x=1360
scene.render.resolution_y=850
scene.render.resolution_percentage=100
scene.view_settings.view_transform="Standard"
scene.view_settings.look="None"
scene.view_settings.exposure=-.26
scene.render.filepath="//foosha-estrada.png"
scene.frame_end=240
for rotor in rotors:
    for frame,angle in [(1,0),(241,math.tau)]:
        rotor.rotation_euler.y=angle
        rotor.keyframe_insert("rotation_euler",index=1,frame=frame)
    action=rotor.animation_data.action
    if hasattr(action,"fcurves"):
        curves=action.fcurves
    else:  # Blender 5: curvas ficam no channelbag da camada da ação
        from bpy_extras import anim_utils
        curves=anim_utils.action_get_channelbag_for_slot(action,rotor.animation_data.action_slot).fcurves
    for curve in curves:
        for point in curve.keyframe_points:
            point.interpolation="LINEAR"
scene.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"blender/foosha-village.blend"),compress=True)
for ob in scene.objects:
    if ob.type=="MESH" and ob!=water:
        ob.select_set(True)
        ob.data.materials[0]=EXPORT_PAINT
bpy.ops.export_scene.gltf(filepath=str(OUT/"vila.glb"),export_format="GLB",use_selection=True,
                         export_animations=False,export_morph=False,export_vertex_color="ACTIVE")
print("Foosha Village exportada",flush=True)
