#!/usr/bin/env python3
"""
scripts/tools/generate_greebles_atlas.py

Generates procedural sprite atlas for facade and roof greebles:
assets/sprites/decor/megastructure_greebles_atlas.png (256x256 px).

Grid layout: 4x4 cells of 64x64 pixels each.
Every greeble is drawn with crisp architectural proportions,
centered at (cx + 32, cy + 32), designed for scale 0.25..0.35 in Godot (resulting in 12..22 px game scale).

- Row 0 (Facade Greebles):
  (0, 0): HVAC Single (compact wall-mounted exhaust unit)
  (1, 0): HVAC Double (industrial twin-fan cooling unit)
  (2, 0): Balcony Service (compact metal grating catwalk with rails)
  (3, 0): Balcony Wide (observation ledge with support brackets)
- Row 1 (Wall Utilities):
  (0, 1): Conduit Vertical (slender armored cable channel with junction box)
  (1, 1): Ladder Safety (slender cage service ladder)
  (2, 1): Hazard Sign (compact hazard plaque with terminal)
  (3, 1): Wall Cable Anchor (mounting bracket with ceramic insulators)
- Row 2 (Roof Greebles):
  (0, 2): Roof Vent Mushroom (mushroom exhaust cap on mounting flange)
  (1, 2): Roof Tank (horizontal coolant cylinder on saddles)
  (2, 2): Roof Comm Dish (parabolic antenna on tripod)
  (3, 2): Roof Warning Beacon (slender aviation beacon mast)
- Row 3 (Alley & Spans):
  (0, 3): Pipe Bracket (wall clamp with pipe segment)
  (1, 3): Transformer Box (compact electrical enclosure with cooling ribs)
  (2, 3): Steam Exhaust (angled pressure relief pipe)
  (3, 3): Structural Spur (diagonal concrete foundation buttress)
"""

import os
import math
from PIL import Image, ImageDraw

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DECOR_DIR = os.path.join(PROJECT_ROOT, 'assets', 'sprites', 'decor')
os.makedirs(DECOR_DIR, exist_ok=True)

def generate_greebles_atlas():
    w, h = 256, 256
    cell_w, cell_h = 64, 64
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)

    # Color Palette - Aegis-Hive Brutalist Industrial
    c_metal_dark = (32, 36, 42, 255)
    c_metal_mid = (54, 62, 72, 255)
    c_metal_light = (86, 96, 110, 255)
    c_grate = (68, 76, 88, 255)
    c_rust = (124, 58, 28, 255)
    c_hazard_yellow = (240, 175, 35, 255)
    c_amber_glow = (250, 165, 30, 255)
    c_cyan_glow = (45, 195, 225, 255)
    c_red_glow = (225, 45, 35, 255)
    c_cable = (22, 24, 28, 255)

    # ----------------------------------------------------
    # Cell (0, 0): HVAC Single (compact wall-mounted unit)
    # Centered at (32, 32), size ~26x24
    # ----------------------------------------------------
    cx, cy = 0 * cell_w, 0 * cell_h
    # Wall mounting backplate
    draw.rectangle([cx + 17, cy + 20, cx + 47, cy + 44], fill=c_metal_dark)
    # Main outer box with bevel
    draw.rectangle([cx + 19, cy + 22, cx + 45, cy + 42], fill=c_metal_mid, outline=c_metal_dark)
    # Circular recessed fan opening
    draw.ellipse([cx + 23, cy + 24, cx + 37, cy + 38], fill=c_metal_dark, outline=c_metal_light)
    # 4 Fan blades
    fcx, fcy = cx + 30, cy + 31
    for angle in [0, 90, 180, 270]:
        rad = math.radians(angle + 20)
        bx = fcx + int(5 * math.cos(rad))
        by = fcy + int(5 * math.sin(rad))
        draw.line([(fcx, fcy), (bx, by)], fill=c_metal_light, width=1)
    # Side access panel and LED
    draw.rectangle([cx + 39, cy + 25, cx + 43, cy + 39], fill=c_metal_dark)
    draw.ellipse([cx + 40, cy + 27, cx + 42, cy + 29], fill=c_cyan_glow)
    # Bottom drainage pipe
    draw.line([(cx + 25, cy + 43), (cx + 25, cy + 48)], fill=c_rust, width=1)

    # ----------------------------------------------------
    # Cell (1, 0): HVAC Double (industrial twin-fan unit)
    # Centered at (32, 32), size ~38x26
    # ----------------------------------------------------
    cx, cy = 1 * cell_w, 0 * cell_h
    # Main cabinet
    draw.rectangle([cx + 13, cy + 20, cx + 51, cy + 44], fill=c_metal_mid, outline=c_metal_dark)
    # Two fan ports
    for off_x in [cx + 23, cx + 41]:
        draw.ellipse([off_x - 7, cy + 32 - 7, off_x + 7, cy + 32 + 7], fill=c_metal_dark, outline=c_metal_light)
        draw.line([(off_x - 5, cy + 32), (off_x + 5, cy + 32)], fill=c_metal_light, width=1)
        draw.line([(off_x, cy + 32 - 5), (off_x, cy + 32 + 5)], fill=c_metal_light, width=1)
    # Top manifold line
    draw.line([(cx + 17, cy + 18), (cx + 47, cy + 18)], fill=c_metal_light, width=2)
    draw.line([(cx + 23, cy + 18), (cx + 23, cy + 20)], fill=c_metal_dark, width=1)
    draw.line([(cx + 41, cy + 18), (cx + 41, cy + 20)], fill=c_metal_dark, width=1)

    # ----------------------------------------------------
    # Cell (2, 0): Balcony Service (compact grating catwalk)
    # Centered at (32, 32), size ~32x22
    # ----------------------------------------------------
    cx, cy = 2 * cell_w, 0 * cell_h
    # Grate platform floor (isometric 2:1)
    p_floor = [(cx + 16, cy + 34), (cx + 32, cy + 26), (cx + 48, cy + 34), (cx + 32, cy + 42)]
    draw.polygon(p_floor, fill=c_grate, outline=c_metal_dark)
    # Slotted grating lines
    for gx in range(cx + 22, cx + 43, 4):
        draw.line([(gx, cy + 31), (gx + 4, cy + 35)], fill=c_metal_dark, width=1)
    # Safety handrails (thin 1px)
    draw.line([(cx + 16, cy + 34), (cx + 16, cy + 24)], fill=c_metal_light, width=1)
    draw.line([(cx + 32, cy + 42), (cx + 32, cy + 32)], fill=c_metal_light, width=1)
    draw.line([(cx + 48, cy + 34), (cx + 48, cy + 24)], fill=c_metal_light, width=1)
    draw.line([(cx + 16, cy + 24), (cx + 32, cy + 32), (cx + 48, cy + 24)], fill=c_hazard_yellow, width=1)
    # Triangular support braces beneath
    draw.line([(cx + 22, cy + 38), (cx + 25, cy + 48)], fill=c_metal_dark, width=2)
    draw.line([(cx + 42, cy + 38), (cx + 39, cy + 48)], fill=c_metal_dark, width=2)

    # ----------------------------------------------------
    # Cell (3, 0): Balcony Wide (observation ledge)
    # Centered at (32, 32), size ~38x24
    # ----------------------------------------------------
    cx, cy = 3 * cell_w, 0 * cell_h
    p_wide = [(cx + 12, cy + 35), (cx + 32, cy + 25), (cx + 52, cy + 35), (cx + 32, cy + 45)]
    draw.polygon(p_wide, fill=c_metal_mid, outline=c_metal_dark)
    # Rails
    draw.line([(cx + 12, cy + 35), (cx + 12, cy + 23)], fill=c_metal_light, width=1)
    draw.line([(cx + 32, cy + 45), (cx + 32, cy + 33)], fill=c_metal_light, width=1)
    draw.line([(cx + 52, cy + 35), (cx + 52, cy + 23)], fill=c_metal_light, width=1)
    draw.line([(cx + 12, cy + 23), (cx + 32, cy + 33), (cx + 52, cy + 23)], fill=c_metal_light, width=1)
    # Hazard edge
    draw.line([(cx + 17, cy + 38), (cx + 32, cy + 45)], fill=c_hazard_yellow, width=1)
    # Cantilever gussets
    draw.polygon([(cx + 18, cy + 40), (cx + 22, cy + 50), (cx + 18, cy + 50)], fill=c_metal_dark)
    draw.polygon([(cx + 46, cy + 40), (cx + 42, cy + 50), (cx + 46, cy + 50)], fill=c_metal_dark)

    # ----------------------------------------------------
    # Cell (0, 1): Conduit Vertical (slender armored cable channel)
    # Centered at (32, 32), size ~14x52
    # ----------------------------------------------------
    cx, cy = 0 * cell_w, 1 * cell_h
    # Main cable run
    draw.line([(cx + 32, cy + 8), (cx + 32, cy + 56)], fill=c_cable, width=4)
    draw.line([(cx + 31, cy + 8), (cx + 31, cy + 56)], fill=c_metal_light, width=1)
    # Compact junction box
    draw.rectangle([cx + 27, cy + 26, cx + 37, cy + 38], fill=c_metal_mid, outline=c_metal_dark)
    draw.ellipse([cx + 33, cy + 29, cx + 35, cy + 31], fill=c_amber_glow)
    # Cable wall brackets
    for by in [14, 46]:
        draw.line([(cx + 28, cy + by), (cx + 36, cy + by)], fill=c_metal_light, width=1)

    # ----------------------------------------------------
    # Cell (1, 1): Ladder Safety (slender cage ladder)
    # Centered at (32, 32), size ~16x50
    # ----------------------------------------------------
    cx, cy = 1 * cell_w, 1 * cell_h
    lx = cx + 32
    # Side rails
    draw.line([(lx - 5, cy + 8), (lx - 5, cy + 56)], fill=c_metal_light, width=1)
    draw.line([(lx + 5, cy + 8), (lx + 5, cy + 56)], fill=c_metal_light, width=1)
    # Rungs
    for ry in range(cy + 12, cy + 54, 5):
        draw.line([(lx - 5, ry), (lx + 5, ry)], fill=c_metal_mid, width=1)
    # Safety hoops (cage)
    for hy in range(cy + 16, cy + 50, 9):
        draw.arc([lx - 9, hy - 4, lx + 9, hy + 4], start=0, end=180, fill=c_hazard_yellow, width=1)

    # ----------------------------------------------------
    # Cell (2, 1): Hazard Sign & Terminal
    # Centered at (32, 32), size ~20x26
    # ----------------------------------------------------
    cx, cy = 2 * cell_w, 1 * cell_h
    # Base placard
    draw.rectangle([cx + 22, cy + 20, cx + 42, cy + 44], fill=c_metal_dark, outline=c_metal_mid)
    # Hazard yellow stripe header
    draw.rectangle([cx + 24, cy + 22, cx + 40, cy + 26], fill=c_hazard_yellow)
    # Cyan display screen
    draw.rectangle([cx + 25, cy + 29, cx + 39, cy + 40], fill=(10, 24, 32, 255), outline=c_cyan_glow)
    draw.line([(cx + 27, cy + 32), (cx + 37, cy + 32)], fill=c_cyan_glow, width=1)
    draw.line([(cx + 27, cy + 35), (cx + 35, cy + 35)], fill=c_cyan_glow, width=1)

    # ----------------------------------------------------
    # Cell (3, 1): Wall Cable Anchor Bracket
    # Centered at (32, 32), size ~22x22
    # ----------------------------------------------------
    cx, cy = 3 * cell_w, 1 * cell_h
    # Wall plate
    draw.polygon([(cx + 22, cy + 32), (cx + 32, cy + 24), (cx + 42, cy + 32), (cx + 32, cy + 40)], fill=c_metal_dark, outline=c_metal_light)
    # Insulator pins
    for ox, oy in [(-5, 0), (5, -3), (0, 4)]:
        draw.ellipse([cx + 32 + ox - 3, cy + 32 + oy - 3, cx + 32 + ox + 3, cy + 32 + oy + 3], fill=(190, 200, 215, 255), outline=c_metal_dark)
    # Cable hanging tail
    draw.line([(cx + 32, cy + 36), (cx + 30, cy + 48)], fill=c_cable, width=2)

    # ----------------------------------------------------
    # Cell (0, 2): Roof Vent Mushroom
    # Centered at (32, 32), size ~24x26
    # ----------------------------------------------------
    cx, cy = 0 * cell_w, 2 * cell_h
    # Base collar
    draw.ellipse([cx + 24, cy + 38, cx + 40, cy + 46], fill=c_metal_dark, outline=c_metal_mid)
    # Riser pipe
    draw.rectangle([cx + 28, cy + 26, cx + 36, cy + 42], fill=c_metal_mid, outline=c_metal_dark)
    # Cone cap
    draw.polygon([(cx + 20, cy + 26), (cx + 44, cy + 26), (cx + 32, cy + 18)], fill=c_metal_light, outline=c_metal_dark)
    # Dark shadow slot
    draw.line([(cx + 23, cy + 27), (cx + 41, cy + 27)], fill=(12, 14, 18, 255), width=1)

    # ----------------------------------------------------
    # Cell (1, 2): Roof Tank (horizontal coolant cylinder)
    # Centered at (32, 32), size ~32x22
    # ----------------------------------------------------
    cx, cy = 1 * cell_w, 2 * cell_h
    # Support saddles
    draw.polygon([(cx + 20, cy + 36), (cx + 25, cy + 44), (cx + 18, cy + 44)], fill=c_metal_dark)
    draw.polygon([(cx + 44, cy + 36), (cx + 49, cy + 44), (cx + 42, cy + 44)], fill=c_metal_dark)
    # Cylinder tank
    draw.rounded_rectangle([cx + 16, cy + 23, cx + 48, cy + 37], radius=5, fill=c_metal_light, outline=c_metal_dark)
    # Weld seam rings
    draw.line([(cx + 26, cy + 23), (cx + 26, cy + 37)], fill=c_metal_dark, width=1)
    draw.line([(cx + 38, cy + 23), (cx + 38, cy + 37)], fill=c_metal_dark, width=1)
    # Small gauge dial
    draw.ellipse([cx + 30, cy + 27, cx + 34, cy + 31], fill=(230, 235, 240, 255), outline=c_metal_dark)
    draw.line([(cx + 32, cy + 29), (cx + 33, cy + 28)], fill=c_red_glow, width=1)

    # ----------------------------------------------------
    # Cell (2, 2): Roof Comm Dish (parabolic microwave dish)
    # Centered at (32, 32), size ~26x28
    # ----------------------------------------------------
    cx, cy = 2 * cell_w, 2 * cell_h
    # Tripod legs
    draw.line([(cx + 32, cy + 34), (cx + 22, cy + 46)], fill=c_metal_dark, width=1)
    draw.line([(cx + 32, cy + 34), (cx + 42, cy + 46)], fill=c_metal_dark, width=1)
    draw.line([(cx + 32, cy + 34), (cx + 32, cy + 47)], fill=c_metal_dark, width=1)
    # Angled dish ellipse
    draw.ellipse([cx + 22, cy + 16, cx + 44, cy + 30], fill=c_metal_light, outline=c_metal_dark)
    # Feed horn
    draw.line([(cx + 33, cy + 23), (cx + 38, cy + 17)], fill=c_metal_dark, width=1)
    draw.ellipse([cx + 37, cy + 15, cx + 40, cy + 18], fill=c_amber_glow)

    # ----------------------------------------------------
    # Cell (3, 2): Roof Warning Beacon (slender strobe mast)
    # Centered at (32, 32), size ~12x36
    # ----------------------------------------------------
    cx, cy = 3 * cell_w, 2 * cell_h
    # Base collar
    draw.rectangle([cx + 27, cy + 44, cx + 37, cy + 48], fill=c_metal_dark)
    # Mast rod
    draw.line([(cx + 32, cy + 16), (cx + 32, cy + 44)], fill=c_metal_light, width=2)
    # Strobe housing
    draw.ellipse([cx + 28, cy + 14, cx + 36, cy + 22], fill=c_amber_glow, outline=c_hazard_yellow)
    # Lightning rod tip
    draw.line([(cx + 32, cy + 10), (cx + 32, cy + 14)], fill=c_metal_dark, width=1)

    # ----------------------------------------------------
    # Cell (0, 3): Pipe Bracket (wall clamp with pipe)
    # Centered at (32, 32), size ~26x26
    # ----------------------------------------------------
    cx, cy = 0 * cell_w, 3 * cell_h
    # Wall plate
    draw.rectangle([cx + 18, cy + 24, cx + 24, cy + 40], fill=c_metal_dark)
    # Diagonal strut
    draw.line([(cx + 21, cy + 34), (cx + 36, cy + 26)], fill=c_metal_light, width=2)
    # Pipe section
    draw.line([(cx + 28, cy + 18), (cx + 46, cy + 36)], fill=c_rust, width=4)
    # Clamp band
    draw.ellipse([cx + 32, cy + 22, cx + 42, cy + 32], outline=c_metal_dark, width=1)

    # ----------------------------------------------------
    # Cell (1, 3): Transformer Box (electrical enclosure)
    # Centered at (32, 32), size ~24x26
    # ----------------------------------------------------
    cx, cy = 1 * cell_w, 3 * cell_h
    # Isometric box
    draw.polygon([(cx + 22, cy + 26), (cx + 32, cy + 21), (cx + 42, cy + 26), (cx + 32, cy + 31)], fill=c_metal_light)
    draw.polygon([(cx + 22, cy + 26), (cx + 32, cy + 31), (cx + 32, cy + 45), (cx + 22, cy + 40)], fill=c_metal_mid, outline=c_metal_dark)
    draw.polygon([(cx + 32, cy + 31), (cx + 42, cy + 26), (cx + 42, cy + 40), (cx + 32, cy + 45)], fill=c_metal_dark, outline=c_metal_mid)
    # Cooling fins
    for fy in range(cy + 33, cy + 42, 3):
        draw.line([(cx + 24, fy), (cx + 30, fy + 3)], fill=c_metal_dark, width=1)
    # Yellow voltage bolt
    draw.line([(cx + 35, cy + 32), (cx + 38, cy + 36), (cx + 36, cy + 37), (cx + 39, cy + 41)], fill=c_hazard_yellow, width=1)

    # ----------------------------------------------------
    # Cell (2, 3): Steam Exhaust (angled pipe)
    # Centered at (32, 32), size ~22x26
    # ----------------------------------------------------
    cx, cy = 2 * cell_w, 3 * cell_h
    # Pipe
    draw.line([(cx + 26, cy + 44), (cx + 26, cy + 32), (cx + 38, cy + 24)], fill=c_metal_light, width=4)
    # Beveled nozzle
    draw.polygon([(cx + 35, cy + 26), (cx + 41, cy + 22), (cx + 44, cy + 26), (cx + 38, cy + 30)], fill=c_metal_dark)
    # Steam puff
    draw.ellipse([cx + 41, cy + 18, cx + 49, cy + 24], fill=(215, 230, 245, 120))

    # ----------------------------------------------------
    # Cell (3, 3): Structural Spur (concrete foundation buttress)
    # Centered at (32, 32), size ~24x28
    # ----------------------------------------------------
    cx, cy = 3 * cell_w, 3 * cell_h
    draw.polygon([(cx + 20, cy + 22), (cx + 28, cy + 20), (cx + 44, cy + 46), (cx + 34, cy + 49)], fill=c_metal_mid, outline=c_metal_dark)
    draw.polygon([(cx + 20, cy + 22), (cx + 34, cy + 49), (cx + 28, cy + 49), (cx + 17, cy + 25)], fill=c_metal_dark)
    # Ground anchor bolts
    draw.ellipse([cx + 28, cy + 47, cx + 31, cy + 50], fill=c_rust)
    draw.ellipse([cx + 36, cy + 44, cx + 39, cy + 47], fill=c_rust)

    out_file = os.path.join(DECOR_DIR, 'megastructure_greebles_atlas.png')
    im.save(out_file)
    print(f"Generated {out_file} ({w}x{h})")

if __name__ == '__main__':
    generate_greebles_atlas()
