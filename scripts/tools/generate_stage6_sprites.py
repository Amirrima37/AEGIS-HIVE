#!/usr/bin/env python3
"""
scripts/tools/generate_stage6_sprites.py

Generates procedural fallback sprites and atlas for Stage 6:
1. assets/sprites/buildings/habitation_block_2x2.png
2. assets/sprites/buildings/substation_2x2.png
3. assets/sprites/terrain/ore_iron_tile.png
4. assets/sprites/terrain/ore_crystal_tile.png
5. assets/sprites/decor/megastructure_decor_atlas.png
"""

import os
import math
from PIL import Image, ImageDraw

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
BUILDINGS_DIR = os.path.join(PROJECT_ROOT, 'assets', 'sprites', 'buildings')
TERRAIN_DIR = os.path.join(PROJECT_ROOT, 'assets', 'sprites', 'terrain')
DECOR_DIR = os.path.join(PROJECT_ROOT, 'assets', 'sprites', 'decor')

os.makedirs(BUILDINGS_DIR, exist_ok=True)
os.makedirs(TERRAIN_DIR, exist_ok=True)
os.makedirs(DECOR_DIR, exist_ok=True)

def generate_habitation_2x2():
    w, h = 256, 256
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)

    # Base footprint: 2x2 diamond (256 x 128)
    # Bottom vertex at y = 253, top at y = 125, left at x = 0, y = 189, right at x = 255, y = 189
    bot_y = 253
    left_x, left_y = 0, 189
    right_x, right_y = 255, 189
    top_x, top_y = 128, 125

    # Base foundation slab
    draw.polygon([(top_x, top_y), (right_x, right_y), (top_x, bot_y), (left_x, left_y)], fill=(38, 42, 48, 255))
    draw.line([(top_x, top_y), (right_x, right_y), (top_x, bot_y), (left_x, left_y), (top_x, top_y)], fill=(25, 28, 32, 255), width=2)

    # Monolithic brutalist towers (3 stepped blocks with central lightwell)
    # Main tower left wing
    l_pts_roof = [(64, 40), (128, 72), (64, 104), (0, 72)]
    draw.polygon([(0, 72), (64, 104), (64, 185), (0, 153)], fill=(55, 62, 70, 255)) # SW wall
    draw.polygon([(64, 104), (128, 72), (128, 153), (64, 185)], fill=(40, 45, 52, 255)) # SE wall
    draw.polygon(l_pts_roof, fill=(72, 80, 90, 255)) # Roof

    # Main tower right wing
    r_pts_roof = [(128, 40), (192, 72), (128, 104), (64, 72)]
    # Offset to the right
    r_roof = [(x + 64, y + 32) for x, y in l_pts_roof]
    draw.polygon([(128, 104), (192, 136), (192, 217), (128, 185)], fill=(50, 56, 64, 255))
    draw.polygon([(192, 136), (255, 104), (255, 185), (192, 217)], fill=(35, 40, 46, 255))
    draw.polygon([(192, 72), (255, 104), (192, 136), (128, 104)], fill=(65, 74, 84, 255))

    # Central high tower / lightwell structure
    c_roof = [(128, 15), (170, 36), (128, 57), (86, 36)]
    draw.polygon([(86, 36), (128, 57), (128, 130), (86, 109)], fill=(62, 70, 80, 255))
    draw.polygon([(128, 57), (170, 36), (170, 109), (128, 130)], fill=(44, 50, 58, 255))
    draw.polygon(c_roof, fill=(80, 90, 102, 255))

    # Amber slit windows (residential units)
    for row in range(5):
        wy = 90 + row * 16
        # Left wall windows
        draw.line([(20, wy), (50, wy + 15)], fill=(235, 160, 40, 240), width=2)
        draw.line([(80, wy + 10), (110, wy + 25)], fill=(235, 160, 40, 240), width=2)
        # Right wall windows
        draw.line([(145, wy + 20), (175, wy + 35)], fill=(215, 140, 30, 240), width=2)
        draw.line([(205, wy + 15), (235, wy + 30)], fill=(215, 140, 30, 240), width=2)

    # Roof antennas and maintenance vents
    draw.line([(128, 15), (128, 2)], fill=(180, 190, 200, 255), width=2)
    draw.rectangle([126, 0, 130, 4], fill=(240, 60, 40, 255)) # Beacon

    out_path = os.path.join(BUILDINGS_DIR, 'habitation_block_2x2.png')
    im.save(out_path)
    print(f"Generated {out_path} ({w}x{h})")

def generate_substation_2x2():
    w, h = 256, 224
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)

    # Footprint 2x2 diamond base
    bot_y = 221
    left_x, left_y = 0, 157
    right_x, right_y = 255, 157
    top_x, top_y = 128, 93

    # Base foundation slab
    draw.polygon([(top_x, top_y), (right_x, right_y), (top_x, bot_y), (left_x, left_y)], fill=(34, 38, 44, 255))
    draw.line([(top_x, top_y), (right_x, right_y), (top_x, bot_y), (left_x, left_y), (top_x, top_y)], fill=(20, 24, 28, 255), width=2)

    # 4 Heavy Transformer Coolers / Racks in 2x2 grid
    offsets = [(70, 70), (140, 40), (110, 110), (180, 80)]
    for ox, oy in offsets:
        # Transformer body
        draw.polygon([(ox, oy), (ox+36, oy+18), (ox+36, oy+55), (ox, oy+37)], fill=(50, 58, 66, 255))
        draw.polygon([(ox+36, oy+18), (ox+72, oy), (ox+72, oy+37), (ox+36, oy+55)], fill=(38, 44, 50, 255))
        draw.polygon([(ox, oy), (ox+36, oy-18), (ox+72, oy), (ox+36, oy+18)], fill=(65, 75, 85, 255))
        # Cooling fins
        for f in range(5):
            fy = oy + 6 + f * 7
            draw.line([(ox+4, fy), (ox+32, fy+14)], fill=(25, 30, 36, 255), width=2)

    # Thick copper busbars spanning across the top
    draw.line([(70, 50), (180, 105)], fill=(210, 110, 50, 255), width=5)
    draw.line([(106, 32), (216, 87)], fill=(210, 110, 50, 255), width=5)
    draw.line([(100, 60), (150, 35)], fill=(230, 130, 60, 255), width=4)

    # Ceramic insulators
    for px, py in [(80, 55), (130, 80), (170, 100), (120, 39), (160, 59), (200, 79)]:
        draw.ellipse([px-4, py-6, px+4, py+6], fill=(180, 190, 205, 255), outline=(100, 110, 120, 255))

    # Warning hazard chevron on front edge
    for hx in range(30, 220, 24):
        draw.polygon([(hx, 185), (hx+12, 191), (hx+8, 195), (hx-4, 189)], fill=(225, 175, 30, 240))

    out_path = os.path.join(BUILDINGS_DIR, 'substation_2x2.png')
    im.save(out_path)
    print(f"Generated {out_path} ({w}x{h})")

def generate_ore_tiles():
    # 128x64 isometric diamond
    w, h = 128, 64
    cx, cy = 64, 32
    diamond_poly = [(64, 0), (127, 31), (64, 63), (0, 31)]

    # 1. Iron Ore Tile
    im_iron = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d_iron = ImageDraw.Draw(im_iron)
    # Ground base
    d_iron.polygon(diamond_poly, fill=(45, 42, 40, 255))
    d_iron.line(diamond_poly + [(64, 0)], fill=(32, 30, 28, 255), width=1)
    # Iron ore veins & crusts
    veins = [
        [(40, 22), (60, 30), (75, 26), (95, 34)],
        [(48, 38), (66, 42), (85, 36)],
        [(55, 18), (70, 22), (80, 16)]
    ]
    for v in veins:
        d_iron.line(v, fill=(168, 72, 32, 255), width=3)
        # Highlights
        for pt in v:
            d_iron.ellipse([pt[0]-2, pt[1]-2, pt[0]+2, pt[1]+2], fill=(210, 105, 45, 255))
            d_iron.point([pt[0], pt[1]], fill=(250, 160, 90, 255))
    out_iron = os.path.join(TERRAIN_DIR, 'ore_iron_tile.png')
    im_iron.save(out_iron)
    print(f"Generated {out_iron} ({w}x{h})")

    # 2. Energy Crystal Tile
    im_crys = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d_crys = ImageDraw.Draw(im_crys)
    # Dark subterranean rock base
    d_crys.polygon(diamond_poly, fill=(28, 32, 38, 255))
    d_crys.line(diamond_poly + [(64, 0)], fill=(18, 22, 26, 255), width=1)
    # Glowing cyan crystal clusters
    crystals = [
        (64, 30, 10), (52, 24, 7), (76, 25, 8), (60, 40, 6), (72, 38, 7), (44, 32, 5), (84, 33, 5)
    ]
    for px, py, sz in crystals:
        # Glow halo
        d_crys.ellipse([px-sz-3, py-sz-3, px+sz+3, py+sz+3], fill=(15, 140, 160, 80))
        # Crystal spike
        spike = [(px, py - sz), (px + sz//2, py + sz//3), (px, py + sz//2), (px - sz//2, py + sz//3)]
        d_crys.polygon(spike, fill=(30, 220, 215, 255))
        d_crys.line(spike + [(px, py - sz)], fill=(180, 255, 250, 255), width=1)
    out_crys = os.path.join(TERRAIN_DIR, 'ore_crystal_tile.png')
    im_crys.save(out_crys)
    print(f"Generated {out_crys} ({w}x{h})")

def generate_decor_atlas():
    # 256x256 atlas with 4 128x128 sub-regions
    w, h = 256, 256
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)

    # Quadrant 0: Recessed Turbine Pit (0..128, 0..128)
    ox, oy = 0, 0
    # Outer frame
    draw.polygon([(ox+64, oy+16), (ox+112, oy+40), (ox+64, oy+64), (ox+16, oy+40)], fill=(32, 36, 42, 255), outline=(50, 58, 66, 255))
    # Recessed circular pit
    draw.ellipse([ox+36, oy+26, ox+92, oy+54], fill=(16, 18, 22, 255), outline=(70, 80, 90, 255), width=2)
    # Fan blades
    cx, cy = ox + 64, oy + 40
    for a in range(6):
        rad = a * (math.pi / 3.0)
        bx = cx + int(18 * math.cos(rad))
        by = cy + int(9 * math.sin(rad))
        draw.line([(cx, cy), (bx, by)], fill=(160, 175, 190, 255), width=3)
    # Grille bars across pit
    for gy in range(oy+30, oy+52, 5):
        draw.line([(ox+42, gy), (ox+86, gy)], fill=(75, 85, 95, 180), width=1)

    # Quadrant 1: Girls' Last Tour Concrete Plaza (128..256, 0..128)
    ox, oy = 128, 0
    # Sunken concrete diamond slab
    draw.polygon([(ox+64, oy+16), (ox+112, oy+40), (ox+64, oy+64), (ox+16, oy+40)], fill=(52, 58, 64, 255), outline=(36, 40, 44, 255))
    # Drainage channel in center
    draw.line([(ox+40, oy+28), (ox+88, oy+52)], fill=(24, 28, 32, 255), width=3)
    # Concrete monolithic benches
    draw.polygon([(ox+48, oy+22), (ox+58, oy+27), (ox+54, oy+31), (ox+44, oy+26)], fill=(78, 86, 96, 255))
    draw.polygon([(ox+74, oy+47), (ox+84, oy+52), (ox+80, oy+56), (ox+70, oy+51)], fill=(78, 86, 96, 255))
    # Amber beacon light
    draw.ellipse([ox+62, oy+36, ox+66, oy+40], fill=(240, 160, 40, 255))

    # Quadrant 2: Slab Edge Cantilever Brackets (0..128, 128..256)
    ox, oy = 0, 128
    # Diagonal steel girder / bracket
    draw.polygon([(ox+20, oy+30), (ox+80, oy+60), (ox+75, oy+68), (ox+15, oy+38)], fill=(48, 54, 62, 255), outline=(70, 78, 88, 255))
    # Hanging rebar & cables
    for rx, ry in [(ox+35, oy+45), (ox+50, oy+52), (ox+65, oy+60)]:
        draw.line([(rx, ry), (rx, ry+24)], fill=(120, 60, 30, 255), width=2)
    # Suspended ladder
    lx = ox + 42
    draw.line([(lx, oy+50), (lx, oy+85)], fill=(80, 90, 100, 255), width=2)
    draw.line([(lx+10, oy+55), (lx+10, oy+90)], fill=(80, 90, 100, 255), width=2)
    for rstep in range(oy+54, oy+85, 6):
        draw.line([(lx, rstep), (lx+10, rstep+5)], fill=(100, 110, 120, 255), width=1)

    # Quadrant 3: Industrial Gantry / Overpass Arch (128..256, 128..256)
    ox, oy = 128, 128
    # Inverted U-portal / Gantry
    draw.polygon([(ox+30, oy+70), (ox+38, oy+74), (ox+38, oy+30), (ox+30, oy+26)], fill=(55, 62, 70, 255)) # Left leg
    draw.polygon([(ox+90, oy+70), (ox+98, oy+74), (ox+98, oy+30), (ox+90, oy+26)], fill=(40, 46, 52, 255)) # Right leg
    # Arch bridge
    draw.polygon([(ox+30, oy+26), (ox+98, oy+26), (ox+98, oy+36), (ox+30, oy+36)], fill=(70, 78, 88, 255), outline=(35, 40, 45, 255))
    # Cable tray across bridge
    draw.line([(ox+32, oy+24), (ox+96, oy+24)], fill=(190, 100, 40, 255), width=3)
    # Caution markings
    draw.rectangle([ox+45, oy+38, ox+85, oy+42], fill=(220, 170, 30, 255))

    out_decor = os.path.join(DECOR_DIR, 'megastructure_decor_atlas.png')
    im.save(out_decor)
    print(f"Generated {out_decor} ({w}x{h})")

if __name__ == '__main__':
    generate_habitation_2x2()
    generate_substation_2x2()
    generate_ore_tiles()
    generate_decor_atlas()
    print("All Stage 6 procedural sprites generated successfully!")
