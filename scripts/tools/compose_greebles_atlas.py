"""
Aegis-Hive Greebles Atlas Composer
Processes raw 512x512 renders of all modular greebles:
1. Performs alpha crop (tight bounding box with safety padding).
2. Saves individual cropped sprites and high-res raw renders into assets/sprites/decor/.
3. Assembles the in-game 256x256 sprite atlas (4x4 grid of 64x64 cells) exactly matching
   FacadeGreebleSolver (res://scripts/world/solvers/facade_greeble_solver.gd):
   CELL_SIZE = 64.0, ATLAS_COLS = 4.
4. Assembles high-res master atlas 1024x1024 (4x4 grid of 256x256 cells).
5. Generates atlas metadata JSON: assets/sprites/decor/megastructure_greebles_atlas.json.
"""

import os
import json
from PIL import Image

def compose_atlas():
    scratch_dir = r"c:\dev\MegaProject\scratch"
    decor_dir = r"c:\dev\MegaProject\assets\sprites\decor"
    os.makedirs(decor_dir, exist_ok=True)

    # 11 Core Greebles mapped to the 16 slots of GreebleType in FacadeGreebleSolver
    slot_mapping = {
        0: {"id": "greeble_hvac_single", "group": "Col_FacadeGreebles", "name": "HVAC_SINGLE", "src": "greeble_hvac_single"},
        1: {"id": "greeble_hvac_heavy", "group": "Col_FacadeGreebles", "name": "HVAC_DOUBLE", "src": "greeble_hvac_heavy"},
        2: {"id": "greeble_balcony_narrow", "group": "Col_FacadeGreebles", "name": "BALCONY_SERVICE", "src": "greeble_balcony_narrow"},
        3: {"id": "greeble_balcony_wide", "group": "Col_FacadeGreebles", "name": "BALCONY_WIDE", "src": "greeble_balcony_wide"},
        4: {"id": "greeble_conduit_vertical", "group": "Col_FacadeGreebles", "name": "CONDUIT_VERTICAL", "src": "greeble_cable_junction_wall"},
        5: {"id": "greeble_ladder_caged", "group": "Col_FacadeGreebles", "name": "LADDER_SAFETY", "src": "greeble_ladder_caged"},
        6: {"id": "greeble_hazard_sign", "group": "Col_FacadeGreebles", "name": "HAZARD_SIGN", "src": "greeble_hvac_heavy"},
        7: {"id": "greeble_cable_junction_wall", "group": "Col_Anchors", "name": "WALL_CABLE_ANCHOR", "src": "greeble_cable_junction_wall"},
        8: {"id": "greeble_roof_vent_mushroom", "group": "Col_RoofGreebles", "name": "ROOF_VENT_MUSHROOM", "src": "greeble_roof_vent_mushroom"},
        9: {"id": "greeble_roof_tank_cylindrical", "group": "Col_RoofGreebles", "name": "ROOF_TANK", "src": "greeble_roof_tank_cylindrical"},
        10: {"id": "greeble_roof_comm_dish", "group": "Col_RoofGreebles", "name": "ROOF_COMM_DISH", "src": "greeble_roof_comm_dish"},
        11: {"id": "greeble_roof_beacon", "group": "Col_RoofGreebles", "name": "ROOF_WARNING_BEACON", "src": "greeble_roof_beacon"},
        12: {"id": "greeble_pipe_bracket", "group": "Col_Anchors", "name": "PIPE_BRACKET", "src": "greeble_pipe_bracket"},
        13: {"id": "greeble_transformer_box", "group": "Col_RoofGreebles", "name": "TRANSFORMER_BOX", "src": "greeble_hvac_single"},
        14: {"id": "greeble_steam_exhaust", "group": "Col_FacadeGreebles", "name": "STEAM_EXHAUST", "src": "greeble_roof_vent_mushroom"},
        15: {"id": "greeble_structural_spur", "group": "Col_FacadeGreebles", "name": "STRUCTURAL_SPUR", "src": "greeble_pipe_bracket"}
    }

    core_11_ids = [
        "greeble_hvac_single",
        "greeble_hvac_heavy",
        "greeble_balcony_narrow",
        "greeble_balcony_wide",
        "greeble_ladder_caged",
        "greeble_roof_tank_cylindrical",
        "greeble_roof_vent_mushroom",
        "greeble_roof_comm_dish",
        "greeble_roof_beacon",
        "greeble_cable_junction_wall",
        "greeble_pipe_bracket"
    ]

    # Load and crop core 11 renders
    cropped_images = {}
    raw_images = {}

    for gid in core_11_ids:
        raw_path = os.path.join(scratch_dir, f"raw_{gid}.png")
        if not os.path.exists(raw_path):
            raise FileNotFoundError(f"Missing raw render: {raw_path}")

        im_raw = Image.open(raw_path).convert("RGBA")
        raw_images[gid] = im_raw

        # Save raw 512 in decor
        raw_dest = os.path.join(decor_dir, f"{gid}_raw512.png")
        im_raw.save(raw_dest, "PNG")

        bbox = im_raw.getbbox() or (0, 0, 512, 512)
        pad = 4
        crop_box = (
            max(0, bbox[0] - pad),
            max(0, bbox[1] - pad),
            min(512, bbox[2] + pad),
            min(512, bbox[3] + pad)
        )
        im_cropped = im_raw.crop(crop_box)
        cropped_images[gid] = im_cropped

        # Save individual cropped sprite
        cropped_dest = os.path.join(decor_dir, f"{gid}.png")
        im_cropped.save(cropped_dest, "PNG")

    # -------------------------------------------------------------------------
    # 1. Standard In-Game Atlas: 256x256 px (4x4 cells of 64x64 px)
    # -------------------------------------------------------------------------
    atlas_256 = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    # 2. Master High-Res Atlas: 1024x1024 px (4x4 cells of 256x256 px)
    atlas_1024 = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))

    metadata = {
        "atlas_file": "megastructure_greebles_atlas.png",
        "atlas_size": [256, 256],
        "cell_size": [64, 64],
        "cols": 4,
        "rows": 4,
        "slots": {}
    }

    cols = 4
    for slot_idx in range(16):
        info = slot_mapping[slot_idx]
        src_id = info["src"]
        im_src = cropped_images[src_id]
        cw, ch = im_src.size

        col = slot_idx % cols
        row = slot_idx // cols

        # --- A. Fit into 64x64 cell (max dimension 58px) ---
        max_fit_64 = 58
        scale_64 = min(max_fit_64 / cw, max_fit_64 / ch)
        w_64 = max(1, int(cw * scale_64))
        h_64 = max(1, int(ch * scale_64))
        im_cell_64 = im_src.resize((w_64, h_64), Image.Resampling.LANCZOS)

        cell_x_64 = col * 64
        cell_y_64 = row * 64
        paste_x_64 = cell_x_64 + (64 - w_64) // 2
        paste_y_64 = cell_y_64 + (64 - h_64) // 2
        atlas_256.paste(im_cell_64, (paste_x_64, paste_y_64), im_cell_64)

        # --- B. Fit into 256x256 cell (max dimension 236px) ---
        max_fit_256 = 236
        scale_256 = min(max_fit_256 / cw, max_fit_256 / ch)
        w_256 = max(1, int(cw * scale_256))
        h_256 = max(1, int(ch * scale_256))
        im_cell_256 = im_src.resize((w_256, h_256), Image.Resampling.LANCZOS)

        cell_x_256 = col * 256
        cell_y_256 = row * 256
        paste_x_256 = cell_x_256 + (256 - w_256) // 2
        paste_y_256 = cell_y_256 + (256 - h_256) // 2
        atlas_1024.paste(im_cell_256, (paste_x_256, paste_y_256), im_cell_256)

        metadata["slots"][str(slot_idx)] = {
            "id": info["id"],
            "name": info["name"],
            "group": info["group"],
            "source_asset": src_id,
            "region_rect_256": [cell_x_64, cell_y_64, 64, 64],
            "sprite_rect_256": [paste_x_64, paste_y_64, w_64, h_64],
            "region_rect_1024": [cell_x_256, cell_y_256, 256, 256],
            "sprite_rect_1024": [paste_x_256, paste_y_256, w_256, h_256]
        }

    # Save In-Game 256x256 Atlas
    atlas_256_path = os.path.join(decor_dir, "megastructure_greebles_atlas.png")
    atlas_256.save(atlas_256_path, "PNG")
    print(f"[SUCCESS] Saved in-game atlas (256x256, 64x64 cells): {atlas_256_path}")

    # Save High-Res 1024x1024 Master Atlas
    atlas_1024_path = os.path.join(decor_dir, "megastructure_greebles_atlas_raw1024.png")
    atlas_1024.save(atlas_1024_path, "PNG")
    print(f"[SUCCESS] Saved high-res master atlas (1024x1024): {atlas_1024_path}")

    # Save Metadata JSON
    json_path = os.path.join(decor_dir, "megastructure_greebles_atlas.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(metadata, f, indent=2)
    print(f"[SUCCESS] Saved atlas metadata: {json_path}")

if __name__ == "__main__":
    compose_atlas()
