"""Bake biome props with Blender. Run from the project root."""
from math import cos, sin, tau, radians
from pathlib import Path
from random import Random
from sys import argv

import bpy
from mathutils import Vector


ROOT = Path.cwd()
MODELS = ROOT / "assets/models/terrain"
SPRITES = ROOT / "assets/sprites/terrain"


def material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    return mat


def mesh(name, verts, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def shell(name, x, y, rings, sides, mat, rng):
    profile = [rng.uniform(0.78, 1.18) for _ in range(sides)]
    verts = [(x + cos(i * tau / sides) * rx * profile[i],
              y + sin(i * tau / sides) * ry * profile[i], z)
             for rx, ry, z in rings for i in range(sides)]
    faces = [(j * sides + i, j * sides + (i + 1) % sides,
              (j + 1) * sides + (i + 1) % sides, (j + 1) * sides + i)
             for j in range(len(rings) - 1) for i in range(sides)]
    return mesh(name, verts, faces, mat)


def bake(name, footprint, kind, palette):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = Random(name)
    mats = [material(f"Surface {i}", rgb) for i, rgb in enumerate(palette)]
    if kind == "canopy":
        for i, (x, y, h) in enumerate([(-.38, -.2, .92), (.28, .26, 1.24), (.40, -.43, .70)]):
            shell("Buttressed stem", x, y, [(.17,.14,0),(.05,.06,h*.62),(.095,.08,h)], 7, mats[0], rng)
            for n in range(7):
                angle = n * tau / 7 + i
                u, v = cos(angle), sin(angle)
                mesh("Ribbed leaf", [(x,y,h),(x+u*.37-v*.19,y+v*.37+u*.19,h+.03),
                     (x+u*.62,y+v*.62,h-.13),(x+u*.37+v*.19,y+v*.37-u*.19,h-.03),
                     (x+u*.32,y+v*.32,h+.10)], [(0,1,4),(1,2,4),(2,3,4),(3,0,4)], mats[1+n%2])
    elif kind in ("crown", "hollow", "tidal"):
        centers = [(0,0,.60),(.43,-.26,.24),(-.39,.31,.33)] if kind == "crown" else [(0,0,.34)]
        if kind == "tidal":
            centers = [(x*.42,y*.38,.10) for x,y in [(0,0),(1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,-1)]]
        for x,y,h in centers:
            r = (.19 if kind == "tidal" else h*.67)
            shell("Outer porous wall", x,y, [(r*.64,r*.62,0),(r,r*.88,h*.65),
                  (r*1.08,r*.97,h),(r*.85,r*.76,h*.89),(r*.64,r*.60,h*.12)],
                  6 if kind == "tidal" else 16, mats[0], rng)
            shell("Mineral rim", x,y, [(r*.89,r*.78,h*.87),(r*1.06,r*.91,h*.97),
                  (r*.94,r*.82,h*.99)], 8, mats[1], rng)
    elif kind == "ice":
        for i in range(6):
            x = -.69 + i*.27
            h = rng.uniform(.14,.37)
            shell("Fractured ice", x,rng.uniform(-.18,.18), [(.18,.19,0),(.22,.19,h*.65),
                  (.15,.11,h),(.012,.012,h+.04)], 5, mats[i%3], rng)
    else:
        for i in range(11):
            x, y = rng.uniform(-.33,.33), rng.uniform(-.31,.31)
            h = rng.uniform(.07,.35)
            tip = h if kind == "dust" else -h
            shell("Windward blade" if kind == "dust" else "Filament", x,y,
                  [(.065,.057,0),(.052,.073,tip*.48),(.009,.015,tip)], 5, mats[i%3], rng)

    scene = bpy.context.scene
    bpy.ops.object.camera_add(rotation=(radians(60), 0, radians(45)))
    camera = bpy.context.object
    camera.location = camera.rotation_euler.to_matrix() @ Vector((0, 0, 8))
    camera.data.type = "ORTHO"
    width = 64 * sum(footprint)
    height = max(width, 152) if kind != "canopy" else 304
    camera.data.ortho_scale = (2 ** .5) * sum(footprint) / 2 * max(height, width) / width
    scene.camera = camera
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.display.shading.show_shadows = True
    scene.render.film_transparent = True
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(SPRITES / f"{name}.png")
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(MODELS / f"{name}.blend"))
    bpy.ops.render.render(write_still=True)


MODELS.mkdir(parents=True, exist_ok=True)
SPRITES.mkdir(parents=True, exist_ok=True)
specifications = [
    ("rain_canyon_canopy", (2,2), "canopy", [(.10,.18,.12),(.18,.38,.20),(.29,.47,.23)]),
    ("silicon_crown_colony", (2,2), "crown", [(.55,.48,.34),(.80,.74,.57)]),
    ("silicon_hollow_shell", (1,1), "hollow", [(.33,.31,.28),(.56,.51,.41)]),
    ("tidal_cell_mat", (2,2), "tidal", [(.13,.25,.23),(.39,.50,.40)]),
    ("frost_shelf_rim", (2,1), "ice", [(.30,.48,.59),(.52,.67,.73),(.66,.79,.80)]),
    ("dust_lee_colony", (1,1), "dust", [(.38,.23,.15),(.47,.34,.19),(.58,.42,.26)]),
    ("thermal_filament_drape", (1,1), "filament", [(.49,.39,.25),(.67,.53,.31),(.49,.44,.33)]),
]
requested = set(argv[argv.index("--") + 1:]) if "--" in argv else set()
if requested - {spec[0] for spec in specifications}:
    raise ValueError(f"Unknown biome models: {requested}")
for spec in specifications:
    if not requested or spec[0] in requested:
        bake(*spec)
