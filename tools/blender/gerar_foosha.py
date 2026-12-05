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
    "dark":"3b2a24","blue":"98c3c8","violet":"c6acd0",
    "shutter":"4f8a6a","shutter2":"3f6f9a","shutter3":"a8553c","bush":"4f9a3c","bush2":"2f7550",
    "flower_r":"e0484a","flower_p":"ef8fb8","flower_y":"f6d24a","brick":"b5674a","cloth":"f4efe2"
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

def window(m,x,y,z,w,h,shutter=None,flowers=False):
    m.box(x,y,z,w+.17,.14,h+.17,"dark")
    # Moldura 3D saltada.
    for dx in [-w/2-.13,w/2+.13]:
        m.box(x+dx,y-.13,z,.13,.20,h+.40,"frame")
    m.box(x,y-.13,z+h/2+.16,w+.46,.22,.14,"frame")
    if shutter:
        # Venezianas abertas, levemente viradas para fora.
        for side in [-1,1]:
            cx=x+side*(w/2+.20+w*.25)
            m.box(cx,y-.16,z,w*.5,.06,h+.12,shutter,side*.18)
            for k in range(5):
                m.box(cx,y-.20,z-h*.4+k*h*.2,w*.44,.03,.035,"dark",side*.18)
    if flowers:
        # Floreira sob o parapeito.
        m.box(x,y-.34,z-h/2-.32,w+.20,.32,.24,"wood")
        for k in range(7):
            fx=x-w/2+k*w/6
            m.ball(fx,y-.36,z-h/2-.15,.15,.13,.12,"bush",6)
            m.ball(fx+.05,y-.45,z-h/2-.08,.075,.07,.07,["flower_r","flower_p","flower_y"][k%3],5)
    m.box(x,y-.085,z,w,.065,h,"glass")
    for dx in [-w/2,0,w/2]:
        m.box(x+dx,y-.145,z,.069,.07,h+.06,"frame")
    for dz in [-h/2,0,h/2]:
        m.box(x,y-.146,z+dz,w+.03,.074,.065,"frame")
    m.box(x,y-.14,z-h/2-.11,w+.27,.37,.13,"stone")

detalhes=random.Random(77)  # sorteios só dos detalhes novos

def house_details(m,w,d,h,wall,roof,floors,chao,name):
    """Porta funda, rodapé de pedras irregulares, arbustos e varal."""
    yf=-d/2
    # Portal saltado: ombreiras, verga, degrau e marquise com mãos-francesas.
    for dx in [-.84,.84]:
        m.box(dx,yf-.20,2.42,.26,.30,2.3,"frame")
    m.box(0,yf-.22,3.6,2.0,.34,.24,"frame")
    gz=chao(0,yf-.7)
    m.box(0,yf-.55,max(gz,0)+ (1.35-max(gz,0))/2,1.9,.75,max(.2,1.35-max(gz,0)),"stone")
    m.add([(-1.25,yf-.02,4.12),(1.25,yf-.02,4.12),(1.25,yf-1.05,3.78),(-1.25,yf-1.05,3.78)],[(0,1,2,3),(3,2,1,0)],roof,.05)
    for dx in [-1.05,1.05]:
        m.beam((dx,yf-.05,3.45),(dx,yf-.95,3.80),.09,"beam")
    # Rodapé de pedras irregulares encostadas na base.
    perimetro=[]
    for i in range(int(w/.55)):
        px=-w/2+(i+.5)*w/int(w/.55)
        perimetro += [(px,-d/2-.12),(px,d/2+.12)]
    for i in range(int(d/.55)):
        py=-d/2+(i+.5)*d/int(d/.55)
        perimetro += [(-w/2-.12,py),(w/2+.12,py)]
    for px,py in perimetro:
        if abs(px)<1.1 and py<0:
            continue
        g=chao(px,py)
        r=rng.uniform(.22,.42)
        m.ball(px+rng.uniform(-.1,.1),py,g+r*.35,r*1.25,r,r*.85,
               blend(color("stone"),color("mortar"),rng.random()),7)
    # Arbustos encostados nas paredes.
    for k in range(rng.randint(3,6)):
        lado=rng.choice([0,1,2,3])
        if lado==0:
            px,py=rng.choice([-1,1])*rng.uniform(1.3,w/2),-d/2-.45
        elif lado==1:
            px,py=rng.uniform(-w/2,w/2),d/2+.45
        else:
            px,py=(w/2+.45)*(1 if lado==2 else -1),rng.uniform(-d/2,d/2)
        g=chao(px,py)
        r=rng.uniform(.45,.8)
        tom=rng.choice(["bush","bush2"])
        m.ball(px,py,g+r*.55,r*1.2,r,r*.9,tom,9)
        m.ball(px+r*.5,py,g+r*.75,r*.7,r*.6,r*.6,tom,8)
        if rng.random()<.5:
            for f in range(4):
                a=rng.uniform(0,math.tau)
                m.ball(px+math.cos(a)*r*.8,py+math.sin(a)*r*.6,g+r*1.05,.08,.08,.07,rng.choice(["flower_r","flower_p","flower_y","white"]),5)
    # Varal nos fundos de uma a cada três casas.
    if sum(map(ord,name))%3==1:
        ya=d/2+2.2
        pontos=[(-w/2+.4,ya),(w/2-.4,ya)]
        topos=[]
        for px,py in pontos:
            g=chao(px,py)
            m.beam((px,py,g-.2),(px,py,g+2.2),.11,"wood")
            topos.append((px,py,g+2.15))
        m.beam(topos[0],topos[1],.025,"dark")
        n=int(w/1.1)
        for i in range(n):
            t=(i+.6)/(n+.2)
            px=topos[0][0]+(topos[1][0]-topos[0][0])*t
            pz=topos[0][2]+(topos[1][2]-topos[0][2])*t-.05*math.sin(t*math.pi)
            cor=rng.choice(["cloth","flower_r","blue","yellow","white","shutter2"])
            m.box(px,ya,pz-.38,.62,.03,.72,cor,rng.uniform(-.05,.05))

def house(name,x,y,w,d,h,wall,roof,yaw=0,floors=1):
    global rng
    m=Mesh()
    z=min(height(x+dx,y+dy) for dx in [-w/2,w/2] for dy in [-d/2,d/2])-.35
    cs,sn=math.cos(yaw),math.sin(yaw)
    def chao(px,py):
        return height(x+px*cs-py*sn,y+px*sn+py*cs)-z
    shutter=detalhes.choice(["shutter","shutter2","shutter3"])
    principal=rng
    rng=detalhes
    house_details(m,w,d,h,wall,roof,floors,chao,name)
    rng=principal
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
            window(m,ix*w*.30,-d/2-.055,2.53+floor*2.24,min(w*.19,1.18),.91,shutter,floor==0 and detalhes.random()<.75)
    if floors==2:
        m.box(0,-d/2-.11,3.74,w,.13,.19,"beam")
        window(m,0,-d/2-.055,4.77,.76,.90,shutter,True)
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
    rng,principal=detalhes,rng
    # Caibros aparentes sob os beirais laterais.
    for side in [-1,1]:
        count=max(3,round(span/1.1))
        for i in range(count+1):
            yy=-span/2+.15+i*(span-.3)/count
            za=e+r+.2-(r+.31)*(w/2)/half-.16
            m.beam((side*(w/2-.05),yy,za),(side*(half+.06),yy,e-.24),.12,"beam",.16)
    tipo=sum(map(ord,name))%3
    cx,cy,cz=-w*.20,d*.22,e+r*.76
    if tipo==0:
        m.box(cx,cy,cz,.66,.69,2,"stone")
        m.box(cx,cy,cz+1,.85,.85,.16,"mortar")
    elif tipo==1:
        m.round(cx,cy,cz-1,[(0,.40,.40),(2.3,.36,.36)],10,"brick")
        m.round(cx,cy,cz-1,[(2.3,.48,.48),(2.48,.48,.48),(2.5,.30,.30)],10,"mortar")
        m.box(cx,cy,cz+1.72,.75,.75,.07,"iron")
        for dx in [-.3,.3]:
            m.beam((cx+dx,cy-.3,cz+1.5),(cx+dx,cy-.3,cz+1.72),.04,"iron")
    else:
        m.box(cx,cy,cz+.2,.58,.86,2.4,"brick")
        m.box(cx,cy,cz+1.45,.72,1.0,.14,"mortar")
        for dy in [-.2,.2]:
            m.round(cx,cy+dy,cz+1.5,[(0,.12,.12),(.42,.10,.10),(.46,.13,.13)],8,"tile")
    rng=principal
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

# Bar (tools/blender/editar_bar.py → bar.glb): procura um terreno livre na beira
# de uma estrada, perto do porto, com a fachada (-Y local) virada para a estrada.
BAR_L,BAR_P=14.5,11.0
def ponto_na_estrada(x,y):
    melhor=None
    for ax,ay,dx,dy in SEGMENTS:
        t=max(0,min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)))
        px,py=ax+dx*t,ay+dy*t
        d=math.hypot(x-px,y-py)
        if melhor is None or d<melhor[0]:
            melhor=(d,px,py)
    return melhor
bar_local=None
for raio in range(0,70,2):
    for k in range(max(1,raio*2)):
        a=k*math.tau/max(1,raio*2)
        x,y=4+raio*math.cos(a),48+raio*math.sin(a)
        d,px,py=ponto_na_estrada(x,y)
        if not 8<d<14:
            continue
        r=math.hypot(BAR_L,BAR_P)/2+1
        if any(coast(x+rr*math.cos(b),y+rr*math.sin(b))>-.12 for rr in (r,r+6) for b in [i*math.tau/16 for i in range(16)]):
            continue
        if any(math.hypot(x-h[1],y-h[2])<8.2+max(h[3],h[4])*.55 for h in houses):
            continue
        if any(math.hypot(x-mx,y-my)<r+5 for mx,my in [(18,-40),(-32,14),(36,10),(42,-23),(-16,48)]):
            continue
        alturas=[height(x+dx,y+dy) for dx in (-7,0,7) for dy in (-5.5,0,5.5)]
        if max(alturas)-min(alturas)>3.0:
            continue
        yaw=math.atan2(px-x,-(py-y))
        bar_local=(x,y,min(alturas)+.15,yaw)
        break
    if bar_local:
        break
bx,by,bz,byaw=bar_local
print("Bar em",round(bx,1),round(by,1),flush=True)
(OUT/"bar.json").write_text(json.dumps({"x":round(bx,2),"y":round(bz,2),"z":round(-by,2),"giro":round(byaw,3)}))
# Reserva a área para árvores, grama, adereços e vacas não nascerem dentro.
houses.append(("Bar",bx,by,BAR_L+2,BAR_L+2,0,"cream","roof",byaw,1))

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
    # Tufos baixos no pasto aberto, mais altos na beira das estradas e das casas.
    beira=1-smooth(2.8,6.5,road_distance(x,y))
    perto_de_casa=any(abs(x-k[1])<k[3]*.53+2.2 and abs(y-k[2])<k[4]*.53+2.2 for k in houses)
    alto=max(beira,.7 if perto_de_casa else 0)
    for j in range(3):
        angle=grass_rng.uniform(0,math.tau)
        h=grass_rng.uniform(.10,.24)*(1+1.6*alto)
        width=grass_rng.uniform(.035,.06)*(1+.4*alto)
        lean=grass_rng.uniform(.05,.14)*(1+alto)
        ax,ay=math.cos(angle),math.sin(angle)
        start=len(grass.vertices)
        tip=blend(tint("728d36"),tint("b0ca65"),.6*ground_tone+.4*grass_rng.random())
        root=blend(tint("314a21"),tint("5c792c"),ground_tone)
        # Lâmina larga na base, 4 segmentos e ponta arredondada (sem serrilhado).
        for t,w in [(0,1),(.3,.92),(.6,.74),(.85,.45),(1,.12)]:
            for side in [-1,1]:
                edge=width*w*side
                grass.vertices.append((x+ax*lean*t*t-ay*edge,y+ay*lean*t*t+ax*edge,z+h*t))
                grass.colors.append(blend(root,tip,t**.62)+(1,))
                blade_uv.append(((side+1)*.5,t))
        for level in range(4):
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


# ------------------------------------------------------------ adereços
# Barris, caixotes, pedras, mato alto, placas, lampiões e bancos.
PROPS=collection("07 · Adereços das estradas e do porto")
aderecos=Mesh()
mato=Mesh()
pr=random.Random(515)

def barril(m,x,y,z,s=1.0):
    m.round(x,y,z,[(0,.36*s,.36*s),(.45*s,.43*s,.43*s),(.9*s,.36*s,.36*s)],12,"warm",True)
    for hh in [.12,.45,.78]:
        m.round(x,y,z,[(hh*s-.035,(.37+.06*math.sin(hh*math.pi))*s+.01,(.37+.06*math.sin(hh*math.pi))*s+.01),
                       (hh*s+.035,(.37+.06*math.sin(hh*math.pi))*s+.01,(.37+.06*math.sin(hh*math.pi))*s+.01)],12,"iron")
    m.round(x,y,z,[(.9*s,.33*s,.33*s),(.91*s,.30*s,.30*s)],12,"wood")

def caixote(m,x,y,z,s,yaw):
    m.box(x,y,z+s/2,s,s,s,"warm",yaw)
    cs,sn=math.cos(yaw),math.sin(yaw)
    for ox,oy in [(-s/2,-s/2),(s/2,-s/2),(s/2,s/2),(-s/2,s/2)]:
        m.box(x+ox*cs-oy*sn,y+ox*sn+oy*cs,z+s/2,.08,.08,s+.02,"beam",yaw)
    for oz in [.04,s-.04]:
        m.box(x,y,z+oz,s+.04,s+.04,.07,"beam",yaw)

def pedra(m,x,y,s):
    z=height(x,y)
    m.ball(x,y,z+.1*s,.6*s,.45*s,.38*s,blend(color("stone"),color("mortar"),pr.random()),7)
    if pr.random()<.6:
        m.ball(x+.45*s,y+.2*s,z+.05*s,.3*s,.26*s,.22*s,"stone",6)

def tufo(m,x,y,s):
    z=height(x,y)-.05
    for k in range(9):
        a=k*math.tau/9+pr.uniform(-.3,.3)
        hgt=pr.uniform(.55,1.0)*s
        lean=pr.uniform(.12,.3)*s
        bx,by=x+math.cos(a)*.08,y+math.sin(a)*.08
        tip=(bx+math.cos(a)*lean,by+math.sin(a)*lean,z+hgt)
        lx,ly=-math.sin(a)*.07*s,math.cos(a)*.07*s
        cor=pr.choice(["bush","bush2","leaf","grass"])
        m.add([(bx-lx,by-ly,z),(bx+lx,by+ly,z),tip],[(0,1,2),(2,1,0)],cor,.1)

def placa(m,x,y,yaw):
    z=height(x,y)
    m.beam((x,y,z-.3),(x,y,z+1.9),.13,"beam")
    cs,sn=math.cos(yaw),math.sin(yaw)
    for k,(oz,ln) in enumerate([(1.62,1.1),(1.25,.95)]):
        dx=.42*(1 if k==0 else -1)
        m.box(x+dx*cs,y+dx*sn,z+oz,ln,.07,.26,"warm",yaw+(.1 if k else -.08))

def lampiao(m,x,y):
    z=height(x,y)
    m.round(x,y,z,[(0,.17,.17),(.25,.13,.13),(.3,.08,.08),(3.0,.06,.06)],8,"iron")
    m.beam((x,y,z+2.95),(x+.55,y,z+2.95),.06,"iron")
    m.beam((x+.5,y,z+2.95),(x+.5,y,z+2.7),.03,"iron")
    m.box(x+.5,y,z+2.45,.28,.28,.36,"glass")
    m.round(x+.5,y,z+2.62,[(0,.22,.22),(.18,.04,.04)],4,"iron")
    m.box(x+.5,y,z+2.25,.32,.32,.05,"iron")
    LAMPIOES.append((round(x+.5,2),round(z+2.45,2),round(-y,2)))

def banco(m,x,y,yaw):
    z=height(x,y)
    cs,sn=math.cos(yaw),math.sin(yaw)
    m.box(x,y,z+.48,1.7,.48,.08,"warm",yaw)
    m.box(x-.22*sn,y+.22*cs,z+.85,1.7,.07,.32,"warm",yaw)
    for ox in [-.7,.7]:
        m.box(x+ox*cs,y+ox*sn,z+.22,.10,.44,.48,"beam",yaw)

LAMPIOES=[]
def livre(x,y,folga=1.6):
    if coast(x,y)>-.06:
        return False
    return not any(abs(x-k[1])<k[3]*.62+folga and abs(y-k[2])<k[4]*.62+folga for k in houses)

for route in ROUTES:
    for (ax,ay),(bx,by) in zip(route,route[1:]):
        comp=math.hypot(bx-ax,by-ay)
        nx,ny=-(by-ay)/comp,(bx-ax)/comp
        passos=int(comp/4.5)
        for i in range(passos):
            t=(i+pr.uniform(.2,.8))/max(passos,1)
            lado=pr.choice([-1,1])
            off=pr.uniform(3.0,3.8)
            x,y=ax+(bx-ax)*t+nx*off*lado,ay+(by-ay)*t+ny*off*lado
            if road_distance(x,y)<2.6 or not livre(x,y):
                continue
            sorteio=pr.random()
            if sorteio<.42:
                tufo(mato,x,y,pr.uniform(.8,1.3))
            elif sorteio<.62:
                pedra(aderecos,x,y,pr.uniform(.6,1.2))
                tufo(mato,x+.6,y-.4,.8)
            elif sorteio<.70:
                banco(aderecos,x,y,math.atan2(by-ay,bx-ax)+(math.pi if lado>0 else 0))
            elif sorteio<.74:
                placa(aderecos,x,y,math.atan2(by-ay,bx-ax))
        # Lampiões a cada ~16 m, no mesmo lado.
        for i in range(int(comp/16)):
            t=(i+.5)/max(int(comp/16),1)
            x,y=ax+(bx-ax)*t+nx*3.1,ay+(by-ay)*t+ny*3.1
            if road_distance(x,y)>2.6 and livre(x,y):
                lampiao(aderecos,x,y)

# Barris e caixotes junto das fachadas e na entrada do cais.
for k in houses:
    if pr.random()<.45:
        _,hx,hy,w,d,_,_,_,yaw,_=k
        cs,sn=math.cos(yaw),math.sin(yaw)
        px,py=w/2+.75,-d/2+.9
        x,y=hx+px*cs-py*sn,hy+px*sn+py*cs
        if road_distance(x,y)>1.8:
            z=height(x,y)
            if pr.random()<.5:
                barril(aderecos,x,y,z-.05)
                barril(aderecos,x+.5*sn,y-.5*cs+.3,z-.05,.85)
            else:
                caixote(aderecos,x,y,z-.05,.75,yaw)
                caixote(aderecos,x,y,z+.7,.6,yaw+.3)
for x,y in [(3.4,63.5),(4.3,64.6),(-3.6,63.2)]:
    barril(aderecos,x,y,height(x,y)-.05)
for x,y,zz,s,a in [(3.6,61.8,0,.8,.2),(3.6,61.8,.8,.62,.6),(-3.8,61.7,0,.7,-.3)]:
    caixote(aderecos,x,y,height(x,y)-.05+zz,s,a)
for x,y,a in [(5.2,60.5,1.6)]:
    banco(aderecos,x,y,a)
placa(aderecos,-3.0,60.2,0)
aderecos.object("Adereços-col",PROPS)
mato.object("Mato alto",PROPS)
(OUT/"lampioes.json").write_text(json.dumps(LAMPIOES))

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

# As vacas agora são o modelo godot/assets/vaca.glb (vacas.gd); aqui só se
# escolhem os pastos: grama aberta, longe de estradas, casas e da costa.
VACAS=[]
pasto=random.Random(808)
grupos=[(-14,-53,5),(12,-53,3),(-40,-8,3),(45,-8,3),(-50,28,2),(42,30,2),(-6,72,2),(30,66,2),(-58,60,2),(55,55,2)]
for gx,gy,quantas in grupos:
    for k in range(quantas):
        for _ in range(60):
            x,y=gx+pasto.uniform(-7,7),gy+pasto.uniform(-7,7)
            if coast(x,y)>-.12 or road_distance(x,y)<4 or not livre(x,y,3):
                continue
            if any(math.hypot(x-v["x"],-y-v["z"])<3.2 for v in VACAS):
                continue
            VACAS.append({"x":round(x,2),"y":round(height(x,y),2),"z":round(-y,2),"giro":round(pasto.uniform(0,math.tau),2)})
            break
(OUT/"vacas.json").write_text(json.dumps(VACAS))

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
