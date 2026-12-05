"""Prepara o bar (modelo enviado) para Foosha Village.

Na raiz do projeto (o .glb de entrada já sem compressão meshopt):
  blender -b --factory-startup -P tools/blender/editar_bar.py -- entrada.glb

- Gira a fachada (placa do bar) para -Y, o mesmo lado da porta das casas.
- Escala para ~14 m de largura e põe a origem no chão, no centro.
- Reduz a malha (decimate) para ~45 mil triângulos.
- Acrescenta alicerce de pedra (encobre o desnível do terreno) e degraus.
- Caixa de colisão "Bar-colonly" (o Godot cria só a colisão).
Saída: godot/assets/foosha/bar.glb
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
entrada = sys.argv[sys.argv.index("--") + 1]
LARGURA = 14.0

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=entrada)
bar = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
bar.name = "Bar"
bpy.context.view_layer.objects.active = bar
bar.select_set(True)
bar.rotation_mode = "XYZ"            # o importador glTF usa quatérnio
bar.rotation_euler.z = -math.pi / 2          # placa estava em +X
escala = LARGURA / max(bar.dimensions.x, bar.dimensions.y)
bar.scale = (escala,) * 3
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
cantos = [v.co.copy() for v in bar.data.vertices]
minimo = Vector((min(c.x for c in cantos), min(c.y for c in cantos), min(c.z for c in cantos)))
maximo = Vector((max(c.x for c in cantos), max(c.y for c in cantos), max(c.z for c in cantos)))
centro = (minimo + maximo) / 2
for v in bar.data.vertices:
    v.co -= Vector((centro.x, centro.y, minimo.z))
dec = bar.modifiers.new("reduzir", "DECIMATE")
dec.ratio = 0.3
bpy.ops.object.modifier_apply(modifier="reduzir")
largura_x = maximo.x - minimo.x
fundo_y = maximo.y - minimo.y
print("BAR", round(largura_x, 2), round(fundo_y, 2), round(maximo.z - minimo.z, 2),
      "tris", sum(len(p.vertices) - 2 for p in bar.data.polygons))


def material(nome, cor):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = cor
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    return m


def caixa(nome, centro, tamanho, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=centro)
    o = bpy.context.active_object
    o.name = nome
    o.scale = tamanho
    bpy.ops.object.transform_apply(scale=True)
    if mat:
        o.data.materials.append(mat)
    return o


pedra = material("Pedra do alicerce", (0.55, 0.47, 0.40, 1))
madeira = material("Degraus", (0.42, 0.27, 0.16, 1))
# Alicerce: 3 m para baixo, um pouco maior que a planta, com rodapé de pedras.
caixa("Alicerce", (0, 0, -1.45), (largura_x + .5, fundo_y + .5, 3.0), pedra)
for i in range(int(largura_x / .9)):
    for lado in (-1, 1):
        x = -largura_x / 2 + (i + .5) * largura_x / int(largura_x / .9)
        caixa(f"Pedra{i}{lado}", (x, lado * (fundo_y / 2 + .3), .05), (.8, .35, .32 + .1 * (i % 3)), pedra)
for k in range(3):
    caixa(f"Degrau{k}", (0, -fundo_y / 2 - .55 - k * .4, -.15 - k * .25), (3.2, .5, .3), madeira)
col = caixa("Bar-colonly", (0, 0, (maximo.z - minimo.z) / 2 - .5), (largura_x * .95, fundo_y * .95, maximo.z - minimo.z + 1), None)

for o in bpy.context.scene.objects:
    o.select_set(o.type == "MESH")
bpy.ops.export_scene.gltf(filepath=str(ROOT / "godot/assets/foosha/bar.glb"), export_format="GLB",
                          use_selection=True, export_animations=False)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "blender/bar.blend"), compress=True)
print("Bar exportado", flush=True)
