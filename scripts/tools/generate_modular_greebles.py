"""
Aegis-Hive Modular 3D Greebles Generator & Renderer
Creates 11 modular brutalist sci-fi architectural greebles in Blender 5.2 (EEVEE):
- Col_FacadeGreebles: greeble_hvac_single, greeble_hvac_heavy, greeble_balcony_narrow, greeble_balcony_wide, greeble_ladder_caged
- Col_RoofGreebles: greeble_roof_tank_cylindrical, greeble_roof_vent_mushroom, greeble_roof_comm_dish, greeble_roof_beacon
- Col_Anchors: greeble_cable_junction_wall, greeble_pipe_bracket

Standards:
- 2:1 Isometric dimetric camera: Euler XYZ (60.0°, 0.0°, 45.0°)
- 3-point industrial lighting (Key cool white, Fill soft cyan/blue, Rim hard warm amber, Bounce ground ambient)
- Precise origins: Facade & Anchors on wall contact (Y=0), Roof on floor contact (Z=0)
- Saves master scene to assets/models/greebles_master.blend
- Renders high-res 512x512 transparent PNGs for all 11 assets
"""

import bpy
import bmesh
import math
from mathutils import Vector, Euler, Matrix
import os

def create_greebles():
    print("=== STARTING AEGIS-HIVE MODULAR GREEBLES GENERATION ===")
    
    # 1. Initialize Clean Scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "Scene_Greebles"
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    
    # 2. Camera Setup (2:1 Dimetric Orthographic)
    cam_data = bpy.data.cameras.new("IsometricCamera")
    cam = bpy.data.objects.new("IsometricCamera", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = 'ORTHO'
    cam.rotation_euler = (math.radians(60.0), 0.0, math.radians(45.0))
    
    # 3. Industrial 3-Point Lighting
    def create_sun(name, energy, color, rot_euler):
        ldata = bpy.data.lights.new(name=name, type='SUN')
        ldata.energy = energy
        ldata.color = color
        lobj = bpy.data.objects.new(name=name, object_data=ldata)
        lobj.rotation_euler = rot_euler
        scene.collection.objects.link(lobj)
        return lobj

    # Key cool white
    create_sun("Sun_Key", 4.8, (0.96, 0.98, 1.0),
               (math.radians(52.0), math.radians(18.0), math.radians(-38.0)))
    # Fill soft cool blue
    create_sun("Sun_Fill", 1.8, (0.70, 0.82, 0.95),
               (math.radians(40.0), math.radians(-30.0), math.radians(130.0)))
    # Rim hard warm amber/orange
    create_sun("Sun_Rim", 3.6, (1.0, 0.72, 0.42),
               (math.radians(-45.0), math.radians(25.0), math.radians(-140.0)))
    # Ambient ground bounce
    create_sun("Sun_Bounce", 0.6, (0.40, 0.42, 0.45),
               (math.radians(-50.0), 0.0, math.radians(45.0)))

    # 4. Materials Library (Principled BSDF)
    def create_mat(name, base_color, metallic=0.0, roughness=0.5, emission=None, emission_strength=1.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nodes = m.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = base_color
            bsdf.inputs["Metallic"].default_value = metallic
            bsdf.inputs["Roughness"].default_value = roughness
            if emission:
                bsdf.inputs["Emission Color"].default_value = emission
                bsdf.inputs["Emission Strength"].default_value = emission_strength
        return m

    m_steel_dark = create_mat("M_Steel_Dark", (0.12, 0.13, 0.15, 1.0), metallic=0.88, roughness=0.45)
    m_steel_galv = create_mat("M_Steel_Galv", (0.44, 0.46, 0.48, 1.0), metallic=0.82, roughness=0.38)
    m_rust_metal = create_mat("M_Rust_Metal", (0.32, 0.16, 0.10, 1.0), metallic=0.30, roughness=0.82)
    m_cable_rubber = create_mat("M_Cable_Rubber", (0.04, 0.04, 0.05, 1.0), metallic=0.0, roughness=0.70)
    m_hazard_yellow = create_mat("M_Hazard_Yellow", (0.88, 0.70, 0.08, 1.0), metallic=0.05, roughness=0.45)
    m_beacon_amber = create_mat("M_Beacon_Amber", (1.0, 0.65, 0.12, 1.0), metallic=0.0, roughness=0.20,
                                emission=(1.0, 0.60, 0.08, 1.0), emission_strength=8.0)
    m_copper = create_mat("M_Copper_Coil", (0.78, 0.45, 0.18, 1.0), metallic=0.90, roughness=0.28)
    m_brass = create_mat("M_Brass", (0.82, 0.62, 0.22, 1.0), metallic=0.88, roughness=0.30)
    m_ceramic = create_mat("M_Ceramic_Brown", (0.28, 0.22, 0.18, 1.0), metallic=0.10, roughness=0.30)
    m_grate = create_mat("M_Armor_Galv_Grate", (0.26, 0.28, 0.30, 1.0), metallic=0.85, roughness=0.42)

    # 5. Collections Setup
    col_facade = bpy.data.collections.new("Col_FacadeGreebles")
    col_roof = bpy.data.collections.new("Col_RoofGreebles")
    col_anchors = bpy.data.collections.new("Col_Anchors")
    scene.collection.children.link(col_facade)
    scene.collection.children.link(col_roof)
    scene.collection.children.link(col_anchors)

    # 6. Modeling Helpers
    def new_mesh_obj(name, collection):
        mesh = bpy.data.meshes.new(name + "_Mesh")
        obj = bpy.data.objects.new(name, mesh)
        collection.objects.link(obj)
        return obj

    def assign_mat(obj, mat):
        if mat.name not in [m.name for m in obj.data.materials]:
            obj.data.materials.append(mat)
        return [m.name for m in obj.data.materials].index(mat.name)

    def add_box(bm, center, size, mat_idx=0):
        # center: Vector(x,y,z), size: Vector(dx, dy, dz)
        half = Vector(size) * 0.5
        v = []
        for z in (-half.z, half.z):
            for y in (-half.y, half.y):
                for x in (-half.x, half.x):
                    v.append(bm.verts.new(center + Vector((x, y, z))))
        # 6 faces: -Z, +Z, -Y, +Y, -X, +X
        faces_idx = [
            (0, 1, 3, 2),  # bottom (-Z)
            (4, 6, 7, 5),  # top (+Z)
            (0, 4, 5, 1),  # front (-Y)
            (2, 3, 7, 6),  # back (+Y)
            (0, 2, 6, 4),  # left (-X)
            (1, 5, 7, 3),  # right (+X)
        ]
        created_faces = []
        for idxs in faces_idx:
            f = bm.faces.new([v[i] for i in idxs])
            f.material_index = mat_idx
            created_faces.append(f)
        return created_faces

    def add_cylinder(bm, center, radius, height, axis='Z', segments=16, mat_idx=0):
        v_bottom = []
        v_top = []
        half_h = height * 0.5
        for i in range(segments):
            angle = 2.0 * math.pi * i / segments
            c = math.cos(angle) * radius
            s = math.sin(angle) * radius
            if axis == 'Z':
                p_bot = center + Vector((c, s, -half_h))
                p_top = center + Vector((c, s, half_h))
            elif axis == 'X':
                p_bot = center + Vector((-half_h, c, s))
                p_top = center + Vector((half_h, c, s))
            elif axis == 'Y':
                p_bot = center + Vector((c, -half_h, s))
                p_top = center + Vector((c, half_h, s))
            v_bottom.append(bm.verts.new(p_bot))
            v_top.append(bm.verts.new(p_top))
        
        # Side faces
        for i in range(segments):
            i_next = (i + 1) % segments
            f = bm.faces.new([v_bottom[i], v_bottom[i_next], v_top[i_next], v_top[i]])
            f.material_index = mat_idx
            
        # End caps
        f_bot = bm.faces.new(list(reversed(v_bottom)))
        f_bot.material_index = mat_idx
        f_top = bm.faces.new(v_top)
        f_top.material_index = mat_idx

    # =========================================================================
    # GROUP A: FACADE GREEBLES (Mounting at Y=0, extending into Y<0)
    # =========================================================================
    
    # --- 1. greeble_hvac_single ---
    print("Building greeble_hvac_single...")
    obj_hvac_single = new_mesh_obj("greeble_hvac_single", col_facade)
    m_idx_steel_dark = assign_mat(obj_hvac_single, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_hvac_single, m_steel_galv)
    m_idx_copper = assign_mat(obj_hvac_single, m_copper)
    m_idx_hazard = assign_mat(obj_hvac_single, m_hazard_yellow)

    bm = bmesh.new()
    # Wall mounting plate (Y=0, thickness 0.015, width 0.44, height 0.36)
    add_box(bm, Vector((0.0, -0.0075, 0.0)), Vector((0.44, 0.015, 0.36)), mat_idx=m_idx_steel_dark)
    # 4 corner wall mounting bolts
    for bx in (-0.19, 0.19):
        for bz in (-0.15, 0.15):
            add_cylinder(bm, Vector((bx, -0.018, bz)), radius=0.012, height=0.012, axis='Y', segments=8, mat_idx=m_idx_steel_dark)
    
    # Main HVAC casing (X=0.38, Y=0.25, Z=0.30, centered from Y=-0.015 to Y=-0.265)
    add_box(bm, Vector((0.0, -0.14, 0.0)), Vector((0.38, 0.25, 0.30)), mat_idx=m_idx_steel_galv)
    
    # Recessed front grille cavity (Y=-0.265, depth 0.03, width 0.24, height 0.22)
    add_box(bm, Vector((-0.03, -0.27, 0.0)), Vector((0.24, 0.015, 0.22)), mat_idx=m_idx_steel_dark)
    # 5 horizontal louvers in the grille
    for lz in (-0.08, -0.04, 0.0, 0.04, 0.08):
        add_box(bm, Vector((-0.03, -0.278, lz)), Vector((0.23, 0.012, 0.015)), mat_idx=m_idx_steel_dark)
    
    # Fan hub & 4 blades inside the grille cavity
    add_cylinder(bm, Vector((-0.03, -0.25, 0.0)), radius=0.032, height=0.02, axis='Y', segments=12, mat_idx=m_idx_steel_dark)
    for fa in (0, 45, 90, 135):
        rad = math.radians(fa)
        dx = math.cos(rad) * 0.065
        dz = math.sin(rad) * 0.065
        add_box(bm, Vector((-0.03 + dx, -0.25, dz)), Vector((0.05, 0.01, 0.025)), mat_idx=m_idx_steel_galv)

    # Right side service hatch panel (visible at +X)
    add_box(bm, Vector((0.192, -0.14, 0.0)), Vector((0.01, 0.16, 0.20)), mat_idx=m_idx_steel_dark)
    # Small yellow hazard indicator label on hatch
    add_box(bm, Vector((0.198, -0.14, 0.05)), Vector((0.005, 0.08, 0.04)), mat_idx=m_idx_hazard)

    # Drainage copper tube exiting bottom (X=-0.10, Y=-0.14, Z=-0.15 dropping down to Z=-0.25)
    add_cylinder(bm, Vector((-0.10, -0.14, -0.19)), radius=0.01, height=0.08, axis='Z', segments=8, mat_idx=m_idx_copper)
    add_cylinder(bm, Vector((-0.10, -0.16, -0.23)), radius=0.01, height=0.05, axis='Y', segments=8, mat_idx=m_idx_copper)

    bm.to_mesh(obj_hvac_single.data)
    bm.free()
    obj_hvac_single.data.update()

    # --- 2. greeble_hvac_heavy ---
    print("Building greeble_hvac_heavy...")
    obj_hvac_heavy = new_mesh_obj("greeble_hvac_heavy", col_facade)
    m_idx_steel_dark = assign_mat(obj_hvac_heavy, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_hvac_heavy, m_steel_galv)
    m_idx_grate = assign_mat(obj_hvac_heavy, m_grate)
    m_idx_cable = assign_mat(obj_hvac_heavy, m_cable_rubber)
    m_idx_hazard = assign_mat(obj_hvac_heavy, m_hazard_yellow)

    bm = bmesh.new()
    # 2 Vertical wall mount rails (X = +-0.28, Y=0)
    for rx in (-0.28, 0.28):
        add_box(bm, Vector((rx, -0.01, 0.0)), Vector((0.05, 0.02, 0.52)), mat_idx=m_idx_steel_dark)
        for bz in (-0.22, 0.0, 0.22):
            add_cylinder(bm, Vector((rx, -0.022, bz)), radius=0.014, height=0.012, axis='Y', segments=8, mat_idx=m_idx_steel_dark)

    # 2 Lower diagonal gusset support struts (X = +-0.28, from Z=-0.22, Y=-0.38 back to Z=-0.38, Y=0)
    for sx in (-0.28, 0.28):
        # Diagonal strut
        add_box(bm, Vector((sx, -0.18, -0.30)), Vector((0.04, 0.28, 0.03)), mat_idx=m_idx_steel_dark)
        add_box(bm, Vector((sx, -0.01, -0.38)), Vector((0.06, 0.02, 0.08)), mat_idx=m_idx_steel_dark)

    # Main heavy chassis (Width 0.70, Depth 0.40, Height 0.44; Y from -0.02 to -0.42, Z from -0.22 to +0.22)
    add_box(bm, Vector((0.0, -0.22, 0.0)), Vector((0.70, 0.40, 0.44)), mat_idx=m_idx_steel_dark)

    # 2 Dual circular fan cowls on front face (X = +-0.18, Y=-0.42)
    for fx in (-0.18, 0.18):
        add_cylinder(bm, Vector((fx, -0.43, 0.0)), radius=0.14, height=0.03, axis='Y', segments=20, mat_idx=m_idx_steel_galv)
        # Inner protective wire grille
        add_cylinder(bm, Vector((fx, -0.44, 0.0)), radius=0.125, height=0.01, axis='Y', segments=16, mat_idx=m_idx_grate)
        # Central hub
        add_cylinder(bm, Vector((fx, -0.448, 0.0)), radius=0.035, height=0.02, axis='Y', segments=12, mat_idx=m_idx_steel_dark)

    # Overhead slanted rain hood / visor (extends from Y=0, Z=0.22 down to Y=-0.46, Z=0.18)
    add_box(bm, Vector((0.0, -0.23, 0.24)), Vector((0.74, 0.46, 0.03)), mat_idx=m_idx_steel_galv)
    # Front hazard warning lip on visor
    add_box(bm, Vector((0.0, -0.46, 0.235)), Vector((0.74, 0.02, 0.04)), mat_idx=m_idx_hazard)

    # External corrugated flexible duct on right side (+X=0.35) curving back into wall
    # Modeled as segmented torus / ring sections
    for i in range(12):
        t = i / 11.0
        # Curve from (0.35, -0.25, 0.0) around to (0.35, -0.02, 0.12)
        dy = -0.25 * (1.0 - t) - 0.02 * t
        dz = 0.0 * (1.0 - t) + 0.12 * t + math.sin(t * math.pi) * 0.08
        r = 0.045 if (i % 2 == 0) else 0.052
        add_cylinder(bm, Vector((0.36, dy, dz)), radius=r, height=0.025, axis='Y', segments=12, mat_idx=m_idx_cable)

    bm.to_mesh(obj_hvac_heavy.data)
    bm.free()
    obj_hvac_heavy.data.update()

    # --- 3. greeble_balcony_narrow ---
    print("Building greeble_balcony_narrow...")
    obj_balcony_narrow = new_mesh_obj("greeble_balcony_narrow", col_facade)
    m_idx_steel_dark = assign_mat(obj_balcony_narrow, m_steel_dark)
    m_idx_grate = assign_mat(obj_balcony_narrow, m_grate)

    bm = bmesh.new()
    # Wall ledger angle bar (Y=0, X=0.86, Z=0.0)
    add_box(bm, Vector((0.0, -0.015, 0.0)), Vector((0.86, 0.03, 0.06)), mat_idx=m_idx_steel_dark)
    # Perimeter steel channel frame for floor (Width 0.86, Depth 0.45 from Y=0 to Y=-0.45)
    # Left, right, and front edge beams
    add_box(bm, Vector((-0.415, -0.225, 0.0)), Vector((0.03, 0.45, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.415, -0.225, 0.0)), Vector((0.03, 0.45, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.0, -0.435, 0.0)), Vector((0.86, 0.03, 0.06)), mat_idx=m_idx_steel_dark)
    
    # Inset floor grating (open mesh deck)
    add_box(bm, Vector((0.0, -0.225, 0.01)), Vector((0.80, 0.40, 0.015)), mat_idx=m_idx_grate)

    # Railing: height 0.45m above floor (Z=0.03 to Z=0.48)
    # 4 corner vertical posts
    for px in (-0.415, 0.415):
        for py in (-0.02, -0.435):
            add_box(bm, Vector((px, py, 0.25)), Vector((0.025, 0.025, 0.46)), mat_idx=m_idx_steel_dark)
    # Top handrails (left, right, front)
    add_box(bm, Vector((-0.415, -0.225, 0.47)), Vector((0.03, 0.45, 0.025)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.415, -0.225, 0.47)), Vector((0.03, 0.45, 0.025)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.0, -0.435, 0.47)), Vector((0.86, 0.03, 0.025)), mat_idx=m_idx_steel_dark)
    # Mid-rails (Z=0.24)
    add_box(bm, Vector((-0.415, -0.225, 0.24)), Vector((0.02, 0.45, 0.015)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.415, -0.225, 0.24)), Vector((0.02, 0.45, 0.015)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.0, -0.435, 0.24)), Vector((0.86, 0.02, 0.015)), mat_idx=m_idx_steel_dark)

    # Lower triangular cantilever support struts (angled at ~45° down to Y=0, Z=-0.42)
    for sx in (-0.32, 0.32):
        # Diagonal strut
        add_box(bm, Vector((sx, -0.20, -0.20)), Vector((0.03, 0.32, 0.03)), mat_idx=m_idx_steel_dark)
        # Wall anchor pad
        add_box(bm, Vector((sx, -0.01, -0.42)), Vector((0.08, 0.02, 0.10)), mat_idx=m_idx_steel_dark)
        add_cylinder(bm, Vector((sx, -0.022, -0.42)), radius=0.015, height=0.012, axis='Y', segments=8, mat_idx=m_idx_steel_dark)

    bm.to_mesh(obj_balcony_narrow.data)
    bm.free()
    obj_balcony_narrow.data.update()

    # --- 4. greeble_balcony_wide ---
    print("Building greeble_balcony_wide...")
    obj_balcony_wide = new_mesh_obj("greeble_balcony_wide", col_facade)
    m_idx_steel_dark = assign_mat(obj_balcony_wide, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_balcony_wide, m_steel_galv)
    m_idx_grate = assign_mat(obj_balcony_wide, m_grate)
    m_idx_rust = assign_mat(obj_balcony_wide, m_rust_metal)
    m_idx_hazard = assign_mat(obj_balcony_wide, m_hazard_yellow)
    m_idx_cable = assign_mat(obj_balcony_wide, m_cable_rubber)

    bm = bmesh.new()
    # Wide floor perimeter (Width 1.35, Depth 0.50 from Y=0 to Y=-0.50)
    add_box(bm, Vector((0.0, -0.015, 0.0)), Vector((1.35, 0.03, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((-0.66, -0.25, 0.0)), Vector((0.03, 0.50, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.66, -0.25, 0.0)), Vector((0.03, 0.50, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.0, -0.485, 0.0)), Vector((1.35, 0.03, 0.06)), mat_idx=m_idx_steel_dark)
    # Grate floor deck
    add_box(bm, Vector((0.0, -0.25, 0.01)), Vector((1.28, 0.44, 0.015)), mat_idx=m_idx_grate)

    # 3 Under-slung diagonal truss brackets (at X = -0.50, 0.0, +0.50 down to Z=-0.44, Y=0)
    for tx in (-0.50, 0.0, 0.50):
        add_box(bm, Vector((tx, -0.22, -0.22)), Vector((0.04, 0.36, 0.035)), mat_idx=m_idx_steel_dark)
        add_box(bm, Vector((tx, -0.01, -0.44)), Vector((0.08, 0.02, 0.10)), mat_idx=m_idx_steel_dark)

    # Railings (Posts at X = -0.66, -0.22, 0.22, 0.66)
    for rx in (-0.66, -0.22, 0.22, 0.66):
        add_box(bm, Vector((rx, -0.485, 0.25)), Vector((0.025, 0.025, 0.46)), mat_idx=m_idx_steel_dark)
    for py in (-0.02, -0.25):
        add_box(bm, Vector((-0.66, py, 0.25)), Vector((0.025, 0.025, 0.46)), mat_idx=m_idx_steel_dark)
        add_box(bm, Vector((0.66, py, 0.25)), Vector((0.025, 0.025, 0.46)), mat_idx=m_idx_steel_dark)
    # Top handrails with hazard yellow accents
    add_box(bm, Vector((0.0, -0.485, 0.47)), Vector((1.35, 0.03, 0.025)), mat_idx=m_idx_hazard)
    add_box(bm, Vector((-0.66, -0.25, 0.47)), Vector((0.03, 0.50, 0.025)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.66, -0.25, 0.47)), Vector((0.03, 0.50, 0.025)), mat_idx=m_idx_steel_dark)

    # Heavy Tool Chest on Left Side (X = -0.42, Y = -0.25, resting on deck Z=0.03..0.22)
    add_box(bm, Vector((-0.42, -0.25, 0.12)), Vector((0.32, 0.20, 0.18)), mat_idx=m_idx_rust)
    # Tool chest lid & handle
    add_box(bm, Vector((-0.42, -0.25, 0.22)), Vector((0.34, 0.22, 0.025)), mat_idx=m_idx_steel_galv)
    add_box(bm, Vector((-0.42, -0.34, 0.16)), Vector((0.06, 0.02, 0.03)), mat_idx=m_idx_steel_dark)

    # Electrical Terminal / Junction Box on Right Side (X = 0.44, Y = -0.12, Z = 0.16)
    add_box(bm, Vector((0.44, -0.12, 0.16)), Vector((0.18, 0.14, 0.22)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.44, -0.192, 0.16)), Vector((0.12, 0.01, 0.12)), mat_idx=m_idx_hazard)
    # Rubber conduit pipe to wall
    add_cylinder(bm, Vector((0.44, -0.05, 0.16)), radius=0.02, height=0.10, axis='Y', segments=10, mat_idx=m_idx_cable)

    bm.to_mesh(obj_balcony_wide.data)
    bm.free()
    obj_balcony_wide.data.update()

    # --- 5. greeble_ladder_caged ---
    print("Building greeble_ladder_caged...")
    obj_ladder_caged = new_mesh_obj("greeble_ladder_caged", col_facade)
    m_idx_steel_dark = assign_mat(obj_ladder_caged, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_ladder_caged, m_steel_galv)

    bm = bmesh.new()
    # 4 Wall standoff brackets at Z = +-0.50, X = +-0.18 (Y from 0 to -0.16)
    for bx in (-0.18, 0.18):
        for bz in (-0.50, 0.50):
            add_box(bm, Vector((bx, -0.01, bz)), Vector((0.07, 0.02, 0.07)), mat_idx=m_idx_steel_dark)
            add_cylinder(bm, Vector((bx, -0.08, bz)), radius=0.016, height=0.16, axis='Y', segments=8, mat_idx=m_idx_steel_dark)

    # 2 Vertical ladder stringer rails (at X = +-0.18, Y = -0.16, Z = -0.70 to +0.70)
    for lx in (-0.18, 0.18):
        add_box(bm, Vector((lx, -0.16, 0.0)), Vector((0.03, 0.04, 1.40)), mat_idx=m_idx_steel_dark)

    # 7 Horizontal round ladder rungs (spaced 0.20m apart)
    for rz in (-0.60, -0.40, -0.20, 0.0, 0.20, 0.40, 0.60):
        add_cylinder(bm, Vector((0.0, -0.16, rz)), radius=0.012, height=0.36, axis='X', segments=10, mat_idx=m_idx_steel_galv)

    # Safety Cage: 3 semi-circular hoops at Z = -0.35, 0.0, +0.35
    # Radius = 0.28m, centered at (0, -0.16) extending forward to Y = -0.44
    for hz in (-0.35, 0.0, 0.35):
        # Semi-circular hoop created by connecting arc segments
        segments = 10
        arc_pts = []
        for i in range(segments + 1):
            angle = math.pi * i / segments  # 0 to pi
            ay = -0.16 - math.sin(angle) * 0.28
            ax = -math.cos(angle) * 0.28
            arc_pts.append(Vector((ax, ay, hz)))
        for i in range(segments):
            p1, p2 = arc_pts[i], arc_pts[i+1]
            mid = (p1 + p2) * 0.5
            seg_len = (p2 - p1).length
            add_box(bm, mid, Vector((0.02, 0.02, 0.025)), mat_idx=m_idx_steel_dark)

    # 5 Vertical safety straps binding the cage hoops from Z=-0.45 to Z=+0.45
    for a_deg in (30, 60, 90, 120, 150):
        rad = math.radians(a_deg)
        vy = -0.16 - math.sin(rad) * 0.28
        vx = -math.cos(rad) * 0.28
        add_box(bm, Vector((vx, vy, 0.0)), Vector((0.015, 0.015, 0.90)), mat_idx=m_idx_steel_dark)

    bm.to_mesh(obj_ladder_caged.data)
    bm.free()
    obj_ladder_caged.data.update()

    # =========================================================================
    # GROUP B: ROOF GREEBLES (Mounting at Z=0, extending into Z>0)
    # =========================================================================

    # --- 6. greeble_roof_tank_cylindrical ---
    print("Building greeble_roof_tank_cylindrical...")
    obj_roof_tank = new_mesh_obj("greeble_roof_tank_cylindrical", col_roof)
    m_idx_steel_dark = assign_mat(obj_roof_tank, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_roof_tank, m_steel_galv)
    m_idx_brass = assign_mat(obj_roof_tank, m_brass)
    m_idx_hazard = assign_mat(obj_roof_tank, m_hazard_yellow)

    bm = bmesh.new()
    # 2 Saddle supports resting on Z=0 (X = +-0.26)
    for sx in (-0.26, 0.26):
        # Base plate on Z=0
        add_box(bm, Vector((sx, 0.0, 0.015)), Vector((0.14, 0.44, 0.03)), mat_idx=m_idx_steel_dark)
        # 4 anchor bolts
        for by in (-0.18, 0.18):
            add_cylinder(bm, Vector((sx, by, 0.035)), radius=0.014, height=0.02, axis='Z', segments=8, mat_idx=m_idx_steel_dark)
        # Curved cradle upright
        add_box(bm, Vector((sx, 0.0, 0.16)), Vector((0.08, 0.38, 0.26)), mat_idx=m_idx_steel_dark)

    # Horizontal cylindrical tank (Axis along X, Length 0.90, Diameter 0.46, Center Z=0.34)
    add_cylinder(bm, Vector((0.0, 0.0, 0.34)), radius=0.23, height=0.86, axis='X', segments=24, mat_idx=m_idx_steel_galv)
    # Rounded/torispherical end domes
    for ex in (-0.43, 0.43):
        add_cylinder(bm, Vector((ex, 0.0, 0.34)), radius=0.21, height=0.06, axis='X', segments=20, mat_idx=m_idx_steel_dark)

    # 3 Stiffener reinforcing rings around the cylinder
    for rx in (-0.26, 0.0, 0.26):
        add_cylinder(bm, Vector((rx, 0.0, 0.34)), radius=0.242, height=0.035, axis='X', segments=24, mat_idx=m_idx_steel_dark)

    # Piping & Valve Assembly on +X side:
    # Pipe elbow out of dome at X=0.46, Z=0.34, bending down to Z=0.10
    add_cylinder(bm, Vector((0.49, 0.0, 0.34)), radius=0.035, height=0.08, axis='X', segments=12, mat_idx=m_idx_steel_dark)
    add_cylinder(bm, Vector((0.53, 0.0, 0.22)), radius=0.035, height=0.24, axis='Z', segments=12, mat_idx=m_idx_steel_dark)
    # Valve body with brass handwheel
    add_box(bm, Vector((0.53, 0.0, 0.22)), Vector((0.09, 0.09, 0.08)), mat_idx=m_idx_steel_dark)
    add_cylinder(bm, Vector((0.53, -0.07, 0.22)), radius=0.055, height=0.018, axis='Y', segments=16, mat_idx=m_idx_brass)
    # Pressure gauge dial facing camera
    add_cylinder(bm, Vector((0.53, -0.06, 0.31)), radius=0.032, height=0.015, axis='Y', segments=12, mat_idx=m_idx_steel_galv)

    # Roof penetration flange at Z=0
    add_cylinder(bm, Vector((0.53, 0.0, 0.02)), radius=0.065, height=0.04, axis='Z', segments=12, mat_idx=m_idx_steel_dark)

    bm.to_mesh(obj_roof_tank.data)
    bm.free()
    obj_roof_tank.data.update()

    # --- 7. greeble_roof_vent_mushroom ---
    print("Building greeble_roof_vent_mushroom...")
    obj_vent_mushroom = new_mesh_obj("greeble_roof_vent_mushroom", col_roof)
    m_idx_steel_dark = assign_mat(obj_vent_mushroom, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_vent_mushroom, m_steel_galv)
    m_idx_grate = assign_mat(obj_vent_mushroom, m_grate)

    bm = bmesh.new()
    # Base mounting ring on Z=0 (Diameter 0.38, Height 0.03)
    add_cylinder(bm, Vector((0.0, 0.0, 0.015)), radius=0.19, height=0.03, axis='Z', segments=20, mat_idx=m_idx_steel_dark)
    # 8 Hex perimeter bolts
    for i in range(8):
        ang = 2.0 * math.pi * i / 8.0
        bx = math.cos(ang) * 0.16
        by = math.sin(ang) * 0.16
        add_cylinder(bm, Vector((bx, by, 0.035)), radius=0.012, height=0.015, axis='Z', segments=8, mat_idx=m_idx_steel_dark)

    # Vertical riser duct sleeve (Radius 0.12, Height 0.28 from Z=0.03 to Z=0.31)
    add_cylinder(bm, Vector((0.0, 0.0, 0.17)), radius=0.12, height=0.28, axis='Z', segments=20, mat_idx=m_idx_steel_dark)

    # Protective circular wire mesh grill (Z=0.28 to Z=0.40, Radius 0.18)
    add_cylinder(bm, Vector((0.0, 0.0, 0.34)), radius=0.175, height=0.12, axis='Z', segments=20, mat_idx=m_idx_grate)

    # Flared mushroom cowl hood cap (Z=0.40 to Z=0.49, Radius 0.25)
    add_cylinder(bm, Vector((0.0, 0.0, 0.42)), radius=0.25, height=0.04, axis='Z', segments=24, mat_idx=m_idx_steel_galv)
    add_cylinder(bm, Vector((0.0, 0.0, 0.46)), radius=0.22, height=0.04, axis='Z', segments=24, mat_idx=m_idx_steel_galv)
    add_cylinder(bm, Vector((0.0, 0.0, 0.49)), radius=0.15, height=0.025, axis='Z', segments=20, mat_idx=m_idx_steel_galv)

    # Central forged steel lifting eye-bolt on top
    add_cylinder(bm, Vector((0.0, 0.0, 0.52)), radius=0.022, height=0.04, axis='Z', segments=12, mat_idx=m_idx_steel_dark)
    add_cylinder(bm, Vector((0.0, 0.0, 0.55)), radius=0.035, height=0.018, axis='Y', segments=12, mat_idx=m_idx_steel_dark)

    bm.to_mesh(obj_vent_mushroom.data)
    bm.free()
    obj_vent_mushroom.data.update()

    # --- 8. greeble_roof_comm_dish ---
    print("Building greeble_roof_comm_dish...")
    obj_comm_dish = new_mesh_obj("greeble_roof_comm_dish", col_roof)
    m_idx_steel_dark = assign_mat(obj_comm_dish, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_comm_dish, m_steel_galv)
    m_idx_brass = assign_mat(obj_comm_dish, m_brass)
    m_idx_cable = assign_mat(obj_comm_dish, m_cable_rubber)

    bm = bmesh.new()
    # Triangular 3-point tripod base frame on Z=0 (Radius 0.32)
    for i in range(3):
        ang = 2.0 * math.pi * i / 3.0 + math.radians(30.0)
        px = math.cos(ang) * 0.30
        py = math.sin(ang) * 0.30
        # Mounting pad on Z=0
        add_box(bm, Vector((px, py, 0.015)), Vector((0.09, 0.09, 0.03)), mat_idx=m_idx_steel_dark)
        add_cylinder(bm, Vector((px, py, 0.035)), radius=0.012, height=0.015, axis='Z', segments=8, mat_idx=m_idx_steel_dark)
        # Inward strut to central mast
        mid = Vector((px * 0.5, py * 0.5, 0.16))
        add_box(bm, mid, Vector((0.04, 0.04, 0.28)), mat_idx=m_idx_steel_dark)

    # Central tubular mast (Z=0.0 to Z=0.46, Radius 0.05)
    add_cylinder(bm, Vector((0.0, 0.0, 0.23)), radius=0.05, height=0.46, axis='Z', segments=16, mat_idx=m_idx_steel_dark)

    # Gimbal / Elevation swivel mount assembly at Z=0.46..0.56
    add_box(bm, Vector((0.0, 0.0, 0.50)), Vector((0.14, 0.14, 0.10)), mat_idx=m_idx_steel_galv)
    add_cylinder(bm, Vector((0.0, 0.0, 0.50)), radius=0.06, height=0.16, axis='X', segments=12, mat_idx=m_idx_steel_dark)

    # Dish Center positioned at (-0.04, 0.04, 0.62), tilted 35 deg elevation
    # Parabolic dish approximated with concentric layered dishes
    dish_center = Vector((-0.04, 0.04, 0.62))
    dish_rot = Euler((math.radians(32.0), math.radians(-18.0), math.radians(45.0)), 'XYZ')
    
    # 3 Concentric rings forming parabolic contour
    for rad, depth in ((0.30, 0.0), (0.24, -0.04), (0.16, -0.07), (0.08, -0.09)):
        loc = dish_center + Vector((0, 0, depth))
        add_cylinder(bm, loc, radius=rad, height=0.03, axis='Z', segments=24, mat_idx=m_idx_steel_galv)
    
    # Dish rim band
    add_cylinder(bm, dish_center + Vector((0, 0, 0.01)), radius=0.31, height=0.02, axis='Z', segments=24, mat_idx=m_idx_steel_dark)

    # 3 Struts supporting feed horn in front of dish
    feed_pos = dish_center + Vector((-0.05, -0.05, 0.20))
    for i in range(3):
        ang = 2.0 * math.pi * i / 3.0
        rx = math.cos(ang) * 0.26
        ry = math.sin(ang) * 0.26
        rim_pt = dish_center + Vector((rx, ry, 0.02))
        strut_mid = (rim_pt + feed_pos) * 0.5
        add_box(bm, strut_mid, Vector((0.015, 0.015, 0.22)), mat_idx=m_idx_steel_dark)

    # Cylindrical feed horn with brass tip
    add_cylinder(bm, feed_pos, radius=0.035, height=0.06, axis='Z', segments=12, mat_idx=m_idx_brass)

    # Coaxial cable loop from feed horn to mast
    for i in range(8):
        t = i / 7.0
        c_pos = feed_pos * (1.0 - t) + Vector((0.0, 0.0, 0.40)) * t + Vector((0.06 * math.sin(t * math.pi), 0.06 * math.sin(t * math.pi), -0.04))
        add_cylinder(bm, c_pos, radius=0.012, height=0.03, axis='Z', segments=8, mat_idx=m_idx_cable)

    bm.to_mesh(obj_comm_dish.data)
    bm.free()
    obj_comm_dish.data.update()

    # --- 9. greeble_roof_beacon ---
    print("Building greeble_roof_beacon...")
    obj_roof_beacon = new_mesh_obj("greeble_roof_beacon", col_roof)
    m_idx_steel_dark = assign_mat(obj_roof_beacon, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_roof_beacon, m_steel_galv)
    m_idx_beacon = assign_mat(obj_roof_beacon, m_beacon_amber)

    bm = bmesh.new()
    # Base plate on Z=0 (0.22 x 0.22 x 0.02)
    add_box(bm, Vector((0.0, 0.0, 0.01)), Vector((0.22, 0.22, 0.02)), mat_idx=m_idx_steel_dark)
    # 4 corner gusset triangles
    for gx in (-0.08, 0.08):
        for gy in (-0.08, 0.08):
            add_box(bm, Vector((gx, gy, 0.05)), Vector((0.03, 0.03, 0.08)), mat_idx=m_idx_steel_dark)
    
    # Power junction box at base (0.12 x 0.10 x 0.12, Z=0.02..0.14)
    add_box(bm, Vector((0.0, 0.0, 0.08)), Vector((0.12, 0.10, 0.12)), mat_idx=m_idx_steel_dark)

    # Vertical tubular mast (Z=0.14 to Z=0.52, Radius 0.035)
    add_cylinder(bm, Vector((0.0, 0.0, 0.33)), radius=0.035, height=0.38, axis='Z', segments=14, mat_idx=m_idx_steel_dark)

    # Lantern mounting flange at Z=0.52
    add_cylinder(bm, Vector((0.0, 0.0, 0.525)), radius=0.09, height=0.02, axis='Z', segments=16, mat_idx=m_idx_steel_galv)

    # Cylindrical Fresnel amber emission lantern (Z=0.535 to Z=0.695, Radius 0.065)
    add_cylinder(bm, Vector((0.0, 0.0, 0.615)), radius=0.065, height=0.16, axis='Z', segments=16, mat_idx=m_idx_beacon)

    # 4 Vertical protective guard cage bars around lantern
    for i in range(4):
        ang = math.pi * 0.5 * i + math.radians(45.0)
        bx = math.cos(ang) * 0.08
        by = math.sin(ang) * 0.08
        add_cylinder(bm, Vector((bx, by, 0.615)), radius=0.007, height=0.18, axis='Z', segments=8, mat_idx=m_idx_steel_dark)

    # Top conical rain cap with lightning arrestor spire (Z=0.70 to Z=0.82)
    add_cylinder(bm, Vector((0.0, 0.0, 0.705)), radius=0.095, height=0.02, axis='Z', segments=16, mat_idx=m_idx_steel_galv)
    add_cylinder(bm, Vector((0.0, 0.0, 0.735)), radius=0.05, height=0.04, axis='Z', segments=12, mat_idx=m_idx_steel_galv)
    add_cylinder(bm, Vector((0.0, 0.0, 0.79)), radius=0.008, height=0.10, axis='Z', segments=8, mat_idx=m_idx_steel_galv)

    bm.to_mesh(obj_roof_beacon.data)
    bm.free()
    obj_roof_beacon.data.update()

    # =========================================================================
    # GROUP C: SPAN ANCHORS & CONNECTORS (Mounting at Y=0, extending into Y<0)
    # =========================================================================

    # --- 10. greeble_cable_junction_wall ---
    print("Building greeble_cable_junction_wall...")
    obj_cable_junction = new_mesh_obj("greeble_cable_junction_wall", col_anchors)
    m_idx_steel_dark = assign_mat(obj_cable_junction, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_cable_junction, m_steel_galv)
    m_idx_ceramic = assign_mat(obj_cable_junction, m_ceramic)
    m_idx_brass = assign_mat(obj_cable_junction, m_brass)
    m_idx_cable = assign_mat(obj_cable_junction, m_cable_rubber)

    bm = bmesh.new()
    # Heavy wall mounting plate (Y=0, Width 0.26, Height 0.40, Thickness 0.02)
    add_box(bm, Vector((0.0, -0.01, 0.0)), Vector((0.26, 0.02, 0.40)), mat_idx=m_idx_steel_dark)
    # 4 Heavy wall anchor bolts
    for bx in (-0.10, 0.10):
        for bz in (-0.16, 0.16):
            add_cylinder(bm, Vector((bx, -0.022, bz)), radius=0.015, height=0.015, axis='Y', segments=8, mat_idx=m_idx_steel_dark)

    # Cantilever arm extending forward (Y from 0.0 to -0.32, Z from -0.04 to +0.04)
    add_box(bm, Vector((0.0, -0.16, 0.0)), Vector((0.08, 0.32, 0.08)), mat_idx=m_idx_steel_dark)
    # Lower diagonal gusset strut (angled from Y=-0.28, Z=-0.04 to Y=0, Z=-0.26)
    add_box(bm, Vector((0.0, -0.14, -0.14)), Vector((0.04, 0.24, 0.03)), mat_idx=m_idx_steel_dark)

    # Horizontal cross traverse bar at the tip (Width 0.54 along X, Y = -0.32)
    add_box(bm, Vector((0.0, -0.32, 0.0)), Vector((0.54, 0.06, 0.06)), mat_idx=m_idx_steel_dark)

    # 3 High-voltage tiered ceramic insulators (at X = -0.18, 0.0, +0.18)
    for ix in (-0.18, 0.0, 0.18):
        # Base mounting stud
        add_cylinder(bm, Vector((ix, -0.32, 0.04)), radius=0.02, height=0.03, axis='Z', segments=10, mat_idx=m_idx_steel_galv)
        # 3 Tiered conical ceramic sheds
        for sz, srad in ((0.07, 0.045), (0.11, 0.040), (0.15, 0.035)):
            add_cylinder(bm, Vector((ix, -0.32, sz)), radius=srad, height=0.03, axis='Z', segments=14, mat_idx=m_idx_ceramic)
        # Top brass terminal clamp & cable shackle eyelet
        add_cylinder(bm, Vector((ix, -0.32, 0.18)), radius=0.02, height=0.04, axis='Z', segments=10, mat_idx=m_idx_brass)
        add_cylinder(bm, Vector((ix, -0.32, 0.21)), radius=0.025, height=0.015, axis='Y', segments=10, mat_idx=m_idx_brass)
        # Cable jumper loop going into wall conduit
        add_cylinder(bm, Vector((ix, -0.20, 0.08)), radius=0.012, height=0.22, axis='Y', segments=8, mat_idx=m_idx_cable)

    bm.to_mesh(obj_cable_junction.data)
    bm.free()
    obj_cable_junction.data.update()

    # --- 11. greeble_pipe_bracket ---
    print("Building greeble_pipe_bracket...")
    obj_pipe_bracket = new_mesh_obj("greeble_pipe_bracket", col_anchors)
    m_idx_steel_dark = assign_mat(obj_pipe_bracket, m_steel_dark)
    m_idx_steel_galv = assign_mat(obj_pipe_bracket, m_steel_galv)

    bm = bmesh.new()
    # Wall mounting flange (Y=0, Width 0.32, Height 0.38, Thickness 0.025)
    add_box(bm, Vector((0.0, -0.0125, 0.0)), Vector((0.32, 0.025, 0.38)), mat_idx=m_idx_steel_dark)
    # 4 Anchor bolts
    for bx in (-0.12, 0.12):
        for bz in (-0.15, 0.15):
            add_cylinder(bm, Vector((bx, -0.026, bz)), radius=0.016, height=0.015, axis='Y', segments=8, mat_idx=m_idx_steel_dark)

    # Cantilever bracket arm with deep triangular gusset (Y to -0.30, Z to -0.26)
    add_box(bm, Vector((0.0, -0.16, 0.0)), Vector((0.10, 0.30, 0.06)), mat_idx=m_idx_steel_dark)
    add_box(bm, Vector((0.0, -0.14, -0.12)), Vector((0.04, 0.24, 0.20)), mat_idx=m_idx_steel_dark)

    # Semicircular lower saddle cradle (Center at Y = -0.30, Z = 0.0, Radius 0.11)
    add_cylinder(bm, Vector((0.0, -0.30, 0.0)), radius=0.125, height=0.10, axis='X', segments=20, mat_idx=m_idx_steel_dark)
    # Upper split clamp strap with clamping ears
    add_cylinder(bm, Vector((0.0, -0.30, 0.0)), radius=0.128, height=0.06, axis='X', segments=20, mat_idx=m_idx_steel_galv)
    # Clamp ears with clamping bolts at Y = -0.17 and Y = -0.43
    for cy in (-0.18, -0.42):
        add_box(bm, Vector((0.0, cy, 0.0)), Vector((0.08, 0.04, 0.03)), mat_idx=m_idx_steel_dark)
        add_cylinder(bm, Vector((0.0, cy, 0.0)), radius=0.012, height=0.08, axis='Z', segments=8, mat_idx=m_idx_steel_galv)

    # Insulated industrial utility pipe passing horizontally through clamp (along X axis, length 0.50, Radius 0.10)
    add_cylinder(bm, Vector((0.0, -0.30, 0.0)), radius=0.10, height=0.50, axis='X', segments=24, mat_idx=m_idx_steel_galv)
    # Raised circumferential seam and joining pipe flange at +X=0.22
    add_cylinder(bm, Vector((0.22, -0.30, 0.0)), radius=0.118, height=0.035, axis='X', segments=24, mat_idx=m_idx_steel_dark)

    bm.to_mesh(obj_pipe_bracket.data)
    bm.free()
    obj_pipe_bracket.data.update()

    # 7. Apply All Transforms (Scale=True)
    all_greebles = [
        obj_hvac_single, obj_hvac_heavy, obj_balcony_narrow, obj_balcony_wide, obj_ladder_caged,
        obj_roof_tank, obj_vent_mushroom, obj_comm_dish, obj_roof_beacon,
        obj_cable_junction, obj_pipe_bracket
    ]
    for obj in all_greebles:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        obj.select_set(False)

    # 8. Save Master 3D Scene
    models_dir = "c:/dev/MegaProject/assets/models"
    os.makedirs(models_dir, exist_ok=True)
    blend_path = os.path.join(models_dir, "greebles_master.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"Master scene saved to: {blend_path}")

    # 9. Automated High-Res 512x512 Rendering Pipeline
    scratch_dir = "c:/dev/MegaProject/scratch"
    os.makedirs(scratch_dir, exist_ok=True)
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512

    # Camera framing specifications for each asset: (target Vector, ortho_scale)
    framing_specs = {
        "greeble_hvac_single": (Vector((0.0, -0.14, 0.0)), 0.65),
        "greeble_hvac_heavy": (Vector((0.0, -0.22, 0.0)), 0.95),
        "greeble_balcony_narrow": (Vector((0.0, -0.22, 0.0)), 1.15),
        "greeble_balcony_wide": (Vector((0.0, -0.25, 0.0)), 1.65),
        "greeble_ladder_caged": (Vector((0.0, -0.20, 0.0)), 1.65),
        "greeble_roof_tank_cylindrical": (Vector((0.0, 0.0, 0.30)), 1.25),
        "greeble_roof_vent_mushroom": (Vector((0.0, 0.0, 0.28)), 0.75),
        "greeble_roof_comm_dish": (Vector((0.0, 0.0, 0.42)), 1.10),
        "greeble_roof_beacon": (Vector((0.0, 0.0, 0.40)), 1.05),
        "greeble_cable_junction_wall": (Vector((0.0, -0.20, 0.0)), 0.85),
        "greeble_pipe_bracket": (Vector((0.0, -0.22, 0.0)), 0.85),
    }

    # Hide all greebles initially
    for obj in all_greebles:
        obj.hide_render = True

    print("Rendering 11 individual greeble sprites (512x512)...")
    rendered_files = {}
    fwd = Vector((-math.sqrt(6)/4, math.sqrt(6)/4, -0.5))

    for obj in all_greebles:
        name = obj.name
        target, ortho_scale = framing_specs[name]
        
        # Position camera at target - 30.0 * fwd
        cam.location = target - 30.0 * fwd
        cam.data.ortho_scale = ortho_scale
        
        # Unhide target object
        obj.hide_render = False
        
        out_png = os.path.join(scratch_dir, f"raw_{name}.png")
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        rendered_files[name] = out_png
        print(f"Rendered: {out_png}")
        
        # Re-hide
        obj.hide_render = True

    print("=== GREEBLES 3D MODELING AND RENDERING COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    create_greebles()
