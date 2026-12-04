#!/usr/bin/env python3
"""
scripts/tools/generate_stage6_blender_extras.py
Renders remaining Stage 6 3D modular assets in Blender 5.2 (BLENDER_EEVEE, ORTHO 60/0/45):
  1. assets/sprites/decor/hab_dual_seams_atlas.png (512x512, 4x4 TileMapDual cells)
  2. assets/sprites/buildings_backup/sorting_boiler_hub_2x2.png (rendered for normalize_building_sprites.py)
  3. assets/sprites/decor/conveyor_walkway.png & conveyor_walkway_rot.png (128x128)
  4. assets/sprites/decor/gantry_overpass_back.png & gantry_overpass_front.png (128x128)
  5. assets/sprites/decor/vertical_riser.png (128x128)
  6. assets/sprites/decor/turbine_pit_anim_strip.png (1024x128, 8 frames)
Saves scene additions into assets/models/stage6_extra_master.blend.
"""

import math
import os
import bpy
from mathutils import Vector, Euler

PROJECT_ROOT = r"c:\dev\MegaProject"
DECOR_BLEND = os.path.join(PROJECT_ROOT, "assets", "models", "decor_master.blend")
EXTRA_BLEND = os.path.join(PROJECT_ROOT, "assets", "models", "stage6_extra_master.blend")
DECOR_OUT = os.path.join(PROJECT_ROOT, "assets", "sprites", "decor")
BUILDINGS_BACKUP_OUT = os.path.join(PROJECT_ROOT, "assets", "sprites", "buildings_backup")
SCRATCH_OUT = os.path.join(PROJECT_ROOT, "scratch", "stage6_render")

# TerrainPreset.PRESETS[SQUARE]['Standard']['layers'][0]
# Index i in 0..15 encodes [TOP(1), RIGHT(2), LEFT(4), BOTTOM(8)]
DUAL_TILE_COORDS = [
    (0, 3), (3, 3), (0, 2), (1, 2),
    (0, 0), (3, 2), (2, 3), (3, 1),
    (1, 3), (0, 1), (1, 0), (2, 2),
    (3, 0), (2, 0), (1, 1), (2, 1),
]

TARGET_GROUND_BOTTOM_128 = Vector((0.0, 0.0, math.sqrt(2.0 / 3.0)))  # z=0 at pixel y=96 on 128x128
ORTHO_1X1 = 2.0 * math.sqrt(2.0)  # 2.8284271247461903
FWD = Vector((-math.sqrt(6.0) / 4.0, math.sqrt(6.0) / 4.0, -0.5))
CAM_DIST = 30.0


def setup_scene():
    bpy.ops.wm.open_mainfile(filepath=DECOR_BLEND)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    cam = bpy.data.objects.get("IsometricCamera")
    if not cam:
        cam_data = bpy.data.cameras.new("IsometricCamera")
        cam = bpy.data.objects.new("IsometricCamera", cam_data)
        scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.sensor_fit = 'HORIZONTAL'
    cam.rotation_euler = (math.radians(60.0), 0.0, math.radians(45.0))
    return scene, cam


def mat(name: str):
    return bpy.data.materials.get(name) or bpy.data.materials.get("M_Steel_Dark")


def make_collection(scene, name: str):
    col = bpy.data.collections.get(name)
    if not col:
        col = bpy.data.collections.new(name)
        scene.collection.children.link(col)
    return col


def add_box(col, parent, name, loc, dim, material, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = dim
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material:
        obj.data.materials.append(material)
    obj.parent = parent
    if col not in obj.users_collection:
        col.objects.link(obj)
    for c in list(obj.users_collection):
        if c != col:
            c.objects.unlink(obj)
    return obj


def add_cyl(col, parent, name, loc, radius, depth, material, rot=(0.0, 0.0, 0.0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if material:
        obj.data.materials.append(material)
    obj.parent = parent
    if col not in obj.users_collection:
        col.objects.link(obj)
    for c in list(obj.users_collection):
        if c != col:
            c.objects.unlink(obj)
    return obj


def isolate_collection(scene, target_col_name: str, visible_objs=None):
    for col in bpy.data.collections:
        has_rig = any(o.type in ('LIGHT', 'CAMERA') for o in col.all_objects)
        is_target = (col.name == target_col_name)
        col.hide_render = (not is_target) and (not has_rig)
        col.hide_viewport = (not is_target) and (not has_rig)
        if is_target:
            for obj in col.objects:
                if obj.type in ('LIGHT', 'CAMERA'):
                    obj.hide_render = False
                    obj.hide_viewport = False
                    continue
                hide = (visible_objs is not None) and (obj.name not in visible_objs)
                obj.hide_render = hide
                obj.hide_viewport = hide
        elif has_rig:
            for obj in col.objects:
                hide = obj.type not in ('LIGHT', 'CAMERA')
                obj.hide_render = hide
                obj.hide_viewport = hide


def render_view(scene, cam, col_name: str, res_xy: tuple, ortho: float, target: Vector, out_path: str, visible_objs=None):
    isolate_collection(scene, col_name, visible_objs)
    scene.render.resolution_x = res_xy[0]
    scene.render.resolution_y = res_xy[1]
    scene.render.filepath = out_path
    cam.data.ortho_scale = ortho
    cam.location = target - CAM_DIST * FWD
    bpy.ops.render.render(write_still=True)


def build_hab_seam_mask(scene, mask: int):
    col_name = f"Stage6_HabSeam_{mask}"
    col = make_collection(scene, col_name)
    root = bpy.data.objects.new(f"HabSeam_{mask}_Root", None)
    col.objects.link(root)

    m_conc = mat("M_Concrete_Main")
    m_dark = mat("M_Concrete_Dark")
    m_steel = mat("M_Steel_Dark")
    m_galv = mat("M_Steel_Galv")
    m_copper = mat("M_Copper_Coil")
    m_cable = mat("M_Cable_Rubber")
    m_glow = mat("M_Embrasures_Warm")
    m_beacon = mat("M_Beacon_Amber")

    has_top = (mask & 1) != 0
    has_right = (mask & 2) != 0
    has_left = (mask & 4) != 0
    has_bot = (mask & 8) != 0
    popcount = int(has_top) + int(has_right) + int(has_left) + int(has_bot)

    # 0, isolated 1-corner (1,2,4,8), or full 2x2 center (15, owned by MacroHab2x2) -> transparent
    if popcount <= 1 or mask == 15:
        return col_name

    def add_high_skybridge(cx, cy, axis):
        # Armored sealed corridor bridge spanning between adjacent habitation blocks
        if axis == 'X':
            dim_body = (1.10, 0.44, 0.48)
            dim_roof = (1.14, 0.48, 0.08)
            dim_slit = (0.72, 0.46, 0.07)
            dim_truss = (1.06, 0.30, 0.10)
            strut_offsets = [(-0.42, cy, 0.66), (0.42, cy, 0.66)]
        else:
            dim_body = (0.44, 1.10, 0.48)
            dim_roof = (0.48, 1.14, 0.08)
            dim_slit = (0.46, 0.72, 0.07)
            dim_truss = (0.30, 1.06, 0.10)
            strut_offsets = [(cx, -0.42, 0.66), (cx, 0.42, 0.66)]
        add_box(col, root, f"BrBody_{mask}_{cx}_{cy}", (cx, cy, 1.05), dim_body, m_conc)
        add_box(col, root, f"BrRoof_{mask}_{cx}_{cy}", (cx, cy, 1.32), dim_roof, m_dark)
        add_box(col, root, f"BrSlit_{mask}_{cx}_{cy}", (cx, cy, 1.05), dim_slit, m_glow)
        add_box(col, root, f"BrTruss_{mask}_{cx}_{cy}", (cx, cy, 0.78), dim_truss, m_steel)
        for idx, (sx, sy, sz) in enumerate(strut_offsets):
            add_box(col, root, f"BrStrut_{mask}_{cx}_{cy}_{idx}", (sx, sy, sz), (0.12, 0.12, 0.28), m_galv)

    def add_utility_pipe_manifold(cx, cy, axis):
        # Complementary lower utility bridge & copper coolant rack on opposite half-edge
        if axis == 'X':
            add_box(col, root, f"UtilTray_{mask}_{cx}_{cy}", (cx, cy, 0.48), (1.05, 0.30, 0.10), m_steel)
            add_cyl(col, root, f"UtilPipe_{mask}_{cx}_{cy}", (cx, cy - 0.08, 0.56), 0.045, 1.08, m_copper, rot=(0.0, math.pi / 2.0, 0.0))
            add_cyl(col, root, f"UtilCab_{mask}_{cx}_{cy}", (cx, cy + 0.08, 0.56), 0.04, 1.08, m_cable, rot=(0.0, math.pi / 2.0, 0.0))
        else:
            add_box(col, root, f"UtilTray_{mask}_{cx}_{cy}", (cx, cy, 0.48), (0.30, 1.05, 0.10), m_steel)
            add_cyl(col, root, f"UtilPipe_{mask}_{cx}_{cy}", (cx - 0.08, cy, 0.56), 0.045, 1.08, m_copper, rot=(math.pi / 2.0, 0.0, 0.0))
            add_cyl(col, root, f"UtilCab_{mask}_{cx}_{cy}", (cx + 0.08, cy, 0.56), 0.04, 1.08, m_cable, rot=(math.pi / 2.0, 0.0, 0.0))

    # Shared edge bridges match exact neighbor coordinates around vertex (0,0)
    if has_left and has_bot:
        add_high_skybridge(0.0, -0.82, 'X')
    if has_right and has_bot:
        add_high_skybridge(0.82, 0.0, 'Y')
    if has_top and has_right:
        add_utility_pipe_manifold(0.0, 0.82, 'X')
    if has_top and has_left:
        add_utility_pipe_manifold(-0.82, 0.0, 'Y')

    # Diagonal pinch skywalk (6 = R+L, 9 = T+B)
    if mask in (6, 9):
        rot_z = math.radians(45.0 if mask == 9 else -45.0)
        add_box(col, root, f"DiagWalk_{mask}", (0.0, 0.0, 0.88), (1.35, 0.34, 0.10), m_galv, rot=(0.0, 0.0, rot_z))
        add_box(col, root, f"DiagDeck_{mask}", (0.0, 0.0, 1.04), (1.30, 0.38, 0.24), m_steel, rot=(0.0, 0.0, rot_z))
        add_box(col, root, f"DiagSlit_{mask}", (0.0, 0.0, 1.04), (0.50, 0.40, 0.06), m_glow, rot=(0.0, 0.0, rot_z))

    # 3-way inner corner junction: pressurized vertical stairwell core at dual vertex (0,0)
    if popcount == 3:
        add_box(col, root, f"CoreShaft_{mask}", (0.0, 0.0, 0.80), (0.62, 0.62, 1.56), m_conc)
        add_box(col, root, f"CoreCap_{mask}", (0.0, 0.0, 1.62), (0.68, 0.68, 0.12), m_dark)
        add_box(col, root, f"CoreWin_{mask}", (0.0, 0.0, 1.15), (0.65, 0.24, 0.10), m_glow)
        add_cyl(col, root, f"CoreBeacon_{mask}", (0.0, 0.0, 1.76), 0.055, 0.14, m_beacon, verts=12)

    return col_name


def build_boiler_sorting_hub_2x2(scene):
    col_name = "Stage6_SortingBoilerHub_2x2"
    col = make_collection(scene, col_name)
    root = bpy.data.objects.new("SortingBoilerHub_Root", None)
    col.objects.link(root)

    m_rim = mat("M_Diegetic_Rim_AmberYellow") or mat("M_Diegetic_Rim_Amber")
    m_conc = mat("M_Concrete_Dark")
    m_steel = mat("M_Steel_Dark")
    m_galv = mat("M_Steel_Galv")
    m_rust = mat("M_Rust_Metal")
    m_copper = mat("M_Copper_Coil")
    m_hazard = mat("M_Hazard_Yellow")
    m_beacon = mat("M_Beacon_Amber")
    m_grate = mat("M_Armor_Galv_Grate")

    # 2x2 Diegetic Rim frame (4.0m x 4.0m -> [-2.0, +2.0])
    rim_t = 0.06
    for name, loc, dim in [
        ("Rim_N", (0.0, 1.97, 0.025), (4.0, rim_t, 0.05)),
        ("Rim_S", (0.0, -1.97, 0.025), (4.0, rim_t, 0.05)),
        ("Rim_E", (1.97, 0.0, 0.025), (rim_t, 4.0, 0.05)),
        ("Rim_W", (-1.97, 0.0, 0.025), (rim_t, 4.0, 0.05)),
    ]:
        add_box(col, root, name, loc, dim, m_rim)

    # Concrete plinth
    add_box(col, root, "HubPlinth", (0.0, 0.0, 0.16), (3.68, 3.68, 0.32), m_conc)
    add_box(col, root, "HubDeck", (0.0, 0.0, 0.35), (3.44, 3.44, 0.08), m_steel)

    # Twin horizontal boiler / pressurized thermal drums on -X side
    for idx, y_off in enumerate([-0.75, 0.75]):
        add_cyl(col, root, f"BoilerDrum_{idx}", (-0.55, y_off, 1.05), 0.56, 2.25, m_steel, rot=(0.0, math.pi / 2.0, 0.0), verts=20)
        for bx in [-1.2, -0.55, 0.1]:
            add_cyl(col, root, f"BoilerBand_{idx}_{bx}", (bx, y_off, 1.05), 0.59, 0.12, m_rust, rot=(0.0, math.pi / 2.0, 0.0), verts=20)
            add_box(col, root, f"BoilerSaddle_{idx}_{bx}", (bx, y_off, 0.52), (0.18, 0.95, 0.30), m_conc)

    # Conveyor diverter sorting tower on +X side
    add_box(col, root, "SorterHousing", (0.95, 0.0, 1.10), (1.35, 2.80, 1.45), m_galv)
    add_box(col, root, "SorterTopHopper", (0.95, 0.0, 2.02), (1.05, 2.20, 0.42), m_steel)
    add_box(col, root, "SorterGrateDeck", (0.20, 0.0, 1.72), (0.90, 2.50, 0.08), m_grate)

    # Twin exhaust smokestacks + copper manifold arch
    for sy in [-0.70, 0.70]:
        add_cyl(col, root, f"BoilerStack_{sy}", (0.95, sy, 2.55), 0.22, 1.15, m_steel, verts=16)
        add_cyl(col, root, f"BoilerStackRim_{sy}", (0.95, sy, 3.12), 0.26, 0.08, m_rust, verts=16)
    for cy in [-0.35, 0.35]:
        add_cyl(col, root, f"CopperHeader_{cy}", (-0.10, cy, 1.92), 0.08, 1.90, m_copper, rot=(0.0, math.pi / 2.0, 0.0), verts=12)

    # Hazard stripe front & beacon
    add_box(col, root, "HazardFront", (0.0, -1.80, 0.22), (2.40, 0.08, 0.16), m_hazard)
    add_cyl(col, root, "HubBeacon", (1.25, -1.15, 2.32), 0.09, 0.18, m_beacon, verts=12)
    return col_name


def build_conveyor_walkway(scene):
    col_name = "Stage6_ConveyorWalkway"
    col = make_collection(scene, col_name)
    root = bpy.data.objects.new("Walkway_Root", None)
    col.objects.link(root)

    m_steel = mat("M_Steel_Dark")
    m_galv = mat("M_Steel_Galv")
    m_grate = mat("M_Armor_Galv_Grate")
    m_hazard = mat("M_Hazard_Yellow")

    # Spans across Y=[-0.95, +0.95] at Z=0.95m height over parallel conveyors
    add_box(col, root, "WkDeck", (0.0, 0.0, 0.92), (0.58, 1.90, 0.07), m_grate)
    for sx in [-0.26, 0.26]:
        add_box(col, root, f"WkStringer_{sx}", (sx, 0.0, 0.87), (0.05, 1.92, 0.10), m_steel)
        add_box(col, root, f"WkTopRail_{sx}", (sx, 0.0, 1.38), (0.04, 1.88, 0.04), m_galv)
        for py in [-0.90, 0.0, 0.90]:
            post_mat = m_hazard if abs(py) > 0.5 else m_steel
            add_box(col, root, f"WkPost_{sx}_{py}", (sx, py, 1.15), (0.05, 0.05, 0.50), post_mat)
    # 4 corner legs landing between conveyor belts
    for lx in [-0.24, 0.24]:
        for ly in [-0.92, 0.92]:
            add_box(col, root, f"WkLeg_{lx}_{ly}", (lx, ly, 0.45), (0.07, 0.07, 0.90), m_steel)
    return col_name, root


def build_vertical_riser(scene):
    col_name = "Stage6_VerticalRiser"
    col = make_collection(scene, col_name)
    root = bpy.data.objects.new("Riser_Root", None)
    col.objects.link(root)

    m_steel = mat("M_Steel_Dark")
    m_galv = mat("M_Steel_Galv")
    m_cable = mat("M_Cable_Rubber")
    m_copper = mat("M_Copper_Coil")
    m_hazard = mat("M_Hazard_Yellow")
    m_brass = mat("M_Brass")

    # Vertical industrial riser bundle pinned to corner edge (+0.42, +0.42), height 2.45m
    bx, by = 0.42, 0.42
    add_cyl(col, root, "RiserMainPipe", (bx, by, 1.225), 0.13, 2.45, m_galv, verts=14)
    add_cyl(col, root, "RiserTopFlange", (bx, by, 2.45), 0.18, 0.08, m_steel, verts=14)
    add_cyl(col, root, "RiserCopperPipe", (bx - 0.18, by + 0.04, 1.225), 0.065, 2.42, m_copper, verts=12)
    add_cyl(col, root, "RiserCable0", (bx + 0.05, by - 0.16, 1.225), 0.05, 2.46, m_cable, verts=10)
    add_cyl(col, root, "RiserCable1", (bx - 0.08, by - 0.18, 1.225), 0.045, 2.46, m_cable, verts=10)
    for cz in [0.40, 1.22, 2.04]:
        clamp_mat = m_hazard if abs(cz - 1.22) < 0.05 else m_steel
        add_box(col, root, f"RiserClamp_{cz}", (bx - 0.06, by - 0.06, cz), (0.38, 0.38, 0.10), clamp_mat)
    add_cyl(col, root, "RiserValveWheel", (bx - 0.25, by - 0.06, 0.98), 0.09, 0.03, m_brass, rot=(0.0, math.pi / 2.0, 0.0), verts=12)
    return col_name


def compose_4x4_atlas(tiles_dir: str, out_path: str):
    from PIL import Image
    atlas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for mask, (col_x, row_y) in enumerate(DUAL_TILE_COORDS):
        tile_path = os.path.join(tiles_dir, f"hab_seam_{mask:02d}.png")
        if os.path.exists(tile_path):
            tile_im = Image.open(tile_path).convert("RGBA")
            atlas.alpha_composite(tile_im, (col_x * 128, row_y * 128))
    atlas.save(out_path)
    print(f"Saved 4x4 Dual-Grid seams atlas: {out_path} ({atlas.size})")


def compose_strip(frame_paths: list, out_path: str):
    from PIL import Image
    strip = Image.new("RGBA", (128 * len(frame_paths), 128), (0, 0, 0, 0))
    for i, fp in enumerate(frame_paths):
        im = Image.open(fp).convert("RGBA")
        strip.alpha_composite(im, (i * 128, 0))
    strip.save(out_path)
    print(f"Saved 8-frame turbine animation strip: {out_path} ({strip.size})")


def main():
    os.makedirs(DECOR_OUT, exist_ok=True)
    os.makedirs(BUILDINGS_BACKUP_OUT, exist_ok=True)
    os.makedirs(SCRATCH_OUT, exist_ok=True)

    scene, cam = setup_scene()

    # 1. Render 16 Dual-Grid Hab Seam tiles into scratch for PIL assembly
    for mask in range(16):
        col_name = build_hab_seam_mask(scene, mask)
        render_view(
            scene, cam, col_name, (128, 128), ORTHO_1X1, TARGET_GROUND_BOTTOM_128,
            os.path.join(SCRATCH_OUT, f"hab_seam_{mask:02d}.png"),
        )

    # 2. Render 2x2 Sorting Boiler Hub (512x512 backup ready for normalize_building_sprites.py)
    boiler_col = build_boiler_sorting_hub_2x2(scene)
    render_view(
        scene, cam, boiler_col, (512, 512), 7.2, Vector((0.0, 0.0, 1.35)),
        os.path.join(BUILDINGS_BACKUP_OUT, "sorting_boiler_hub_2x2.png"),
    )

    # 3. Render Parallel Conveyor Staff Walkways (both 0 deg and 90 deg)
    wk_col, wk_root = build_conveyor_walkway(scene)
    wk_root.rotation_euler.z = 0.0
    render_view(
        scene, cam, wk_col, (128, 128), ORTHO_1X1, TARGET_GROUND_BOTTOM_128,
        os.path.join(DECOR_OUT, "conveyor_walkway.png"),
    )
    wk_root.rotation_euler.z = math.radians(90.0)
    render_view(
        scene, cam, wk_col, (128, 128), ORTHO_1X1, TARGET_GROUND_BOTTOM_128,
        os.path.join(DECOR_OUT, "conveyor_walkway_rot.png"),
    )
    wk_root.rotation_euler.z = 0.0

    # 4. Render Split Gantry Overpass (back_patch & front_patch) from existing Collection_Decor_GantryOverpass
    # Target z=1.35 on 128x160 leaves 133px above Z=0 (3.4m headroom, zero clip!) -> Sprite2D.offset = Vector2(0, -53)
    target_tall_160 = Vector((0.0, 0.0, 1.35))
    gantry_col = bpy.data.collections.get("Collection_Decor_GantryOverpass")
    if gantry_col:
        all_names = [o.name for o in gantry_col.objects]
        back_names = {n for n in all_names if n.endswith("_L") or "_Bolt_L_" in n}
        front_names = set(all_names) - back_names
        render_view(
            scene, cam, "Collection_Decor_GantryOverpass", (128, 160), ORTHO_1X1, target_tall_160,
            os.path.join(DECOR_OUT, "gantry_overpass_back.png"), visible_objs=back_names,
        )
        render_view(
            scene, cam, "Collection_Decor_GantryOverpass", (128, 160), ORTHO_1X1, target_tall_160,
            os.path.join(DECOR_OUT, "gantry_overpass_front.png"), visible_objs=front_names,
        )

    # 5. Render Vertical Riser Bundle (128x160 -> Sprite2D.offset = Vector2(0, -53))
    riser_col = build_vertical_riser(scene)
    render_view(
        scene, cam, riser_col, (128, 160), ORTHO_1X1, target_tall_160,
        os.path.join(DECOR_OUT, "vertical_riser.png"),
    )

    # 6. Render 8-frame Rotating Turbine Pit frames into scratch for PIL assembly
    turb_col = bpy.data.collections.get("Collection_Decor_TurbinePit")
    if turb_col:
        blade_objs = [o for o in turb_col.objects if o.name.startswith("Turbine_Blade_")]
        base_positions = {o.name: o.location.copy() for o in blade_objs}
        base_rots = {o.name: o.rotation_euler.copy() for o in blade_objs}
        step_rad = (2.0 * math.pi / 8.0) / 8.0  # 8 symmetrical blades repeat every 45 deg
        for f in range(8):
            angle = f * step_rad
            ca, sa = math.cos(angle), math.sin(angle)
            for b in blade_objs:
                lp = base_positions[b.name]
                b.location.x = lp.x * ca - lp.y * sa
                b.location.y = lp.x * sa + lp.y * ca
                b.rotation_euler.z = base_rots[b.name].z + angle
            frame_out = os.path.join(SCRATCH_OUT, f"turbine_frame_{f}.png")
            render_view(
                scene, cam, "Collection_Decor_TurbinePit", (128, 128), ORTHO_1X1, TARGET_GROUND_BOTTOM_128,
                frame_out,
            )
        # Restore original blade transforms
        for b in blade_objs:
            b.location = base_positions[b.name]
            b.rotation_euler = base_rots[b.name]

    # Restore visibility and save master extra blend
    for c in bpy.data.collections:
        c.hide_render = False
        c.hide_viewport = False
        for o in c.objects:
            o.hide_render = False
            o.hide_viewport = False

    bpy.ops.wm.save_as_mainfile(filepath=EXTRA_BLEND)
    print("=== ALL STAGE 6 EXTRA BLENDER ASSETS COMPLETED ===")


if __name__ == "__main__":
    main()
