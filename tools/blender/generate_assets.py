"""
Pirate Cruse - procedural asset generator for Blender.

Builds every low-poly, cel-shading-friendly model the game uses and exports
each one as a .glb into game/assets/models/.

Run it with any of:
    blender --background --python tools/blender/generate_assets.py
    python tools/blender/generate_assets.py          (with `pip install bpy`)

Conventions (important for the Godot side):
  * Characters face Blender -Y, which becomes +Z in Godot.
  * Character limbs are separate objects whose origin sits on the joint
    (shoulder / hip / neck), so Godot can animate them procedurally by
    rotating the nodes "ArmL", "ArmR", "LegL", "LegR", "Head", "Torso".
  * Colors live in the material base color; Godot swaps every material
    for the toon shader and keeps that color.
"""

import math
import os
import sys

import bpy  # noqa: E402  (bpy must be imported before bmesh)
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "game", "assets", "models"))

_materials = {}


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _materials.clear()


def material(name, rgb, rough=0.8, metal=0.0):
    key = (name, tuple(round(c, 3) for c in rgb))
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1.0)
    tree = mat.node_tree
    bsdf = tree.nodes.get("Principled BSDF") if tree else None
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    _materials[key] = mat
    return mat


def hexcol(h):
    h = h.lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    # Blender base color is linear
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb)


def _mat4(center, scale, rot=(0, 0, 0)):
    r = (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y")
         @ Matrix.Rotation(rot[0], 4, "X"))
    return Matrix.Translation(Vector(center)) @ r @ Matrix.Diagonal((*scale, 1.0))


def add_shape(bm, kind, center, scale, rot=(0, 0, 0), segs=12):
    """Append a primitive to a bmesh. Coordinates are local to the object."""
    m = _mat4(center, scale, rot)
    if kind == "cube":
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    elif kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(6, segs // 2),
                                  radius=0.5, matrix=m)
    elif kind == "ico":
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.5, matrix=m)
    elif kind == "cyl":
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=0.5, radius2=0.5, depth=1.0, matrix=m)
    elif kind == "cone":
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=0.5, radius2=0.0, depth=1.0, matrix=m)
    elif kind == "taper":  # cylinder with smaller top
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=0.5, radius2=0.32, depth=1.0, matrix=m)
    else:
        raise ValueError(kind)


def make_object(name, shapes, pivot=(0, 0, 0), smooth=True, parent=None):
    """
    shapes: list of (kind, world_center, scale, color_hex[, rot])
    The object origin is placed at `pivot` (world space); geometry is offset.
    """
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)

    bm = bmesh.new()
    slot_of = {}
    pv = Vector(pivot)
    for shape in shapes:
        kind, center, scale, col = shape[:4]
        rot = shape[4] if len(shape) > 4 else (0, 0, 0)
        before = len(bm.faces)
        add_shape(bm, kind, Vector(center) - pv, scale, rot)
        bm.faces.ensure_lookup_table()
        if col not in slot_of:
            slot_of[col] = len(slot_of)
            mesh.materials.append(material("m_" + col.strip("#"), hexcol(col)))
        for f in bm.faces[before:]:
            f.material_index = slot_of[col]
            f.smooth = smooth
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
    bm.to_mesh(mesh)
    bm.free()

    if parent is not None:
        obj.parent = parent
        obj.location = pv - parent.matrix_world.translation
    else:
        obj.location = pv
    bpy.context.view_layer.update()
    return obj


def export(name):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=False, export_yup=True)
    print("exported", path)


# --------------------------------------------------------------------------
# characters
# --------------------------------------------------------------------------
def build_humanoid(c, scale=1.0, hat="tricorn", weapon="cutlass", beard=False,
                   bones=False):
    """Generic humanoid. `c` is a dict of colors. Front faces -Y."""
    s = scale

    def v(x, y, z):
        return (x * s, y * s, z * s)

    def sc(x, y, z):
        return (x * s, y * s, z * s)

    hip = v(0, 0, 0.95)
    root = bpy.data.objects.new("Model", None)
    bpy.context.scene.collection.objects.link(root)

    if bones:
        torso_shapes = [
            ("cyl", v(0, 0, 1.18), sc(0.10, 0.10, 0.50), c["bone"]),               # spine
            ("sphere", v(0, 0, 1.32), sc(0.46, 0.30, 0.42), c["bone"]),            # ribcage
            ("sphere", v(0, -0.02, 1.30), sc(0.34, 0.26, 0.30), c["dark"]),        # hollow look
            ("sphere", v(0, 0, 1.0), sc(0.36, 0.24, 0.16), c["bone"]),             # pelvis
            ("cube", v(0, 0, 1.06), sc(0.40, 0.26, 0.10), c["cloth"]),            # rag belt
        ]
    else:
        torso_shapes = [
            ("taper", v(0, 0, 1.28), sc(0.52, 0.34, 0.62), c["coat"]),
            ("cube", v(0, -0.17, 1.32), sc(0.18, 0.04, 0.46), c["shirt"]),        # shirt opening
            ("cyl", v(0, 0, 1.03), sc(0.53, 0.36, 0.12), c["belt"]),
            ("cube", v(0, -0.19, 1.03), sc(0.12, 0.04, 0.10), c["gold"]),         # buckle
            ("taper", v(0, 0, 0.88), sc(0.56, 0.38, 0.28), c["coat"], (math.pi, 0, 0)),  # coat tail
        ]
    torso = make_object("Torso", torso_shapes, pivot=hip, parent=root)

    neck = v(0, 0, 1.6)
    if bones:
        head_shapes = [
            ("sphere", v(0, 0, 1.78), sc(0.38, 0.38, 0.38), c["bone"]),
            ("cube", v(0, -0.07, 1.62), sc(0.24, 0.22, 0.12), c["bone"]),         # jaw
            ("sphere", v(-0.08, -0.17, 1.80), sc(0.11, 0.06, 0.11), c["eye"]),
            ("sphere", v(0.08, -0.17, 1.80), sc(0.11, 0.06, 0.11), c["eye"]),
            ("cube", v(0, -0.185, 1.70), sc(0.05, 0.02, 0.06), c["dark"]),        # nose hole
        ]
    else:
        head_shapes = [
            ("sphere", v(0, 0, 1.80), sc(0.40, 0.40, 0.42), c["skin"]),
            ("sphere", v(-0.08, -0.18, 1.84), sc(0.07, 0.04, 0.08), c["eye"]),
            ("sphere", v(0.08, -0.18, 1.84), sc(0.07, 0.04, 0.08), c["eye"]),
            ("sphere", v(0, -0.21, 1.77), sc(0.08, 0.08, 0.09), c["skin"]),        # nose
            ("cube", v(0.09, -0.19, 1.86), sc(0.10, 0.02, 0.06), c["dark"]),      # eyepatch-ish brow
        ]
        if beard:
            head_shapes.append(("sphere", v(0, -0.12, 1.66), sc(0.34, 0.22, 0.26), c["hair"]))
        head_shapes.append(("sphere", v(0, 0.06, 1.78), sc(0.42, 0.36, 0.40), c["hair"]))  # back hair
    if hat == "tricorn":
        head_shapes += [
            ("cyl", v(0, 0, 1.97), sc(0.62, 0.62, 0.05), c["hat"]),
            ("taper", v(0, 0, 2.06), sc(0.40, 0.40, 0.20), c["hat"]),
            ("cyl", v(0, 0, 1.99), sc(0.64, 0.64, 0.02), c["gold"]),
            ("cube", v(0, -0.30, 2.06), sc(0.10, 0.02, 0.10), c["bone"]),          # skull emblem
        ]
    elif hat == "bandana":
        head_shapes += [
            ("sphere", v(0, 0.01, 1.90), sc(0.43, 0.43, 0.30), c["hat"]),
            ("cone", v(0, 0.26, 1.86), sc(0.12, 0.12, 0.22), c["hat"], (math.radians(-110), 0, 0)),
        ]
    elif hat == "captain":
        head_shapes += [
            ("cyl", v(0, 0, 1.99), sc(0.80, 0.80, 0.06), c["hat"]),
            ("taper", v(0, 0, 2.12), sc(0.48, 0.48, 0.30), c["hat"]),
            ("cyl", v(0, 0, 2.01), sc(0.82, 0.82, 0.03), c["gold"]),
            ("sphere", v(0.18, 0.05, 2.28), sc(0.08, 0.30, 0.40), c["feather"]),   # feather
        ]
    make_object("Head", head_shapes, pivot=neck, parent=root)

    limb = c["bone"] if bones else c["coat"]
    hand = c["bone"] if bones else c["skin"]
    for side, sx in (("L", 1), ("R", -1)):
        sh = v(0.33 * sx, 0, 1.52)
        arm_shapes = [
            ("sphere", v(0.33 * sx, 0, 1.52), sc(0.20, 0.20, 0.20), limb),
            ("taper", v(0.35 * sx, 0, 1.30), sc(0.15 if bones else 0.17, 0.15 if bones else 0.17, 0.46), limb, (math.pi, 0, 0)),
            ("sphere", v(0.36 * sx, 0, 1.04), sc(0.15, 0.15, 0.15), hand),
        ]
        if not bones:
            arm_shapes.append(("cyl", v(0.355 * sx, 0, 1.13), sc(0.19, 0.19, 0.06), c["shirt"]))  # cuff
        arm = make_object("Arm" + side, arm_shapes, pivot=sh, parent=root)

        if side == "R" and weapon:
            grip = v(0.36 * sx, 0, 1.04)
            if weapon == "cutlass":
                w = [
                    ("cyl", grip, sc(0.05, 0.05, 0.18), c["belt"], (math.pi / 2, 0, 0)),
                    ("sphere", v(0.36 * sx, -0.11, 1.04), sc(0.16, 0.04, 0.16), c["gold"]),   # guard
                    ("cube", v(0.36 * sx, -0.48, 1.06), sc(0.03, 0.70, 0.09), c["steel"]),    # blade
                    ("cube", v(0.36 * sx, -0.85, 1.09), sc(0.03, 0.12, 0.07), c["steel"], (math.radians(25), 0, 0)),
                ]
            elif weapon == "rusty":
                w = [
                    ("cyl", grip, sc(0.05, 0.05, 0.18), c["dark"], (math.pi / 2, 0, 0)),
                    ("cube", v(0.36 * sx, -0.10, 1.04), sc(0.20, 0.03, 0.04), c["rust"]),
                    ("cube", v(0.36 * sx, -0.45, 1.04), sc(0.03, 0.62, 0.10), c["rust"]),
                ]
            elif weapon == "anchor":
                w = [
                    ("cyl", v(0.36 * sx, -0.45, 1.04), sc(0.08, 0.08, 0.95), c["rust"], (math.pi / 2, 0, 0)),
                    ("cube", v(0.36 * sx, -0.92, 1.04), sc(0.70, 0.12, 0.12), c["rust"]),
                    ("cone", v(0.70 * sx, -0.82, 1.04), sc(0.16, 0.16, 0.24), c["rust"], (math.pi / 2, 0, 0)),
                    ("cone", v(0.02 * sx, -0.82, 1.04), sc(0.16, 0.16, 0.24), c["rust"], (math.pi / 2, 0, 0)),
                    ("cyl", v(0.36 * sx, -0.05, 1.04), sc(0.30, 0.06, 0.30), c["rust"], (math.pi / 2, 0, 0)),
                ]
            else:
                w = []
            if w:
                make_object("Weapon", w, pivot=grip, parent=arm, smooth=False)

    for side, sx in (("L", 1), ("R", -1)):
        hp = v(0.14 * sx, 0, 0.95)
        if bones:
            leg_shapes = [
                ("cyl", v(0.14 * sx, 0, 0.62), sc(0.11, 0.11, 0.66), c["bone"]),
                ("sphere", v(0.14 * sx, 0, 0.55), sc(0.15, 0.15, 0.15), c["bone"]),
                ("cube", v(0.14 * sx, -0.06, 0.06), sc(0.16, 0.30, 0.10), c["bone"]),
            ]
        else:
            leg_shapes = [
                ("taper", v(0.14 * sx, 0, 0.66), sc(0.22, 0.22, 0.58), c["pants"], (math.pi, 0, 0)),
                ("cyl", v(0.14 * sx, 0, 0.22), sc(0.21, 0.21, 0.36), c["boots"]),
                ("cube", v(0.14 * sx, -0.07, 0.06), sc(0.20, 0.32, 0.12), c["boots"]),
                ("cyl", v(0.14 * sx, 0, 0.42), sc(0.25, 0.25, 0.06), c["boots"]),      # boot cuff
            ]
        make_object("Leg" + side, leg_shapes, pivot=hp, parent=root)

    return root


PIRATE = dict(coat="#b3262e", shirt="#f2e6c8", belt="#4a2f1d", gold="#f0c23a",
              skin="#f0b98c", eye="#1d1d28", dark="#2a1f1a", hair="#3b2416",
              hat="#23202a", pants="#3a3f63", boots="#2b1d14", steel="#d9e2ea",
              bone="#f2ead2", feather="#e85a4f", cloth="#6b4c2e", rust="#9b5a32")

NPC = dict(PIRATE, coat="#2f6f8f", hat="#c9452f", pants="#5a4630", hair="#d8d2c8")

SKELETON = dict(PIRATE, bone="#eae2c8", eye="#ff3b30", dark="#2d2630",
                cloth="#5d3a5c", hat="#3a2f3d", rust="#a0603a")

CAPTAIN = dict(SKELETON, bone="#d8cfb0", eye="#38f2ff", hat="#2a1c36",
               cloth="#7a1f2b", feather="#ffcc33")


def build_crab():
    root = bpy.data.objects.new("Model", None)
    bpy.context.scene.collection.objects.link(root)
    red, dark, eye = "#e2512e", "#8f2a17", "#141414"
    make_object("Torso", [
        ("sphere", (0, 0, 0.45), (1.0, 0.75, 0.42), red),
        ("sphere", (0, -0.05, 0.55), (0.8, 0.6, 0.30), dark),
        ("cyl", (-0.18, -0.30, 0.78), (0.05, 0.05, 0.26), red),
        ("cyl", (0.18, -0.30, 0.78), (0.05, 0.05, 0.26), red),
        ("sphere", (-0.18, -0.30, 0.93), (0.12, 0.12, 0.12), eye),
        ("sphere", (0.18, -0.30, 0.93), (0.12, 0.12, 0.12), eye),
    ], pivot=(0, 0, 0.45), parent=root)
    for side, sx in (("L", 1), ("R", -1)):
        make_object("Arm" + side, [
            ("taper", (0.55 * sx, -0.25, 0.50), (0.16, 0.16, 0.40), red, (math.radians(70), 0, 0)),
            ("sphere", (0.62 * sx, -0.58, 0.55), (0.34, 0.40, 0.26), red),
            ("cone", (0.70 * sx, -0.86, 0.58), (0.14, 0.14, 0.30), dark, (math.radians(90), 0, 0)),
        ], pivot=(0.45 * sx, -0.15, 0.48), parent=root)
        make_object("Leg" + side, [
            ("cyl", (0.62 * sx, y, 0.25), (0.07, 0.07, 0.48), dark, (0, math.radians(35 * sx), 0))
            for y in (-0.1, 0.12, 0.32)
        ], pivot=(0.4 * sx, 0.1, 0.4), parent=root)
    make_object("Head", [("sphere", (0, -0.35, 0.40), (0.30, 0.10, 0.08), dark)],
                pivot=(0, -0.3, 0.4), parent=root)
    return root


# --------------------------------------------------------------------------
# props
# --------------------------------------------------------------------------
def build_palm():
    trunk_c, ring_c = "#8a5a35", "#6e4428"
    leaf_c, leaf_d, coco = "#3fa34d", "#2f7d3a", "#5a3a1e"
    shapes = []
    x = 0.0
    for i in range(8):
        z = 0.5 + i * 0.75
        x = 0.06 * i * i * 0.18
        r = 0.42 - i * 0.025
        shapes.append(("taper", (x, 0, z), (r, r, 0.78), trunk_c if i % 2 == 0 else ring_c))
    top = (x, 0, 6.2)
    trunk = make_object("Trunk", shapes)
    leaves = []
    for k in range(7):
        a = k * (2 * math.pi / 7)
        dx, dy = math.cos(a), math.sin(a)
        leaves.append(("sphere", (top[0] + dx * 1.3, top[1] + dy * 1.3, top[2] - 0.2),
                       (2.8, 0.9, 0.16), leaf_c if k % 2 else leaf_d,
                       (0, math.radians(18), a)))
    for k in range(3):
        a = k * 2.1
        leaves.append(("sphere", (top[0] + math.cos(a) * 0.3, top[1] + math.sin(a) * 0.3, top[2] - 0.35),
                       (0.36, 0.36, 0.36), coco))
    make_object("Leaves", leaves)
    return trunk


def build_tree():
    make_object("Trunk", [("taper", (0, 0, 1.2), (0.5, 0.5, 2.4), "#6b4527")])
    make_object("Leaves", [
        ("cone", (0, 0, 3.0), (3.2, 3.2, 2.6), "#2e8b57"),
        ("cone", (0, 0, 4.3), (2.5, 2.5, 2.2), "#3aa564"),
        ("cone", (0, 0, 5.4), (1.7, 1.7, 1.8), "#4cbf72"),
    ])


def build_bush():
    make_object("Bush", [
        ("ico", (0, 0, 0.5), (1.4, 1.4, 1.1), "#3c9a46"),
        ("ico", (0.55, 0.3, 0.45), (1.0, 1.0, 0.9), "#4db357"),
        ("ico", (-0.5, -0.2, 0.4), (0.9, 0.9, 0.8), "#2f8a3e"),
        ("sphere", (0.2, -0.55, 0.75), (0.16, 0.16, 0.16), "#e84a5f"),
        ("sphere", (-0.35, 0.4, 0.8), (0.16, 0.16, 0.16), "#e84a5f"),
    ])


def build_rock():
    obj = make_object("Rock", [("ico", (0, 0, 0.4), (2.0, 1.6, 1.3), "#8c8a94")], smooth=False)
    # deterministic jitter for a chunkier look
    mesh = obj.data
    for i, vtx in enumerate(mesh.vertices):
        k = math.sin(i * 12.9898) * 43758.5453
        k = k - math.floor(k)
        vtx.co *= 0.85 + k * 0.3
    make_object("Moss", [("ico", (0.1, 0.1, 0.95), (1.4, 1.1, 0.35), "#5d9c4a")], smooth=False)


def build_chest():
    wood, band, gold = "#8b5a2b", "#3b2a1e", "#f2c230"
    make_object("Base", [
        ("cube", (0, 0, 0.35), (1.2, 0.8, 0.7), wood),
        ("cube", (-0.45, 0, 0.35), (0.08, 0.82, 0.72), band),
        ("cube", (0.45, 0, 0.35), (0.08, 0.82, 0.72), band),
        ("cube", (0, -0.41, 0.55), (0.18, 0.04, 0.22), gold),
        ("cube", (0, 0, 0.66), (1.1, 0.7, 0.06), gold),   # treasure glimpse
    ], smooth=False)
    make_object("Lid", [
        ("cyl", (0, 0, 0.7), (1.2, 0.8, 0.5), wood, (0, math.pi / 2, 0)),
        ("cyl", (-0.45, 0, 0.7), (0.08, 0.82, 0.52), band, (0, math.pi / 2, 0)),
        ("cyl", (0.45, 0, 0.7), (0.08, 0.82, 0.52), band, (0, math.pi / 2, 0)),
    ], pivot=(0, 0.4, 0.7), smooth=False)


def build_barrel():
    make_object("Barrel", [
        ("sphere", (0, 0, 0.55), (0.85, 0.85, 1.25), "#9a6334", (0, 0, 0)),
        ("cyl", (0, 0, 0.25), (0.82, 0.82, 0.07), "#3f3f46"),
        ("cyl", (0, 0, 0.85), (0.82, 0.82, 0.07), "#3f3f46"),
        ("cyl", (0, 0, 1.08), (0.66, 0.66, 0.04), "#7a4a24"),
    ])


def build_crate():
    make_object("Crate", [
        ("cube", (0, 0, 0.5), (1, 1, 1), "#b07a42"),
        ("cube", (0, -0.51, 0.5), (0.9, 0.04, 0.12), "#7a4f27", (0, math.radians(45), 0)),
        ("cube", (0, 0.51, 0.5), (0.9, 0.04, 0.12), "#7a4f27", (0, math.radians(-45), 0)),
    ], smooth=False)


def build_boat():
    hull, dark, sail, trim = "#8a5530", "#5a3620", "#f4ecd8", "#c2342c"
    shapes = [
        ("sphere", (0, 0, 0.55), (2.6, 7.0, 1.8), hull),
        ("cube", (0, 0, 1.1), (2.5, 6.4, 0.18), dark),         # deck
        ("cube", (0, 0, 1.2), (2.7, 6.6, 0.12), trim),         # rim
        ("cyl", (0, -0.3, 4.4), (0.22, 0.22, 6.6), dark),       # mast
        ("cube", (0, -0.3, 6.2), (3.4, 0.12, 0.12), dark),     # yard
        ("cone", (0, -3.8, 1.25), (0.18, 0.18, 1.8), dark, (math.radians(-70), 0, 0)),  # bowsprit
        ("cube", (0, 2.6, 1.55), (1.6, 1.0, 0.7), dark),       # cabin
        ("cyl", (0, 2.4, 2.1), (0.5, 0.5, 0.1), "#c9a46a"),     # wheel-ish
    ]
    make_object("Hull", shapes)
    make_object("Sail", [
        ("sphere", (0, -0.15, 4.4), (3.2, 0.9, 3.4), sail),
        ("cube", (0, -0.63, 4.6), (0.9, 0.05, 0.9), "#1f1f26"),   # jolly roger patch
        ("sphere", (0, -0.66, 4.7), (0.38, 0.04, 0.38), "#f4ecd8"),
    ])
    make_object("Flag", [("cube", (0.5, -0.3, 7.9), (1.0, 0.04, 0.6), "#1f1f26")], smooth=False)
    # cut the bottom of the hull so it sits on the water nicely
    hull_obj = bpy.data.objects["Hull"]
    for vtx in hull_obj.data.vertices:
        if vtx.co.z < -0.3:
            vtx.co.z = -0.3 + (vtx.co.z + 0.3) * 0.4


def build_dock():
    shapes = []
    for i in range(10):
        shapes.append(("cube", (0, i * 1.0, 0.6), (3.0, 0.9, 0.15), "#a0703f" if i % 2 else "#8c5f34"))
    for y in (0.0, 4.5, 9.0):
        for x in (-1.4, 1.4):
            shapes.append(("cyl", (x, y, -0.6), (0.35, 0.35, 2.6), "#5e3b20"))
    make_object("Dock", shapes, smooth=False)


def build_hut():
    make_object("Hut", [
        ("cube", (0, 0, 1.3), (4.0, 4.0, 2.6), "#c9a06a"),
        ("cube", (0, -2.01, 0.9), (1.0, 0.05, 1.8), "#5a3a20"),       # door
        ("cube", (1.2, -2.01, 1.6), (0.7, 0.05, 0.6), "#2a3d4f"),     # window
        ("cone", (0, 0, 3.6), (6.2, 6.2, 2.4), "#d9b95a", (0, 0, math.pi / 4)),
    ], smooth=False)
    for x in (-1.9, 1.9):
        for y in (-1.9, 1.9):
            make_object("Post", [("cyl", (x, y, 1.3), (0.3, 0.3, 2.7), "#6b4527")])


def build_coin():
    make_object("Coin", [
        ("cyl", (0, 0, 0), (0.5, 0.5, 0.1), "#f6c93b", (math.pi / 2, 0, 0)),
        ("cyl", (0, 0, 0), (0.32, 0.32, 0.12), "#e0a82a", (math.pi / 2, 0, 0)),
    ])


def build_potion():
    make_object("Potion", [
        ("sphere", (0, 0, 0.25), (0.45, 0.45, 0.45), "#e5394b"),
        ("cyl", (0, 0, 0.55), (0.16, 0.16, 0.25), "#cfe8f0"),
        ("cyl", (0, 0, 0.7), (0.18, 0.18, 0.08), "#7a4f27"),
    ])


ASSETS = {
    "pirate": lambda: build_humanoid(PIRATE, hat="tricorn", weapon="cutlass"),
    "npc_sailor": lambda: build_humanoid(NPC, hat="bandana", weapon=None, beard=True),
    "skeleton": lambda: build_humanoid(SKELETON, hat="bandana", weapon="rusty", bones=True),
    "captain": lambda: build_humanoid(CAPTAIN, scale=1.45, hat="captain", weapon="anchor", bones=True),
    "crab": build_crab,
    "palm": build_palm,
    "tree": build_tree,
    "bush": build_bush,
    "rock": build_rock,
    "chest": build_chest,
    "barrel": build_barrel,
    "crate": build_crate,
    "boat": build_boat,
    "dock": build_dock,
    "hut": build_hut,
    "coin": build_coin,
    "potion": build_potion,
}


def main():
    wanted = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else []
    for name, fn in ASSETS.items():
        if wanted and name not in wanted:
            continue
        reset_scene()
        fn()
        export(name)


if __name__ == "__main__":
    main()
