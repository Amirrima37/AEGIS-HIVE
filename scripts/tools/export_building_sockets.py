#!/usr/bin/env python3
"""
scripts/tools/export_building_sockets.py
Extracts and projects 3D cable/bridge sockets (SOCK_*) from Blender 5.2 .blend files
into res://data/visuals/building_sockets.json using the canonical Aegis-Hive projection:
  S = 32 * sqrt(2) px/m
  u_px = 32.0 * (X_b + Y_b)
  v_px = 16.0 * (X_b - Y_b) - 16.0 * sqrt(6.0) * Z_b
"""

import json
import math
import os
import bpy
from mathutils import Vector

PROJECT_ROOT = r"c:\dev\MegaProject"
OUT_JSON = os.path.join(PROJECT_ROOT, "data", "visuals", "building_sockets.json")

V_SCALE = 16.0 * math.sqrt(6.0)  # 39.191835884530846

def project_m_to_px(xb: float, yb: float, zb: float) -> dict:
    u_px = 32.0 * (xb + yb)
    v_px = 16.0 * (xb - yb) - V_SCALE * zb
    return {
        "x": round(xb, 3),
        "y": round(yb, 3),
        "z": round(zb, 3),
        "u_px": round(u_px, 2),
        "v_px": round(v_px, 2),
    }

def collect_mesh_bounds(col) -> tuple[Vector, Vector]:
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    found = False
    for obj in col.all_objects:
        if obj.type != 'MESH':
            continue
        found = True
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            mins.x = min(mins.x, wc.x)
            mins.y = min(mins.y, wc.y)
            mins.z = min(mins.z, wc.z)
            maxs.x = max(maxs.x, wc.x)
            maxs.y = max(maxs.y, wc.y)
            maxs.z = max(maxs.z, wc.z)
    if not found:
        return Vector((-1.0, -1.0, 0.0)), Vector((1.0, 1.0, 2.0))
    return mins, maxs

def extract_from_blend(blend_rel: str, mapping: dict, sockets_out: dict) -> None:
    blend_path = os.path.join(PROJECT_ROOT, blend_rel)
    if not os.path.exists(blend_path):
        return
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    for col_name, info in mapping.items():
        b_id = info["id"]
        tile_span = info["tiles"]
        col = bpy.data.collections.get(col_name)
        if not col:
            continue

        explicit_empties = [o for o in col.all_objects if o.type == 'EMPTY' and o.name.startswith("SOCK_")]
        mins, maxs = collect_mesh_bounds(col)

        # Normalize XY scale if Blender meshes use 1x1 scale for multi-tile buildings
        raw_w = max(0.01, maxs.x - mins.x)
        target_w = tile_span * 2.0
        scale_factor = 1.0
        if abs(raw_w - target_w) > 0.6 and b_id == "command_center":
            scale_factor = target_w / raw_w

        z_base = mins.z if mins.z < -0.1 else 0.0
        entries = []

        if explicit_empties:
            for e in sorted(explicit_empties, key=lambda o: o.name):
                loc = e.matrix_world.translation
                xb = loc.x * scale_factor
                yb = loc.y * scale_factor
                zb = max(0.4, (loc.z - z_base) * scale_factor)
                kind = "bridge" if "BRIDGE" in e.name else "cable"
                pt = project_m_to_px(xb, yb, zb)
                pt["name"] = e.name
                pt["kind"] = kind
                entries.append(pt)
        else:
            # Derive clean roof-corner perimeter sockets inside 75% roof bounding box
            roof_z = max(0.5, (maxs.z - z_base) * scale_factor * 0.86)
            hx = max(0.45, ((maxs.x - mins.x) * 0.5) * scale_factor * 0.58)
            hy = max(0.45, ((maxs.y - mins.y) * 0.5) * scale_factor * 0.58)
            cx = ((mins.x + maxs.x) * 0.5) * scale_factor
            cy = ((mins.y + maxs.y) * 0.5) * scale_factor
            corners = [
                ("SOCK_CABLE_NW", cx - hx, cy + hy, roof_z),
                ("SOCK_CABLE_NE", cx + hx, cy + hy, roof_z),
                ("SOCK_CABLE_SE", cx + hx, cy - hy, roof_z),
                ("SOCK_CABLE_SW", cx - hx, cy - hy, roof_z),
            ]
            for name, xb, yb, zb in corners:
                pt = project_m_to_px(xb, yb, zb)
                pt["name"] = name
                pt["kind"] = "cable"
                entries.append(pt)

        sockets_out[b_id] = {
            "tile_size": [tile_span, tile_span],
            "source_blend": blend_rel.replace("\\", "/"),
            "sockets": entries,
        }

def main() -> None:
    sockets_out = {}

    buildings_map = {
        "Building_CommandCenter": {"id": "command_center", "tiles": 3},
        "Building_FusionReactor": {"id": "fusion_reactor", "tiles": 2},
        "Building_Quarry": {"id": "quarry", "tiles": 2},
        "Building_Factory": {"id": "factory", "tiles": 2},
        "Building_HabitationBlock": {"id": "habitation_block", "tiles": 1},
        "Building_Habitation_2x2": {"id": "habitation_block_2x2", "tiles": 2},
        "Building_Substation_2x2": {"id": "substation_2x2", "tiles": 2},
        "Building_SupportPillar": {"id": "support_pillar", "tiles": 1},
        "Building_ExcavationRig": {"id": "excavation_rig", "tiles": 2},
        "Building_PowerCable": {"id": "power_cable", "tiles": 1},
        "Building_Conveyor": {"id": "conveyor", "tiles": 1},
        "Building_ShaftElevator": {"id": "shaft_elevator", "tiles": 2},
        "Building_Warehouse": {"id": "warehouse", "tiles": 2},
        "Building_DefenseWall": {"id": "defense_wall", "tiles": 1},
        "Building_AutocannonTurret": {"id": "autocannon_turret", "tiles": 1},
        "Building_HeavyRailgun": {"id": "heavy_railgun", "tiles": 2},
        "Building_ShieldGenerator": {"id": "shield_generator", "tiles": 2},
        "Building_MunitionsFactory": {"id": "munitions_factory", "tiles": 2},
        "Building_SensorTower": {"id": "sensor_tower", "tiles": 1},
        "Building_RepairDepot": {"id": "repair_depot", "tiles": 2},
        "Building_ArmorDeck": {"id": "armor_deck", "tiles": 2},
    }

    stage5_map = {
        "Building_ResearchCenter": {"id": "research_center", "tiles": 2},
        "Building_PlanetaryShield": {"id": "planetary_shield", "tiles": 3},
        "Building_DeepDrill": {"id": "deep_drill", "tiles": 2},
        "Building_PositronAccelerator": {"id": "positron_accelerator", "tiles": 2},
    }

    stage4_map = {
        "Enemy_EntityCoreHarbinger": {"id": "entity_core_harbinger", "tiles": 3},
    }

    extract_from_blend(os.path.join("assets", "models", "buildings_master.blend"), buildings_map, sockets_out)
    extract_from_blend(os.path.join("assets", "models", "stage5_megaprojects_master.blend"), stage5_map, sockets_out)
    extract_from_blend(os.path.join("assets", "models", "stage4_combat_master.blend"), stage4_map, sockets_out)

    # Also register the new Stage 6 2x2 sorting boiler hub
    boiler_pts = []
    for name, xb, yb, zb in [
        ("SOCK_CABLE_NW", -1.1, 1.1, 2.3),
        ("SOCK_CABLE_NE", 1.1, 1.1, 2.3),
        ("SOCK_CABLE_SE", 1.1, -1.1, 2.3),
        ("SOCK_CABLE_SW", -1.1, -1.1, 2.3),
    ]:
        p = project_m_to_px(xb, yb, zb)
        p["name"] = name
        p["kind"] = "cable"
        boiler_pts.append(p)
    sockets_out["sorting_boiler_hub_2x2"] = {
        "tile_size": [2, 2],
        "source_blend": "assets/models/decor_master.blend",
        "sockets": boiler_pts,
    }

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    payload = {
        "schema_version": 1,
        "projection": "dimetric_2_1_60_0_45",
        "px_per_meter": round(32.0 * math.sqrt(2.0), 6),
        "buildings": sockets_out,
    }
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
    print(f"Exported {len(sockets_out)} building socket sets to {OUT_JSON}")

if __name__ == "__main__":
    main()
