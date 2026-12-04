"""Gera árvores folhosas realistas para Foosha Village.

Na raiz do projeto: blender -b --factory-startup -P tools/blender/gerar_arvores.py

Cada variação tem tronco com raízes, galhos ramificados em três níveis
(malha com UV para a casca) e folhagem em cartões cruzados com textura de
folhas recortadas. As normais da folhagem apontam para fora da copa, para a
luz cair de forma macia sobre o volume inteiro.

Saídas em godot/assets/foosha/:
  arvores.glb           malhas Arvore1..Arvore4 (superfície 0 = casca, 1 = folhas)
  arvore_casca.png      textura de casca repetível
  arvore_folhas.png     atlas 2x2 de ramos com folhas (canal alfa recortado)
"""
import math
import random
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot/assets/foosha"
OUT.mkdir(parents=True, exist_ok=True)


# ---------------------------------------------------------------- texturas
def ruido_periodico(rng, tamanho, frequencias, escala_v=1):
    """Soma de senos com frequências inteiras: repete sem emenda."""
    y, x = np.mgrid[0:tamanho, 0:tamanho] / tamanho
    total = np.zeros((tamanho, tamanho))
    for f in frequencias:
        for _ in range(3):
            fx = rng.randint(1, f)
            fy = rng.randint(0, max(1, f // escala_v))
            fase = rng.uniform(0, math.tau)
            total += np.sin(math.tau * (fx * x + fy * y) + fase) / f
    total -= total.min()
    return total / total.max()


def textura_casca(caminho, tamanho=512):
    rng = random.Random(11)
    y, x = np.mgrid[0:tamanho, 0:tamanho] / tamanho
    deforma = ruido_periodico(rng, tamanho, [2, 3, 5], 3)
    sulcos = np.abs(np.sin(math.tau * (9 * x + 0.9 * deforma)))
    sulcos = 1 - np.clip(sulcos * 3.2, 0, 1) ** 0.6           # fendas verticais
    placas = ruido_periodico(rng, tamanho, [6, 11, 17, 29], 2)
    grao = np.random.default_rng(3).random((tamanho, tamanho))
    valor = 0.55 + 0.35 * placas - 0.55 * sulcos + 0.10 * (grao - 0.5)
    valor = np.clip(valor, 0, 1)[..., None]
    escura = np.array([0.16, 0.12, 0.09])
    clara = np.array([0.52, 0.46, 0.38])
    musgo = np.array([0.33, 0.38, 0.20])
    cor = escura + (clara - escura) * valor
    mancha = ruido_periodico(rng, tamanho, [2, 4, 7], 1)[..., None]
    cor = cor + (musgo - cor) * np.clip((mancha - 0.62) * 2.2, 0, 0.55)
    salvar_png(caminho, np.concatenate([cor, np.ones((tamanho, tamanho, 1))], -1))


def textura_folhas(caminho, tamanho=1024):
    """Atlas 2x2 de tufos de folhas pintados à mão, estilo anime.

    Folhas arredondadas e pontudas em três tons chapados (sombra, meio-tom,
    luz) com a luz no alto do tufo. O shader de folhagem tinge pelo degradê
    vertical da copa; a textura só guarda o desenho e os valores.
    """
    rng = random.Random(7)
    celula = tamanho // 2
    img = np.zeros((tamanho, tamanho, 4))
    yy, xx = np.mgrid[0:celula, 0:celula].astype(float)
    tons = [np.array(c) for c in ([0.55, 0.55, 0.55], [0.78, 0.78, 0.78], [1.0, 1.0, 1.0])]
    for cy in range(2):
        for cx in range(2):
            cel = np.zeros((celula, celula, 4))
            centro = Vector((celula * 0.5, celula * 0.52))
            folhas = []
            for i in range(70):
                ang_pos = rng.uniform(0, math.tau)
                raio = celula * 0.36 * math.sqrt(rng.random())
                p = centro + Vector((math.cos(ang_pos), math.sin(ang_pos))) * raio
                ang = ang_pos + rng.uniform(-0.6, 0.6) if raio > celula * 0.1 else rng.uniform(0, math.tau)
                comp = celula * rng.uniform(0.13, 0.19)
                # Mais claro em cima (y pequeno), mais escuro embaixo.
                alto = 1 - p.y / celula
                tom = tons[2] if alto > 0.55 + rng.uniform(-.1, .1) else (tons[1] if alto > 0.32 + rng.uniform(-.08, .08) else tons[0])
                folhas.append((p, ang, comp, comp * rng.uniform(0.42, 0.55), tom))
            folhas.sort(key=lambda f: f[0].y)                 # de trás (alto) para a frente
            for p, ang, comp, larg, tom in folhas:
                d = np.stack([xx - p.x, yy - p.y], -1)
                u = d[..., 0] * math.cos(ang) + d[..., 1] * math.sin(ang)
                v = -d[..., 0] * math.sin(ang) + d[..., 1] * math.cos(ang)
                t = u / comp
                meia = larg * np.sin(np.pi * np.clip(t, 0, 1)) ** 0.55
                dentro = (t > -0.02) & (t < 1) & (np.abs(v) < meia)
                borda = (np.abs(v) > meia * 0.78) & dentro
                cor = np.broadcast_to(tom, (celula, celula, 3)).copy()
                cor[borda] *= 0.82                             # traço de contorno da folha
                cel[dentro, :3] = cor[dentro]
                cel[dentro, 3] = 1
            img[cy * celula:(cy + 1) * celula, cx * celula:(cx + 1) * celula] = cel
    cor = img[..., :3].copy()
    vazio = img[..., 3] < 0.5
    for _ in range(6):
        vizinho = np.maximum.reduce([np.roll(cor, s, a) for a in (0, 1) for s in (-2, 2)])
        cor[vazio] = vizinho[vazio]
    img[..., :3] = cor
    salvar_png(caminho, img)


def salvar_png(caminho, rgba):
    altura, largura = rgba.shape[:2]
    imagem = bpy.data.images.new(caminho.stem, largura, altura, alpha=True)
    imagem.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    imagem.filepath_raw = str(caminho)
    imagem.file_format = "PNG"
    imagem.save()
    return imagem


# ---------------------------------------------------------------- galhos
class Galho:
    def __init__(self, pontos, raios, nivel):
        self.pontos, self.raios, self.nivel = pontos, raios, nivel


def crescer(rng, inicio, direcao, comprimento, raio, nivel, galhos, folhas, estilo):
    segmentos = max(3, int(9 - nivel * 2))
    pontos, raios = [inicio.copy()], [raio]
    p, d = inicio.copy(), direcao.normalized()
    for s in range(1, segmentos + 1):
        t = s / segmentos
        desvio = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.4, 0.6))) * estilo["torcao"]
        d = (d + desvio + Vector((0, 0, estilo["fototropismo"] * (0.4 + nivel * 0.3))) -
             Vector((0, 0, estilo["peso"] * nivel * t))).normalized()
        p = p + d * (comprimento / segmentos)
        pontos.append(p.copy())
        raios.append(max(raio * (1 - t * 0.72), 0.012))
    galhos.append(Galho(pontos, raios, nivel))

    if nivel >= estilo["niveis"] - 1:
        for k in range(1, len(pontos)):
            if k / len(pontos) > (0.25 if nivel >= estilo["niveis"] else 0.6):
                folhas.append((pontos[k], d))
    if nivel >= estilo["niveis"]:
        return
    filhos = estilo["filhos"][nivel]
    for f in range(filhos):
        t = rng.uniform(estilo["inicio_ramos"][nivel], 0.97)
        k = min(int(t * segmentos), segmentos - 1)
        base = pontos[k].lerp(pontos[k + 1], t * segmentos - k)
        eixo = (pontos[k + 1] - pontos[k]).normalized()
        giro = f * 2.39996 + rng.uniform(-0.4, 0.4)              # ângulo áureo
        lateral = eixo.orthogonal().normalized()
        lateral.rotate(Matrix.Rotation(giro, 3, eixo))
        abertura = math.radians(rng.uniform(*estilo["abertura"][nivel]))
        nova = (eixo * math.cos(abertura) + lateral * math.sin(abertura)).normalized()
        escala = estilo["encurta"][nivel] * (1.15 - 0.45 * t)
        r = min(raios[k] * 0.68, raio * 0.58)
        crescer(rng, base, nova, comprimento * escala, r, nivel + 1, galhos, folhas, estilo)


def malha_da_arvore(nome, semente, estilo):
    rng = random.Random(semente)
    galhos, folhas = [], []
    crescer(rng, Vector((0, 0, -0.25)), Vector((rng.uniform(-.08, .08), rng.uniform(-.08, .08), 1)),
            estilo["altura_tronco"], estilo["raio"], 0, galhos, folhas, estilo)

    verts, faces, uvs, mats = [], [], [], []
    for g in galhos:
        lados = 10 if g.nivel == 0 else (7 if g.nivel == 1 else 5)
        anel_anterior, comprimento = None, 0.0
        for i, (p, r) in enumerate(zip(g.pontos, g.raios)):
            if i:
                comprimento += (p - g.pontos[i - 1]).length
            eixo = (g.pontos[min(i + 1, len(g.pontos) - 1)] - g.pontos[max(i - 1, 0)]).normalized()
            a = eixo.orthogonal().normalized()
            b = eixo.cross(a)
            anel = []
            for j in range(lados + 1):
                ang = j / lados * math.tau
                rr = r
                if g.nivel == 0 and i <= 1:                       # raízes na base do tronco
                    rr *= 1 + (0.55 - i * 0.4) * max(0, math.cos(ang * 5 + semente)) ** 2
                verts.append(p + (a * math.cos(ang) + b * math.sin(ang)) * rr)
                uvs.append((j / lados * max(1, round(r * 14)) / 2, comprimento / 0.9))
                anel.append(len(verts) - 1)
            if anel_anterior:
                for j in range(lados):
                    faces.append((anel_anterior[j], anel_anterior[j + 1], anel[j + 1], anel[j]))
                    mats.append(0)
            anel_anterior = anel

    # Copa anime: aglomerados (tufos) de cartões sobre esferas nas pontas dos
    # galhos. As normais vêm de um elipsoide liso envolvendo a copa toda
    # (transferência de normais), então a luz cai como num volume só.
    centro = sum((p for p, _ in folhas), Vector()) / max(len(folhas), 1)
    raio_copa = max(((p - centro) * Vector((1, 1, 1.3))).length for p, _ in folhas) + estilo["folha"] * 0.9
    normais = {}
    tamanho = estilo["folha"]
    tufos = folhas[::max(1, len(folhas) // estilo.get("tufos", 16))]
    for p, d in tufos:
        r_tufo = tamanho * rng.uniform(1.0, 1.35)
        for _ in range(estilo.get("cartoes_por_tufo", 22)):
            # Ponto na superfície do tufo, mais denso na metade de fora.
            dirx = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            fora_copa = (p - centro).normalized()
            if dirx.dot(fora_copa) < -0.3:
                dirx = -dirx
            q = p + dirx * r_tufo * rng.uniform(0.55, 1.0)
            eixo = (dirx * 0.5 + Vector((0, 0, 0.6)) + Vector((rng.uniform(-.4, .4), rng.uniform(-.4, .4), 0))).normalized()
            lado = eixo.cross(dirx + Vector((0.01, 0.02, 0))).normalized()
            s = tamanho * rng.uniform(1.0, 1.5)
            cel = rng.randrange(4)
            u0, v0 = (cel % 2) * 0.5, (cel // 2) * 0.5
            base = q - eixo * s * 0.5
            quad = [base - lado * s * 0.5, base + lado * s * 0.5,
                    base + lado * s * 0.5 + eixo * s, base - lado * s * 0.5 + eixo * s]
            ids = []
            for k, vq in enumerate(quad):
                verts.append(vq)
                uu = (0.0, 1.0, 1.0, 0.0)[k] * 0.5 + u0
                vv = (0.0, 0.0, 1.0, 1.0)[k] * 0.5
                uvs.append((uu, 1 - (v0 + 0.5 - vv)))
                ids.append(len(verts) - 1)
                # Normal da esfera lisa da copa (elipsoide), com um toque do tufo.
                n_copa = ((vq - centro) * Vector((1, 1, 1.3))).normalized()
                n_tufo = (vq - p).normalized()
                normais[ids[-1]] = (n_copa * 0.8 + n_tufo * 0.2).normalized()
            faces.append(tuple(ids))
            mats.append(1)

    malha = bpy.data.meshes.new(nome)
    malha.from_pydata([tuple(v) for v in verts], [], faces)
    camada = malha.uv_layers.new(name="UVMap")
    for poli in malha.polygons:
        poli.material_index = mats[poli.index]
        poli.use_smooth = True
        for li in poli.loop_indices:
            camada.data[li].uv = uvs[malha.loops[li].vertex_index]
    malha.materials.append(MAT_CASCA)
    malha.materials.append(MAT_FOLHAS)
    malha.validate()
    normais_loop = []
    for loop in malha.loops:
        vi = loop.vertex_index
        normais_loop.append(tuple(normais[vi]) if vi in normais else (0, 0, 0))
    malha.update()
    try:
        malha.normals_split_custom_set(normais_loop)
    except RuntimeError:
        pass
    objeto = bpy.data.objects.new(nome, malha)
    bpy.context.scene.collection.objects.link(objeto)
    print(f"{nome}: {len(galhos)} galhos, {len(folhas)} pontos de folhagem, {len(malha.polygons)} faces", flush=True)
    return objeto


def material(nome, imagem, recorte):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = imagem
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    if recorte:
        m.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        m.use_backface_culling = False
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
casca = textura_casca(OUT / "arvore_casca.png")
folhas = textura_folhas(OUT / "arvore_folhas.png")
MAT_CASCA = material("Casca", bpy.data.images.load(str(OUT / "arvore_casca.png")), False)
MAT_FOLHAS = material("Folhas", bpy.data.images.load(str(OUT / "arvore_folhas.png")), True)

FOLHOSA = dict(niveis=3, filhos=[7, 4, 3], abertura=[(38, 62), (30, 55), (25, 50)],
               encurta=[0.62, 0.55, 0.5], inicio_ramos=[0.42, 0.2, 0.15], torcao=0.16,
               fototropismo=0.10, peso=0.05, altura_tronco=4.2, raio=0.30, folha=1.35, cartoes=3, tufos=18, cartoes_por_tufo=24)
VARIACOES = [
    ("Arvore1", 101, FOLHOSA),
    ("Arvore2", 202, dict(FOLHOSA, filhos=[8, 4, 3], abertura=[(48, 72), (32, 58), (25, 50)], altura_tronco=3.4, raio=0.34)),
    ("Arvore3", 303, dict(FOLHOSA, filhos=[6, 4, 3], abertura=[(25, 45), (25, 45), (20, 45)], altura_tronco=5.0, raio=0.27, fototropismo=0.18)),
    ("Arvore4", 404, dict(FOLHOSA, filhos=[6, 3, 3], altura_tronco=2.6, raio=0.18, folha=1.1, torcao=0.22)),
]
for nome, semente, estilo in VARIACOES:
    objeto = malha_da_arvore(nome, semente, estilo)
    objeto.select_set(True)

bpy.ops.export_scene.gltf(filepath=str(OUT / "arvores.glb"), export_format="GLB",
                          use_selection=True, export_animations=False, export_image_format="NONE")
print("Árvores exportadas", flush=True)
