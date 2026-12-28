#!/usr/bin/env python3
"""THE HIVE'S TUNNELS FROM VOXELS (the Developer 2026-12-10: "generate some voxel terrain type tunnel sections ... vaguely similar
structures [to the Meshy trunk] but from voxels ... include proper collision, pathfinding for beta and TSFs").

The open space is one signed distance field (positive in the open, negative in the rock) carved by smooth unions of
  - TUNNELS: curves through control points (floor centre x, floor y, z, half width, height); a flat earthy floor, walls that
    wander (noise), partial ribs deeper in, ledges of strata;
  - CAVERNS: domed blobs with a flat floor and rock pillars left standing;
  - SHAFTS: vertical bores (the chimney) between levels.
Everything else comes out of that one field, so it all agrees:
  - the MESH: marching cubes, one chunk a tile, three LODs, the normals off the field, ambient occlusion baked from it;
  - WHAT SEES WHAT: each tile's list of the tiles in sight of it (rays through the field), so rock behind rock isn't drawn;
  - COLLISION: the field itself, in 8^3 bricks (scripts/voxel_tunnels.gd: collide, ray, is_free);
  - FLOORS: every floor in every column (several levels over one another), for floor_at;
  - the TSFs' NAVMESH: the floors' cells with room for a machine, stitched as quads;
  - the BETA's GRAPH (scripts/tunnel_nav.gd): the curves' floor lines, and per point the wall's distance round the bore's
    section ("walls"), so crawlers stand on the rock as it really is, not a circle.

The map is big and mostly rock, so it's worked out in tiles of 48 voxels (192 m), only where something's carved, over every core.

  python tools/gen_hive_voxel.py            (under a minute)
  python tools/gen_hive_voxel.py --preview  (also top and side maps in deliverables/hive_map/voxel/)

World metres: x east, y up, z south; the way in at (0, 0, 0) heading north.
"""
import json
import math
import multiprocessing as mp
import os
import struct
import sys
import tempfile
import time

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hive_slim  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_LAYOUT = os.path.join(ROOT, "data", "zones", "hive_voxel_layout.json")
OUT_POINTS = os.path.join(ROOT, "data", "zones", "hive_voxel_points.json")
OUT_SDF = os.path.join(ROOT, "data", "zones", "hive_voxel_sdf.bin")
OUT_FLOORS = os.path.join(ROOT, "data", "zones", "hive_voxel_floors.bin")
OUT_MESH = os.path.join(ROOT, "data", "zones", "hive_voxel_mesh.bin")
PREVIEW_DIR = os.path.join(ROOT, "deliverables", "hive_map", "voxel")

VS = 4.0  # m: the voxel
BRICK = 8  # voxels a brick's side (collision storage)
Q = 0.5  # m a step of the stored distance (int8: +-63.5 m)
SMOOTH = 26.0  # m: the smooth union's reach (junctions blend, no seams)
TILE = 48  # voxels a tile's side (192 m): the unit of work, of drawing (a chunk of mesh) and of sight (a "section")
PAD = 16  # voxels of its neighbours a tile's worked out with (the distance's reach, 64 m)
TM = TILE * VS
SEE = 2600.0  # m: tiles further apart than this never see each other (the lamps, the air)
LOD_END = (450.0, 1200.0, 3600.0)  # m: where each LOD (4, 8, 16 m) ends
SIZE_CELL = 16.0  # m: the bore-size grid (bore_r_at)
AXIS_K = 0.75  # the graph's axis over its floor, of the bore's radius (TunnelNav _ck)
NAV_CELL = 12.0  # m: the TSFs' navmesh grid (every third column)
NAV_CLEAR = 8.0  # m a machine's body clear of the rock
NAV_BODY = 16.0  # m over the floor its middle is tested at (the floor itself 16 m off: room for slopes and the field's 4 m steps)
PROF_N = 16  # the walls' section: this many angles round the axis
SEED = 7101

# ------------------------------------------------------------------------------------------------------------------
# THE NETWORK. A tunnel: control points (x, floor y, z, half width, height floor to crown); "k" the depth's look
# (0 bare rock .. 1 the deep); "ribs" how much of the trunk's ribbing shows; "noise" the walls' wander, of the half width.
# Graph ends: "a", "b" name its vertices (shared with what it meets).
TUNNELS = [
    # THE GATE RUN: wide, bare, gently down, wandering; a burrow off it to the west (its own graph vertex: "splits", a control
    # point's index and the vertex's name; one curve for the field, so no seam where its edges meet)
    {"name": "gate", "a": "start", "b": "fork", "k": 0.05, "ribs": 0.05, "noise": 0.16, "splits": [(4, "pocket_j")],
     "pts": [(0, 0, 60, 70, 120), (0, 0, 0, 72, 125), (25, -4, -220, 78, 132), (-30, -10, -430, 82, 140), (-40, -14, -600, 80, 138),
             (-25, -20, -760, 86, 148), (0, -25, -900, 90, 155)]},
    # A BURROW: too tight for a Destroyer-class or a TSF to follow far (a BETA way in)
    {"name": "pocket", "a": "pocket_j", "b": "pocket_end", "k": 0.15, "ribs": 0.0, "noise": 0.1, "dead_end": True,
     "pts": [(-40, -14, -600, 22, 40), (-130, -12, -630, 20, 38), (-220, -8, -600, 19, 36), (-290, -6, -650, 18, 34)]},
    # THE EAST TRUNK: big, ribbed, veering, a narrowing in the middle
    {"name": "east", "a": "fork", "b": "east_port", "k": 0.35, "ribs": 0.6, "noise": 0.12, "splits": [(5, "shoulder_a")],
     "pts": [(0, -25, -900, 90, 155), (170, -32, -1030, 104, 170), (400, -45, -1110, 110, 180), (560, -58, -1240, 62, 120),
             (690, -70, -1400, 96, 165), (760, -84, -1600, 100, 170), (700, -94, -1740, 100, 170), (640, -98, -1820, 100, 170)]},
    # THE WEST DRIFT: smaller, twisting, a squeeze and a stepped drop
    {"name": "west", "a": "fork", "b": "west_port", "k": 0.3, "ribs": 0.2, "noise": 0.2,
     "splits": [(2, "plunge_a")],
     "pts": [(0, -25, -900, 90, 155), (-170, -30, -1000, 56, 96), (-310, -42, -1140, 46, 82), (-350, -60, -1290, 30, 60),
             (-300, -86, -1420, 44, 80), (-190, -96, -1580, 58, 100), (-40, -100, -1760, 62, 105), (60, -100, -1880, 66, 110)]},
    # THE DEEP RAMP: out of the hall's south-east corner, a long spiral down to the lower level; THE DEEP RUN on under the hall,
    # past the chimney's foot, away west to THE GALLERY; a burrow off it
    {"name": "deep", "a": "ramp_top", "b": "gal_e", "k": 0.7, "ribs": 0.9, "noise": 0.1,
     "splits": [(3, "shoulder_b"), (5, "deep_e"), (8, "chim_foot"), (10, "deep_j"), (11, "plunge_b"), (12, "under_a")],
     "pts": [(720, -100, -2130, 74, 125), (900, -110, -2260, 72, 120), (1060, -140, -2220, 70, 118), (1120, -180, -2060, 70, 118),
             (1040, -222, -1920, 72, 120), (880, -256, -1960, 78, 128), (620, -262, -2030, 86, 135), (420, -268, -2080, 90, 138),
             (250, -272, -2100, 92, 138), (60, -276, -2190, 80, 128), (-130, -284, -2330, 72, 118), (-380, -300, -2430, 74, 122),
             (-640, -322, -2400, 84, 138), (-850, -339, -2460, 92, 150), (-980, -340, -2540, 92, 150)]},
    {"name": "deep_burrow", "a": "deep_j", "b": "deep_burrow_end", "k": 0.7, "ribs": 0.0, "noise": 0.1, "dead_end": True,
     "pts": [(-130, -284, -2330, 21, 38), (-90, -279, -2470, 20, 36), (-180, -270, -2600, 18, 34)]},
    # THE NAVE: the biggest bore there is, north out of the gallery, heavily ribbed
    {"name": "nave", "a": "gal_n", "b": "x_s", "k": 0.6, "ribs": 0.9, "noise": 0.08, "splits": [(3, "nave_mid")],
     "pts": [(-1180, -340, -2820, 100, 170), (-1120, -342, -2990, 120, 200), (-1060, -354, -3240, 135, 225), (-900, -374, -3560, 140, 230),
             (-820, -393, -3860, 130, 220), (-850, -400, -4080, 115, 190), (-870, -400, -4220, 110, 185)]},
    # THE WARREN: the other way round, west: small, twisting, a squeeze, a burrow; THE CUT, a tight way through to the nave
    {"name": "warren", "a": "gal_w", "b": "x_w", "k": 0.5, "ribs": 0.2, "noise": 0.2, "splits": [(4, "drop_a"), (5, "warren_j"), (6, "cut_w")],
     "pts": [(-1620, -340, -2680, 62, 104), (-1800, -343, -2780, 54, 92), (-1980, -360, -2980, 46, 80), (-1900, -385, -3220, 33, 62),
             (-2080, -400, -3440, 46, 80), (-2000, -412, -3720, 50, 86), (-1760, -410, -3980, 52, 90), (-1660, -403, -4220, 56, 94),
             (-1520, -400, -4370, 60, 100), (-1370, -400, -4420, 62, 102)]},
    {"name": "warren_burrow", "a": "warren_j", "b": "warren_burrow_end", "k": 0.5, "ribs": 0.0, "noise": 0.1, "dead_end": True,
     "pts": [(-2000, -412, -3720, 21, 38), (-2130, -410, -3780, 20, 36), (-2270, -402, -3720, 18, 34)]},
    {"name": "cut", "a": "cut_w", "b": "nave_mid", "k": 0.55, "ribs": 0.1, "noise": 0.16,
     "pts": [(-1760, -410, -3980, 36, 66), (-1520, -406, -3850, 32, 60), (-1260, -390, -3660, 31, 58), (-900, -374, -3560, 38, 70)]},
    # THE LONG SPIRAL: out of the crossing's east side, a turn and more down 300 m, under the crossing to the pit's foot; THE LOW RUN on
    # west and north to the core
    {"name": "spiral", "a": "x_e", "b": "core_s", "k": 0.9, "ribs": 0.8, "noise": 0.11, "splits": [(8, "under_b"), (10, "pit_foot"), (13, "low_j"), (14, "vault_j")],
     "pts": [(-560, -400, -4620, 84, 140), (-380, -402, -4700, 84, 140), (-160, -428, -4860, 80, 132), (0, -472, -5100, 78, 130),
             (-40, -520, -5340, 78, 130), (-260, -565, -5500, 80, 132), (-520, -612, -5460, 80, 132), (-660, -654, -5250, 84, 136),
             (-800, -690, -5060, 88, 142), (-950, -699, -4880, 92, 146), (-1080, -700, -4720, 95, 150), (-1290, -707, -4660, 88, 140),
             (-1520, -722, -4780, 84, 136), (-1640, -746, -5040, 90, 146), (-1560, -776, -5340, 98, 160), (-1390, -802, -5600, 104, 170),
             (-1250, -819, -5790, 110, 178), (-1170, -820, -5930, 115, 185), (-1130, -820, -6030, 115, 185)]},
    {"name": "low_burrow", "a": "low_j", "b": "low_burrow_end", "k": 0.9, "ribs": 0.0, "noise": 0.1, "dead_end": True,
     "pts": [(-1640, -746, -5040, 21, 38), (-1790, -748, -5090, 20, 36), (-1930, -740, -5010, 18, 34)]},
    # THE VAULT's way in: a side cavern off the low run (a den: BETA in force)
    {"name": "vault_way", "a": "vault_j", "b": "vault_p", "k": 0.9, "ribs": 0.3, "noise": 0.14,
     "pts": [(-1560, -776, -5340, 64, 106), (-1740, -777, -5390, 60, 100), (-1860, -776, -5430, 64, 106), (-1930, -776, -5450, 64, 106)]},
    # THE PLUNGE: off the west drift, steep, straight past the hall to the deep run: quicker, tighter, no way to turn back in a hurry
    {"name": "plunge", "a": "plunge_a", "b": "plunge_b", "k": 0.5, "ribs": 0.3, "noise": 0.16,
     "pts": [(-310, -42, -1140, 44, 78), (-480, -70, -1220, 46, 80), (-620, -120, -1420, 50, 88), (-650, -175, -1680, 52, 90), (-600, -225, -1940, 54, 92),
             (-500, -268, -2190, 58, 98), (-380, -300, -2430, 64, 108)]},
    # THE SHOULDER: off the east trunk, round the outside of the hall, down onto the ramp's far side
    {"name": "shoulder", "a": "shoulder_a", "b": "shoulder_b", "k": 0.5, "ribs": 0.4, "noise": 0.14,
     "pts": [(760, -84, -1600, 56, 96), (950, -100, -1610, 52, 90), (1150, -122, -1690, 50, 88), (1290, -145, -1840, 52, 90), (1280, -168, -1990, 56, 96),
             (1120, -180, -2060, 62, 106)]},
    # THE LONG DROP: off the warren, 350 m down to the low run: past the crossing and the spiral both
    {"name": "longdrop", "a": "drop_a", "b": "low_j", "k": 0.75, "ribs": 0.5, "noise": 0.14,
     "pts": [(-2080, -400, -3440, 46, 80), (-2290, -425, -3540, 48, 84), (-2430, -470, -3740, 52, 90), (-2480, -530, -4020, 56, 96), (-2400, -590, -4320, 58, 100),
             (-2220, -650, -4610, 60, 102), (-1950, -705, -4830, 60, 102), (-1640, -746, -5040, 66, 112)]},
    # THE UNDERCROFT: a level of its own under the gallery, the nave and the crossing; THE WELL drops into it out of the nave's floor
    {"name": "under", "a": "under_a", "b": "under_b", "k": 0.8, "ribs": 0.6, "noise": 0.13, "splits": [(5, "well_foot")],
     "pts": [(-640, -322, -2400, 60, 102), (-560, -352, -2620, 58, 100), (-620, -412, -2860, 62, 106), (-790, -478, -3090, 68, 116), (-800, -532, -3330, 72, 122),
             (-790, -570, -3560, 76, 128), (-740, -606, -3820, 72, 122), (-640, -640, -4040, 68, 116), (-520, -668, -4330, 66, 112), (-560, -688, -4700, 68, 116),
             (-700, -690, -4910, 72, 122), (-800, -690, -5060, 78, 132)]},
    # THE BACK WAY: out of the vault's far side to the core's west wall
    {"name": "backway", "a": "vault_s", "b": "core_w", "k": 1.0, "ribs": 0.6, "noise": 0.12,
     "pts": [(-2100, -776, -5600, 62, 104), (-2170, -782, -5800, 62, 104), (-2210, -796, -6080, 64, 108), (-2110, -812, -6330, 66, 112), (-1880, -820, -6470, 70, 118),
             (-1570, -820, -6500, 74, 122)]},
    # THE CORE's other way, a dead end wide enough for a Destroyer-class
    {"name": "core_way_e", "a": "core_e", "b": "core_e_end", "k": 1.0, "ribs": 0.6, "noise": 0.12, "dead_end": True,
     "pts": [(-430, -820, -6500, 70, 115), (-230, -819, -6540, 68, 112), (-30, -812, -6700, 64, 106), (110, -800, -6900, 60, 100)]},
]
# THE CAVERNS. THE HALL: where the two first ways rejoin (a loop), the chimney in its floor. THE GALLERY: the nave and the warren part.
# THE CROSSING: they rejoin, the pit in its floor. THE VAULT: a den. THE CORE: the end of it.
CAVERNS = [
    {"name": "hall", "c": (380, -100, -1960), "rx": 470, "rz": 300, "h": 230, "yaw": 12.0, "k": 0.55, "v": "hall",
     "pillars": [(250, -1880, 34), (520, -2040, 42), (400, -1800, 26), (600, -1880, 30), (160, -2060, 28), (470, -2110, 32),
                 (120, -1960, 24), (640, -2010, 26), (300, -1780, 22), (540, -1790, 28)],
     "ports": {"east_port": (640, -98, -1820), "west_port": (60, -100, -1880), "ramp_top": (720, -100, -2130), "chim_top": (245, -100, -1940)}},
    {"name": "gallery", "c": (-1300, -340, -2600), "rx": 430, "rz": 320, "h": 250, "yaw": 0.0, "k": 0.6, "v": "gallery",
     "pillars": [(-1480, -2460, 36), (-1120, -2420, 30), (-1300, -2400, 26), (-1420, -2800, 34), (-1020, -2700, 28), (-1560, -2560, 24)],
     "ports": {"gal_e": (-980, -340, -2540), "gal_n": (-1180, -340, -2820), "gal_w": (-1620, -340, -2680)}},
    {"name": "crossing", "c": (-950, -400, -4520), "rx": 540, "rz": 420, "h": 290, "yaw": 0.0, "k": 0.75, "v": "crossing",
     "pillars": [(-1180, -4320, 40), (-700, -4380, 36), (-760, -4760, 44), (-1300, -4640, 34), (-1060, -4280, 28), (-620, -4500, 26),
                 (-900, -4820, 32), (-1280, -4260, 26)],
     "ports": {"x_s": (-870, -400, -4220), "x_w": (-1370, -400, -4420), "x_e": (-560, -400, -4620), "pit_top": (-972, -400, -4556)}},
    {"name": "vault", "c": (-2080, -776, -5470), "rx": 240, "rz": 210, "h": 150, "yaw": 0.0, "k": 1.0, "v": "vault", "den": True,
     "pillars": [(-2100, -5610, 24), (-2180, -5360, 22)],
     "ports": {"vault_p": (-1930, -776, -5450), "vault_s": (-2100, -776, -5600)}},
    # ("hub": the graph's middle of it, clear of the Superior, which stands at the far side)
    {"name": "core", "c": (-1000, -820, -6640), "rx": 760, "rz": 740, "h": 780, "yaw": 0.0, "k": 1.2, "v": "core", "hub": (-1000, -820, -6330),
     "pillars": [(-640, -6180, 56), (-1380, -6200, 60), (-560, -6860, 62), (-1440, -6900, 58), (-420, -6700, 34), (-1580, -6720, 36), (-1240, -6060, 30)],
     "ports": {"core_s": (-1130, -820, -6030), "core_e": (-430, -820, -6500), "core_w": (-1570, -820, -6500)}},
]
# THE CHIMNEY: from the hall's floor down to the deep run. THE PIT: from the crossing's down to the low run.
# Each stands over the side of the tunnel under it, not its middle, so the far side of its wall ("wall": which way, x z) runs unbroken
# down to the floor: the BETA climb that.
SHAFTS = [
    {"name": "chimney", "x": 225, "z": -2015, "r": 46, "wall": (0.0, 1.0), "y0": -272, "y1": -60, "k": 0.75, "top": "chim_top", "bottom": "chim_foot"},
    {"name": "pit", "x": -1029, "z": -4640, "r": 72, "wall": (0.54, 0.84), "y0": -700, "y1": -350, "k": 0.85, "top": "pit_top", "bottom": "pit_foot"},
    # (THE WELL: placed off the nave's middle by "at", once the network's been stretched)
    {"name": "well", "at": ("nave_mid", 86.0, 30.0), "foot": ("under", 5, 76.0, 24.0), "r": 44, "wall": (-0.95, -0.3), "y0": 0, "y1": 0, "k": 0.7, "top": "nave_mid", "bottom": "well_foot"},
]
# THE SUPERIOR (scripts/hive_defences.gd _build_superior; its own model, "scale" of the trunk's 900 m): at the core's far side. Its body is
# carved into the field a little inside its shell, so the rounds, the machines and the navmesh all go round it.
SUPERIOR = {"p": (-1000, -820, -6930), "scale": 0.6, "r": 418.0 * 0.6, "h": 900.0 * 0.6}
# NAMED POINTS (debug scenes' starts): floor points, a yaw (deg, 0 north, + right)
POINTS = {
    "vox_start": ((0, -60), 0.0),
    "vox_fork": ((0, -860), 0.0),
    "vox_east": ((400, -1110), 110.0),
    "vox_squeeze": ((-330, -1220), 170.0),
    "vox_hall": ((260, -1930), 100.0),
    "vox_hall_view": ((60, -1860), 120.0),
    "vox_ramp": ((1060, -2210), 30.0),
    "vox_deep": ((620, -2030), -100.0),
    "vox_chimney_foot": ((330, -2090), -80.0),
    "vox_gallery": ((-1060, -2570), -60.0),
    "vox_nave": ((-1120, -3010), 15.0),
    "vox_warren": ((-1975, -2975), 20.0),
    "vox_cut": ((-1500, -3835), 65.0),
    "vox_crossing": ((-880, -4330), -20.0),
    "vox_spiral": ((-40, -5050), 170.0),
    "vox_pit_foot": ((-1180, -4690), -80.0),
    "vox_low": ((-1600, -5200), 165.0),
    "vox_vault": ((-1990, -5460), -100.0),
    "vox_core_gate": ((-1330, -5690), 10.0),
    "vox_core": ((-1060, -6220), 10.0),
    "vox_plunge": ((-620, -1420), 190.0),
    "vox_shoulder": ((1150, -1690), 120.0),
    "vox_longdrop": ((-2440, -3760), 190.0),
    "vox_under": ((-790, -3090), 200.0),
    "vox_well_foot": ((-795, -3450), 0.0),
    "vox_backway": ((-2210, -6080), 160.0),
}
# a few dim lights (the trunk's: green deep in, nothing at the start: pitch black and the lamps)
LIGHTS = [
    {"p": (380, -40, -1960), "range": 520.0, "k": 0.6, "kind": "green"},
    {"p": (250, -200, -2100), "range": 200.0, "k": 0.8, "kind": "green"},
    {"p": (420, -200, -2080), "range": 320.0, "k": 0.9, "kind": "green"},
    {"p": (1060, -120, -2200), "range": 260.0, "k": 0.7, "kind": "green"},
    {"p": (-1300, -250, -2600), "range": 460.0, "k": 0.6, "kind": "green"},
    {"p": (-930, -290, -3520), "range": 340.0, "k": 0.6, "kind": "green"},
    {"p": (-950, -290, -4500), "range": 560.0, "k": 0.7, "kind": "green"},
    {"p": (-1080, -600, -4720), "range": 300.0, "k": 0.9, "kind": "green"},
    {"p": (0, -400, -5100), "range": 260.0, "k": 0.8, "kind": "green"},
    {"p": (-1600, -680, -5150), "range": 320.0, "k": 0.9, "kind": "green"},
    {"p": (-2080, -700, -5470), "range": 300.0, "k": 1.0, "kind": "green"},
    {"p": (-1000, -600, -6350), "range": 760.0, "k": 1.2, "kind": "green"},
    {"p": (-640, -130, -1620), "range": 260.0, "k": 0.5, "kind": "green"},
    {"p": (1260, -90, -1850), "range": 240.0, "k": 0.5, "kind": "green"},
    {"p": (-2460, -440, -3980), "range": 280.0, "k": 0.7, "kind": "green"},
    {"p": (-1010, -480, -3480), "range": 300.0, "k": 0.8, "kind": "green"},
    {"p": (-560, -580, -4500), "range": 280.0, "k": 0.8, "kind": "green"},
    {"p": (-2200, -720, -6080), "range": 280.0, "k": 1.0, "kind": "green"},
]


# ------------------------------------------------------------------------------------------------------------------
# THE STRETCH (the Developer 2026-12-24: "make the tunnels long, and with some Z level verticality"). The network above is laid out by hand at
# its first size; here it's drawn out STRETCH times, across and down, the caverns kept their size (what's in one moves with it), and
# every tunnel that isn't already on a grade climbs and dives between its control points, ROLL of each stretch's length up or down.
STRETCH = 1.4
ROLL = 0.075


def _moved(x, z):
    """Where a point of the first layout goes; and the floor it's rigid with, or None."""
    for cav in CAVERNS:
        cx, cy, cz = cav["c0"]
        if math.hypot((x - cx) / cav["rx"], (z - cz) / cav["rz"]) < 1.08:
            return cx * STRETCH + x - cx, cz * STRETCH + z - cz, cav
    return x * STRETCH, z * STRETCH, None


def stretch():
    if CAVERNS[0].get("c0"):
        return
    for cav in CAVERNS:
        cav["c0"] = cav["c"]
    def pt(p):
        x, z, _c = _moved(p[0], p[2])
        return (x, p[1] * STRETCH) + ((z,) + tuple(p[3:]))
    def pt_in(p, cav):  # (in a cavern whatever else is over or under it)
        return (cav["c0"][0] * STRETCH + p[0] - cav["c0"][0], cav["c0"][1] * STRETCH + p[1] - cav["c0"][1], cav["c0"][2] * STRETCH + p[2] - cav["c0"][2])
    for tn in TUNNELS:
        P = [pt(p) for p in tn["pts"]]
        ends = {tuple(round(v, 1) for v in pp) for cav in CAVERNS for pp in cav["ports"].values()}
        raw = tn["pts"]
        for i, p in enumerate(raw):  # (a port's exactly the cavern's own)
            if tuple(round(float(v), 1) for v in p[:3]) in {tuple(round(float(v), 1) for v in e) for e in ends}:
                cav = next(c for c in CAVERNS if any(all(abs(a - b) < 0.06 for a, b in zip(pp, p[:3])) for pp in c["ports"].values()))
                P[i] = pt_in(p, cav) + tuple(p[3:])
        out, sg = [], 1.0 if (sum(ord(c) for c in tn["name"]) & 1) else -1.0
        for i in range(len(P) - 1):
            out.append(P[i])
            a, b = P[max(i - 1, 0)], P[min(i + 2, len(P) - 1)]
            mid = [(9.0 * (P[i][q] + P[i + 1][q]) - a[q] - b[q]) / 16.0 for q in range(5)]
            mid[1] = 0.5 * (P[i][1] + P[i + 1][1])
            L = math.hypot(P[i + 1][0] - P[i][0], P[i + 1][2] - P[i][2])
            grade = abs(P[i + 1][1] - P[i][1]) / max(L, 1.0)
            port = (i == 0 and tn["a"] in PORTS_) or (i == len(P) - 2 and tn["b"] in PORTS_)
            if not tn.get("dead_end") and not port and L > 170.0:
                mid[1] += sg * ROLL * L * max(0.0, 1.0 - grade / 0.2)
                sg = -sg
            out.append(tuple(mid))
        out.append(P[-1])
        tn["pts"] = out
        tn["splits"] = [(i * 2, n) for i, n in tn.get("splits", [])]
    global SUPERIOR
    core = next(c for c in CAVERNS if c["name"] == "core")
    SUPERIOR["p"] = pt_in(SUPERIOR["p"], core)
    for q, li in enumerate(LIGHTS):
        x, z, _c = _moved(li["p"][0], li["p"][2])
        near = min((p for tn in TUNNELS for p in tn["pts"]), key=lambda p: math.hypot(p[0] - x, p[2] - z) + abs(p[1] - li["p"][1] * STRETCH) * 0.5)
        fl = min([near[1]] + [c["c0"][1] * STRETCH for c in CAVERNS if math.hypot(c["c0"][0] - li["p"][0], c["c0"][2] - li["p"][2]) < 0.5 * c["rx"] and 0 < li["p"][1] - c["c0"][1] < 260], key=lambda y: abs(y - li["p"][1] * STRETCH))
        li["p"] = (x, fl + 85.0, z)
    for nm, ((x, z), yaw) in list(POINTS.items()):
        x2, z2, _c = _moved(x, z)
        POINTS[nm] = ((round(x2, 1), round(z2, 1)), yaw)
    for sh in SHAFTS:
        if "at" in sh:
            continue
        x2, z2, cav = _moved(sh["x"], sh["z"])
        sh["x"], sh["z"] = x2, z2
        sh["y0"], sh["y1"] = sh["y0"] * STRETCH, cav["c0"][1] * STRETCH + sh["y1"] - cav["c0"][1]
    for cav in CAVERNS:
        dx, dy, dz = (cav["c0"][q] * (STRETCH - 1.0) for q in range(3))
        cav["c"] = tuple(v * STRETCH for v in cav["c0"])
        if "hub" in cav:
            cav["hub"] = (cav["hub"][0] + dx, cav["hub"][1] + dy, cav["hub"][2] + dz)
        cav["pillars"] = [(x + dx, z + dz, r) for x, z, r in cav["pillars"]]
        cav["ports"] = {n: (p[0] + dx, p[1] + dy, p[2] + dz) for n, p in cav["ports"].items()}
    # the shaft placed by a tunnel's vertex, and the tunnel under it brought to its foot
    names = {n: tn["pts"][i] for tn in TUNNELS for i, n in tn["splits"]}
    for sh in SHAFTS:
        if "at" not in sh:
            continue
        v, dx, dz = sh["at"]
        sh["x"], sh["z"] = names[v][0] + dx, names[v][2] + dz
        tname, i, fx, fz = sh["foot"]
        tn = next(q for q in TUNNELS if q["name"] == tname)
        old = tn["pts"][i * 2]
        tn["pts"][i * 2] = (sh["x"] + fx, old[1], sh["z"] + fz) + tuple(old[3:])
        sh["y0"], sh["y1"] = old[1], names[v][1] + 40.0


PORTS_ = {n for cav in CAVERNS for n in cav["ports"]}


def check_apart():
    """Two bores that don't meet must have rock between them."""
    cur = {tn["name"]: (tn, curve(tn["pts"])) for tn in TUNNELS}
    for i, (tn, cv) in enumerate(cur.values()):
        for un, cu in list(cur.values())[i + 1:]:
            joins = [q for q in ([tn["a"], tn["b"]] + [n for _i, n in tn["splits"]]) if q in [un["a"], un["b"]] + [n for _i, n in un["splits"]]]
            jp = [cv["p"][0] if j == tn["a"] else (cv["p"][-1] if j == tn["b"] else cv["p"][cv["ci"][dict((n, q) for q, n in tn["splits"])[j]]]) for j in joins]
            d, k = cu["tree"].query(cv["A"][::4])
            for q in range(len(d)):
                a, b = cv["A"][q * 4], cu["A"][k[q]]
                if any(np.linalg.norm(a - j) < 420.0 for j in jp):
                    continue
                dv = np.abs(a - b)
                fl = math.hypot(dv[0], dv[2])
                if fl < cv["w"][q * 4] + cu["w"][k[q]] + 25.0 and dv[1] < cv["b_ax"][q * 4] + cu["b_ax"][k[q]] + 15.0:
                    print("  CLOSE: %s and %s at %s (%.0f m aside, %.0f m over)" % (tn["name"], un["name"], np.round(a), fl, dv[1]))
                    break
        for cav in CAVERNS:
            if {tn["a"], tn["b"]} & set(cav["ports"]):
                continue
            e = np.hypot((cv["A"][:, 0] - cav["c"][0]) / (cav["rx"] + cv["w"]), (cv["A"][:, 2] - cav["c"][2]) / (cav["rz"] + cv["w"]))
            y = cv["A"][:, 1]
            hit = (e < 1.0) & (y + cv["b_ax"] > cav["c"][1] - 15.0) & (y - cv["b_ax"] < cav["c"][1] + cav["h"])
            if hit.any():
                print("  CLOSE: %s and the %s at %s" % (tn["name"], cav["name"], np.round(cv["A"][np.argmax(hit)])))


# ------------------------------------------------------------------------------------------------------------------
# NOISE: value noise on a hashed lattice, smoothstepped, a few octaves (vectorised).
def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.int64) * 73856093) ^ (iy.astype(np.int64) * 19349663) ^ (iz.astype(np.int64) * 83492791) ^ (seed * 2654435761)
    h &= 0xFFFFFFFF
    h ^= h >> 13
    h = (h * 0x5BD1E995) & 0xFFFFFFFF
    h ^= h >> 15
    return (h & 0xFFFF).astype(np.float32) / 32767.5 - 1.0


def vnoise(x, y, z, seed):
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    ux, uy, uz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    ix, iy, iz = ix.astype(np.int64), iy.astype(np.int64), iz.astype(np.int64)
    out = 0.0
    for dx in (0, 1):
        wx = ux if dx else 1 - ux
        for dy in (0, 1):
            wy = uy if dy else 1 - uy
            for dz in (0, 1):
                wz = uz if dz else 1 - uz
                out = out + wx * wy * wz * _hash(ix + dx, iy + dy, iz + dz, seed)
    return out


def fbm(q, scale, octaves, seed):
    x, y, z = q[:, 0] / scale, q[:, 1] / scale, q[:, 2] / scale
    amp, tot, norm = 1.0, 0.0, 0.0
    for o in range(octaves):
        tot = tot + amp * vnoise(x, y, z, seed + 31 * o)
        norm += amp
        x, y, z = x * 2.03 + 17.1, y * 2.03 + 5.3, z * 2.03 + 11.7
        amp *= 0.5
    return (tot / norm).astype(np.float32)


def smax(a, b, k):
    h = np.clip(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
    return b + (a - b) * h + k * h * (1.0 - h)


def smin(a, b, k):
    return -smax(-a, -b, k)


def union(F, Fh, f, g):
    """The smooth union, but not at the floors: a smooth max of two floors at one height is a pit (k/4 deep at every
    junction). Its reach shrinks to almost nothing near the floor of either (Fh, g: the height over its floor)."""
    k = SMOOTH * np.clip(np.minimum(Fh, g) / 30.0, 0.24, 1.0)  # (0.24: two floors meeting at an angle ease into one another; 0.08 left a fold)
    out = smax(F, f, k)
    return out, np.where(f > F, g, Fh)


# ------------------------------------------------------------------------------------------------------------------
# CURVES: Catmull-Rom through the control points, sampled every `step` m.
def curve(ctrl, step=2.0):
    P = np.array([[c[0], c[1], c[2]] for c in ctrl], dtype=np.float64)
    W = np.array([c[3] for c in ctrl], dtype=np.float64)
    H = np.array([c[4] for c in ctrl], dtype=np.float64)
    ext = np.vstack([P[0] * 2 - P[1], P, P[-1] * 2 - P[-2]])
    pts, ws, hs, ci = [], [], [], []
    for i in range(len(P) - 1):
        ci.append(len(pts))
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        n = max(2, int(math.ceil(np.linalg.norm(p2 - p1) / step)))
        for j in range(n):
            t = j / n
            t2, t3 = t * t, t * t * t
            p = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            s = t * t * (3 - 2 * t)  # (the sizes ease from one control point to the next)
            pts.append(p)
            ws.append(W[i] + (W[i + 1] - W[i]) * s)
            hs.append(H[i] + (H[i + 1] - H[i]) * s)
    pts.append(P[-1])
    ws.append(W[-1])
    hs.append(H[-1])
    pts = np.array(pts)
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    arc = np.concatenate([[0.0], np.cumsum(seg)])
    tan = np.gradient(pts, axis=0)
    tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-9)
    right = np.stack([-tan[:, 2], np.zeros(len(tan)), tan[:, 0]], axis=1)
    right /= np.maximum(np.linalg.norm(right, axis=1, keepdims=True), 1e-9)
    ci.append(len(pts) - 1)
    b_ax = np.array(hs) / 1.714  # (the section: an ellipse cut by a flat floor 0.714 of its vertical half-axis under its middle)
    A = pts.copy()
    A[:, 1] += 0.714 * b_ax  # (the ellipse's middle over the floor)
    return {"A": A, "b_ax": b_ax, "c_ax": 0.714 * b_ax, "tree": cKDTree(A), "reach": 1.35 * max(max(ws), max(hs) / 1.714) + 40.0,
            "p": pts, "w": np.array(ws), "h": np.array(hs), "s": arc, "t": tan, "r": right, "ci": ci}


# ------------------------------------------------------------------------------------------------------------------
# WHAT STANDS IN THE WAY (the Developer 2026-12-23: "obvious obstacles designed to stop the player just NOEing high speed through the map to
# the boss at the end"; "the organic gate", "the slapping turret things"; "spawn points of various sizes"). Planned along each tunnel's
# curve (s: m along it, lat: m right of its middle, h: m over its floor), then carved into the same field, so everything agrees on it:
#   baffle: a wall grown out from one side, the gap at the other; the next one the other way (a slalom)
#   lintel: a comb hung from the crown down to LINTEL_H over the floor (get low)
#   hump:   a ridge across the floor with a lintel over it (get over it, then under the next)
#   iris:   a wall with a hole in it, off the middle
#   pillars / fangs: a stand of columns, floor to crown / spikes hung from the crown
# The BETA's line (the graph) goes through the gaps ("lane").
OBSTACLES = {  # tunnel -> (m to the first, m between them, the kinds in turn)
    "gate": (330, 175, ["baffle", "baffle", "lintel"]),
    "east": (170, 165, ["baffle", "hump", "baffle", "iris", "pillars", "baffle", "lintel"]),
    "west": (190, 170, ["lintel", "baffle", "baffle", "hump"]),
    "plunge": (260, 170, ["baffle", "baffle", "lintel", "pillars"]),
    "shoulder": (170, 160, ["lintel", "baffle", "iris", "baffle"]),
    "deep": (170, 170, ["baffle", "baffle", "fangs", "iris", "hump", "baffle", "pillars", "lintel"]),
    "nave": (190, 165, ["pillars", "baffle", "hump", "baffle", "fangs", "iris"]),
    "warren": (180, 175, ["baffle", "lintel", "baffle", "iris"]),
    "cut": (170, 180, ["lintel", "baffle"]),
    "longdrop": (260, 165, ["baffle", "iris", "baffle", "hump", "fangs", "baffle"]),
    "spiral": (180, 160, ["baffle", "hump", "baffle", "iris", "fangs", "baffle", "pillars", "lintel"]),
    "vault_way": (170, 200, ["iris"]),
    "under": (190, 175, ["baffle", "iris", "baffle", "fangs", "lintel", "baffle", "pillars"]),
    "backway": (190, 165, ["baffle", "fangs", "baffle", "iris"]),
}
LINTEL_H = 44.0
RIDGE_H = 30.0
RIDGE_L = 58.0  # m: its half length (25 degrees at its steepest: a floor still)
# THE SEALERS (the trunk's gate BETA, "sealer"): shot open, "hp" rounds. (tunnel, share along it, hp)
GATES = [("gate", 0.86, 170), ("east", 0.52, 200), ("plunge", 0.17, 160), ("deep", 0.86, 240), ("longdrop", 0.12, 180), ("under", 0.14, 200), ("spiral", 0.1, 240), ("spiral", 0.5, 240),
         ("backway", 0.7, 240), ("spiral", 0.93, 320)]
# THE HIVE'S OWN: turrets with a stinger, pustules (scripts/hive_defences.gd): (m to the first, m between), alternately by the walls, past an obstacle
TURRETS = {"east": (500, 420), "deep": (420, 430), "nave": (300, 420), "plunge": (560, 500), "shoulder": (380, 500), "warren": (700, 600), "longdrop": (620, 520), "under": (520, 480),
           "spiral": (420, 430), "backway": (330, 420)}
PUSTULES = {"east": (300, 470), "west": (420, 500), "deep": (260, 440), "nave": (460, 400), "shoulder": (250, 420), "warren": (430, 480), "cut": (300, 400),
            "longdrop": (440, 460), "under": (380, 500), "spiral": (640, 460), "backway": (520, 400)}
# THE BURROWS' MOUTHS the BETA come out of: every so many m along a tunnel, three sizes. s: a Tank- or Warrior-class's, anywhere round the
# walls and the crown; m: a Grapple-class's, low in a wall; l: a Destroyer-class's, at the floor
HOLE_R = {"s": 8.5, "m": 15.0, "l": 31.0}
HOLE_DEPTH = {"s": 30.0, "m": 44.0, "l": 74.0}
HOLE_EVERY = {"s": 62.0, "m": 170.0, "l": 430.0}


def lane_at(cv, s):
    """How far right of the curve's middle the BETA's line is at s: through each gap, straight from one to the next."""
    return np.interp(s, cv["lane"][0], cv["lane"][1])


def ridge_at(cv, s):
    """The floor's rise at s (the humps)."""
    out = np.zeros(np.shape(s))
    for o in cv["obs"]:
        if o["t"] == "hump":
            out = np.maximum(out, o["hh"] * np.exp(-((s - o["s"]) / o["L"]) ** 2))
    return out


def plan(curves):
    """The features of every tunnel onto its curve: cv["obs"], ["lane"], ["gates"], ["defs"]; the burrows' mouths: a list."""
    holes = []
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        rng = np.random.default_rng(SEED + sum(ord(c) for c in tn["name"]) * 97)
        S = cv["s"]
        L = S[-1]
        at = lambda s: int(np.clip(np.searchsorted(S, s), 0, len(S) - 1))
        joins = [0.0, L] + [S[cv["ci"][i]] for i, _n in tn.get("splits", [])]
        obs, gates, defs = [], [], []
        for gn, share, hp in GATES:
            if gn == tn["name"]:
                gs = share * L
                for j in joins[2:]:  # (clear of a way off it)
                    if abs(gs - j) < 170.0:
                        gs = j + (170.0 if gs >= j else -170.0)
                gates.append({"s": gs, "hp": hp, "W": cv["w"][at(gs)], "H": cv["h"][at(gs)]})
        first, step, kinds = OBSTACLES.get(tn["name"], (1e9, 1.0, []))
        s, n, side = first, 0, 1.0 if rng.random() < 0.5 else -1.0
        while s < L - 130.0:
            clear = min([abs(s - j) - (125.0 if 0.0 < j < L else 110.0) for j in joins] + [abs(s - g["s"]) - 120.0 for g in gates] + [1e9])
            if clear < 0.0:
                s += 12.0
                continue
            kind = kinds[n % len(kinds)]
            W_, H_ = cv["w"][at(s)], cv["h"][at(s)]
            gw = float(np.clip(0.4 * W_, 31.0, 50.0))  # (no tighter: the wing's navmesh has 12 m cells)
            o = {"t": kind, "s": s, "T": 8.0 + 0.07 * W_, "gap": 0.0, "gw": gw}
            grade = abs(cv["p"][at(s + 40.0)][1] - cv["p"][at(s - 40.0)][1]) / 80.0
            if kind == "hump" and grade > 0.1:
                kind = o["t"] = "lintel"  # (a ridge on a slope is a wall)
            if kind == "baffle" and W_ < 50.0:
                kind = o["t"] = "lintel"  # (narrow as it is)
            if kind == "baffle":
                o["gap"] = side * max(0.0, 0.86 * W_ - gw - 2.0)  # (0.86: how wide the bore is where a machine's body goes)
                side = -side
            elif kind == "iris":
                o["gap"] = side * 0.35 * (W_ - gw)
                o["a"], o["b"] = max(gw, 0.36 * W_), 0.3 * H_
            elif kind == "hump":
                o["hh"], o["L"] = min(RIDGE_H, 0.24 * H_), RIDGE_L * min(1.0, 0.24 * H_ / RIDGE_H)
            elif kind in ("pillars", "fangs"):
                o["c"] = []
                for q in range(9 if W_ > 100.0 else 6):
                    r = float(rng.uniform(0.09, 0.15) * W_) + 2.0
                    la = float(rng.uniform(-0.85, 0.85) * W_)
                    if kind == "pillars" and abs(la) < r * 1.5 + 25.0:  # (the lane down the middle)
                        la = math.copysign(r * 1.5 + 25.0, la)
                        if abs(la) > 0.95 * W_:
                            continue
                    o["c"].append((la, float((q / 8.0 - 0.5) * 84.0), r))
            obs.append(o)
            n += 1
            s += step * float(rng.uniform(0.9, 1.1))
        cv["obs"], cv["gates"] = obs, gates
        # the lane: 0 at every join, through each gap
        ks = [(j, 0.0) for j in joins] + [(j + d, 0.0) for j in joins[2:] for d in (-60.0, 60.0)] + [(g["s"] + d, 0.0) for g in gates for d in (-45.0, 45.0)]
        for o in obs:
            ks += [(o["s"] - o["T"] - 8.0, o["gap"]), (o["s"] + o["T"] + 8.0, o["gap"])]
        ks.sort()
        cv["lane"] = (np.array([k[0] for k in ks]), np.array([k[1] for k in ks]))
        busy = [(j, 85.0) for j in joins] + [(g["s"], 80.0) for g in gates]
        # the turrets and the pustules, by the walls, off the lane
        for kind, table in (("turret", TURRETS), ("pustule", PUSTULES)):
            if tn["name"] not in table:
                continue
            first, step = table[tn["name"]]
            s = first
            while s < L - 110.0:
                if min([abs(s - b) - r for b, r in busy] + [abs(s - o["s"]) - (o["T"] + 34.0) for o in obs if o["t"] not in ("pillars", "fangs")]
                       + [abs(s - o["s"]) - 70.0 for o in obs if o["t"] in ("pillars", "fangs")] + [abs(s - d["s"]) - 60.0 for d in defs]) < 0.0:
                    s += 8.0
                    if s > first + 0.9 * step:
                        first = s
                    continue
                W_ = cv["w"][at(s)]
                la = float(lane_at(cv, s))
                sd = -1.0 if la > 0.0 else 1.0
                lat = sd * min(0.62 * W_, W_ - 25.0)
                if abs(lat - la) > 40.0:
                    defs.append({"kind": kind, "s": s, "lat": lat, "turn": float(rng.uniform(0, math.tau))})
                s += step
                first = s
        cv["defs"] = defs
        # the burrows' mouths
        if tn.get("burrow") or cv["w"].max() < 30.0:
            continue
        for size in ("l", "m", "s"):
            s = float(rng.uniform(0.5, 1.0)) * HOLE_EVERY[size] + 70.0
            while s < L - 70.0:
                i = at(s)
                W_, H_ = cv["w"][i], cv["h"][i]
                R = HOLE_R[size]
                if (size == "l" and (W_ < 74.0 or min(abs(s - j) for j in joins) < 150.0)) \
                        or min([abs(s - b) - r * (1.0 if size != "s" else 0.8) for b, r in busy] + [abs(s - o["s"]) - o["T"] - R - 6.0 for o in obs if o["t"] in ("baffle", "iris", "lintel")]
                               + [abs(s - h["s"]) - 1.6 * (R + HOLE_R[h["size"]]) for h in holes if h["tn"] == tn["name"]]) < 0.0:
                    s += 9.0
                    continue
                sd = 1.0 if rng.random() < 0.5 else -1.0
                b_ = H_ / 1.714
                if size == "s":
                    th = sd * float(rng.uniform(1.35, 2.85))
                elif size == "m":
                    th = sd * float(rng.uniform(1.2, 1.7))
                else:
                    th = sd * math.pi * 0.5
                dv = np.array([cv["r"][i][0] * math.sin(th), -math.cos(th), cv["r"][i][2] * math.sin(th)])
                o_ = cv["A"][i].copy()
                if size == "l":
                    o_[1] = cv["p"][i][1] + ridge_at(cv, s) + 0.62 * R
                d_wall = 1.0 / math.sqrt((math.sin(th) / W_) ** 2 + (math.cos(th) / b_) ** 2)
                if size == "l":
                    d_wall *= math.sqrt(max(0.2, 1.0 - ((o_[1] - cv["A"][i][1]) / b_) ** 2))
                back = dv + np.array([0.0, 0.0 if size == "l" else float(rng.uniform(-0.05, 0.35)), 0.0]) + cv["t"][i] * float(rng.uniform(-0.4, 0.4))
                back /= np.linalg.norm(back)
                m_ = o_ + dv * d_wall
                holes.append({"tn": tn["name"], "s": s, "size": size, "th": th, "r": R, "p": m_, "a": m_ - dv * R * 0.6, "b": m_ + back * HOLE_DEPTH[size],
                              "fy": (cv["p"][i][1] + float(ridge_at(cv, s))) if size == "l" else None, "k": tn["k"]})
                s += HOLE_EVERY[size] * float(rng.uniform(0.75, 1.25))
    # and round the caverns' walls
    for cav in CAVERNS:
        rng = np.random.default_rng(SEED + sum(ord(c) for c in cav["name"]) * 131)
        yw = math.radians(cav["yaw"])
        ports = [math.atan2(p[2] - cav["c"][2], p[0] - cav["c"][0]) for p in cav["ports"].values()]
        n = int(math.tau * (cav["rx"] + cav["rz"]) * 0.5 / 105.0)
        for q in range(n):
            a = (q + float(rng.uniform(0.2, 0.8))) / n * math.tau
            size = "l" if q % 9 == 4 and cav["name"] != "vault" else ("m" if q % 4 == 1 else "s")
            R = HOLE_R[size]
            if min(abs((a - p + math.pi) % math.tau - math.pi) for p in ports) < (0.36 if size != "l" else 0.5) * 420.0 / min(cav["rx"], cav["rz"]):
                continue
            hy = 0.62 * R if size == "l" else float(rng.uniform(14.0, 0.45 * cav["h"]))
            fall = math.sqrt(max(0.1, 1.0 - ((hy - 0.22 * cav["h"]) / (0.78 * cav["h"])) ** 2))
            lx, lz = math.cos(a) * cav["rx"] * fall, math.sin(a) * cav["rz"] * fall
            out = np.array([lx * math.cos(yw) + lz * math.sin(yw), 0.0, -lx * math.sin(yw) + lz * math.cos(yw)])
            dv = out / np.linalg.norm(out)
            m_ = np.array([cav["c"][0], cav["c"][1] + hy, cav["c"][2]]) + out
            holes.append({"tn": cav["name"], "s": 0.0, "size": size, "th": 0.0, "r": R, "p": m_, "a": m_ - dv * (R + 18.0), "b": m_ + dv * (HOLE_DEPTH[size] + 18.0),
                          "fy": float(cav["c"][1]) if size == "l" else None, "k": cav["k"], "cav": True})
    return holes


def hole_field(h, q):
    """A burrow's mouth: a tapering bore into the rock, flared where it opens."""
    a, b = h["a"], h["b"]
    ab = b - a
    u = np.clip((q - a) @ ab / (ab @ ab), 0.0, 1.0)
    d = np.linalg.norm(q - (a + u[:, None] * ab), axis=1)
    near = d < h["r"] * 1.6 + 34.0
    if not near.any():
        return near, None, None, None
    q, u, d = q[near], u[near], d[near]
    rad = h["r"] * (1.0 + 0.28 * np.clip(1.0 - np.abs(u - 0.3) / 0.22, 0.0, 1.0) - 0.22 * u) + 0.1 * h["r"] * fbm(q, 24.0, 1, SEED + 41)
    f = rad - d
    g = np.full(len(q), 1000.0)
    if h["fy"] is not None:
        g = q[:, 1] - h["fy"]
        f = np.minimum(f, g + 0.8 * fbm(q, 30.0, 1, SEED + 42))
    return near, f.astype(np.float32), np.full(len(q), h["r"], np.float32), g.astype(np.float32)


def obstacle_field(cv, tn, q, s, lat, h, W_, H_):
    """The nearest of a tunnel's obstacles to each point: + clear of it, - in it. Each is thick where it's rooted in the wall and thins to a
    round lip, in folds that follow the lip (`deep`: m in from it): the wall grown out, not a slab stood across the bore. (Until 2026-12-24
    flat slabs with a saw-toothed edge.) Everything here is wider than three voxels, or the mesh comes out jagged."""
    out = np.full(len(q), 1e3)
    lo, hi = s.min(), s.max()
    for o in cv["obs"]:
        if o["s"] < lo - 100.0 or o["s"] > hi + 100.0:
            continue
        m = np.abs(s - o["s"]) < 100.0
        if not m.any():
            continue
        sm, la, hm, Wm, Hm, qm = s[m], lat[m], h[m], W_[m], H_[m], q[m]
        T = o["T"]
        wav = 0.34 * T * fbm(qm, 44.0, 2, SEED + 51)
        t = np.clip(hm / Hm, 0.0, 1.0)
        al = np.abs(sm - o["s"] + 9.0 * fbm(qm, 75.0, 1, SEED + 53))
        k = o["t"]
        if k in ("pillars", "fangs"):
            f = np.full(len(la), 1e3)
            for cl, cs, r in o["c"]:
                x, z = la - cl, sm - o["s"] - cs
                dd = np.hypot(x, z)
                if k == "pillars":
                    rad = r * (0.74 + 2.6 * (t - 0.42) ** 2) * (1.0 + 0.09 * np.cos(4.0 * np.arctan2(z, x) + hm / 34.0 + cl))  # (fluted, with a slow twist)
                else:
                    u = np.clip((hm - 36.0) / np.maximum(Hm - 36.0, 1.0), -0.6, 1.2)
                    rad = 1.3 * r * np.where(u > 0.0, np.maximum(u, 0.0) ** 0.8, u) + 1.1 * r * np.maximum(u - 0.6, 0.0)
                f = smin(f, dd - rad, 9.0)
            out[m] = np.minimum(out[m], f + 0.4 * wav)
            continue
        if k == "baffle":
            lip = o["gw"] + 3.5 * np.sin(hm / 27.0 + o["s"]) * np.clip(t * 3.0, 0, 1) + 14.0 * np.clip(t - 0.5, 0, 1) ** 2 * 4.0
            deep = np.abs(la - o["gap"]) - lip
        elif k == "iris":
            hc = 0.42 * o["b"] + 14.0
            dy = np.maximum(hm - hc, 0.0) / o["b"]
            ex = (la - o["gap"]) / o["a"]
            deep = (np.sqrt(ex ** 2 + dy ** 2) - 1.0) * min(o["a"], o["b"]) - 3.0 * (0.5 + 0.5 * np.cos(np.arctan2(dy, ex) * 5.0 + o["s"]))
        else:
            # (a brow, hung with a few long folds of all lengths; none under LINTEL_H)
            base = np.minimum(LINTEL_H if k == "lintel" else o["hh"] + 45.0, 0.72 * Hm)
            ph = la / 41.0 + 0.9 * np.sin(la / 63.0 + o["s"])
            hang = (0.5 + 0.5 * np.cos(2.0 * math.pi * ph)) ** 2 * (0.55 + 0.45 * np.sin(la * 0.071 + o["s"] * 1.7))
            deep = hm - (base + 15.0 * (1.0 - hang) + 10.0 * (la / np.maximum(Wm, 1.0)) ** 2 - 4.0)
        d = np.clip(deep, 0.0, 90.0)
        thk = T * (0.55 + 1.15 * (d / 90.0) ** 0.8 + 0.5 * np.clip(0.2 - t, 0.0, 0.2) / 0.2)
        thk += 0.17 * T * np.cos(d / 5.6 + 2.0 * fbm(qm, 58.0, 1, SEED + 52)) * np.clip(d / 14.0, 0.0, 1.0)
        f = smax(al - thk, -deep, 1.1 * T)
        out[m] = np.minimum(out[m], f + 0.8 * wav * np.clip(0.25 + d / 30.0, 0.0, 1.0))
    return out


# ------------------------------------------------------------------------------------------------------------------
# THE FIELD's primitives: each returns the open-space distance (approximate) for the points q (N x 3), and the bore's
# half width there (for the size grid)
def tunnel_field(tn, cv, q):
    """... only for the points near the curve: (which of q, f, the half width, the height over the floor)."""
    dist, idx = cv["tree"].query(q, distance_upper_bound=cv["reach"])
    near = np.isfinite(dist)
    if not near.any():
        return near, None, None, None
    q, idx = q[near], idx[near]
    A, b_ax, c_ax = cv["A"], cv["b_ax"], cv["c_ax"]
    d = q - A[idx]
    lat = np.einsum("ij,ij->i", d, cv["r"][idx])
    along = np.einsum("ij,ij->i", d, cv["t"][idx])
    vert = d[:, 1]
    W = cv["w"][idx]
    B = b_ax[idx]
    e = np.sqrt((lat / W) ** 2 + (vert / B) ** 2)
    f_ell = (1.0 - e) * np.minimum(W, B)
    # the walls wander (two scales), the ribs bulge in (partial, deeper in), the strata step
    amp = tn["noise"] * W
    # (nothing under about 20 m across: the 4 m voxels can't hold it, it came out as lumps and torn edges)
    f_ell += amp * fbm(q, 74.0, 2, SEED + 1) + 0.24 * amp * fbm(q, 30.0, 1, SEED + 2)
    if tn["ribs"] > 0.0:
        s = cv["s"][idx]
        period = 46.0
        wob = fbm(q, 90.0, 2, SEED + 3)
        ph = 2 * math.pi * (s / period + 0.35 * wob)
        rib = np.maximum(0.0, np.cos(ph)) ** 5 + 0.4 * np.maximum(0.0, np.cos(ph + 1.25)) ** 7  # (a rib and a thinner one beside it)
        keep = np.clip((fbm(q, 110.0, 2, SEED + 4) + 0.15) * 3.0, 0.0, 1.0)
        above = np.clip((vert + c_ax[idx] - 14.0) / 20.0, 0.0, 1.0)  # (never across the floor)
        f_ell -= tn["ribs"] * 0.1 * W * rib * keep * above
        # the tendons: cords along the bore, over and under the ribs, thicker with depth, wandering round it
        phi = np.arctan2(lat, vert + 1e-6)
        cord = np.maximum(0.0, np.cos(phi * 7.0 + 2.2 * wob + 0.8 * np.sin(s / 130.0))) ** 5 * (1.0 - 0.75 * rib)
        f_ell -= np.clip(tn["k"] - 0.25, 0.0, 0.7) * 0.075 * W * cord * above * np.clip((fbm(q, 140.0, 1, SEED + 8) + 0.35) * 2.5, 0.0, 1.0)
    # (the strata: in places, the bare rock's more than the deep's; every wall ringed with them was half of what looked lumpy)
    f_ell += (1.5 - tn["ribs"]) * np.sin(q[:, 1] * (2 * math.pi / 24.0) + 2.5 * fbm(q, 60.0, 1, SEED + 5)) * np.clip((fbm(q, 160.0, 1, SEED + 9) + 0.1) * 2.5, 0.0, 1.0)
    f_floor = vert + c_ax[idx] + 1.3 * fbm(q, 46.0, 2, SEED + 6)
    if cv["obs"]:
        sq = cv["s"][idx] + along
        f_floor = f_floor - ridge_at(cv, sq)
        for d_ in cv["defs"]:  # (the floor heaped up round a turret's or a pustule's foot: it stands in the rock, not on it)
            if sq.min() - 60.0 < d_["s"] < sq.max() + 60.0:
                dd = np.hypot(sq - d_["s"], lat - d_["lat"])
                f_floor = f_floor - 5.5 * np.exp(-((dd - 20.0) / 8.5) ** 2) * (1.0 + 0.5 * fbm(q, 30.0, 1, SEED + 61))
        f_ell = smin(f_ell, obstacle_field(cv, tn, q, sq, lat, vert + c_ax[idx], W, cv["h"][idx]), 24.0)  # (24 m: rooted in the wall)
    f = smin(f_ell, f_floor, 8.0)  # (the wall's foot eased into the floor)
    # the ends: rounded (a junction's end is inside what it meets; a dead end closes)
    last = len(A) - 1
    over = np.where(idx == 0, np.maximum(-along, 0.0), 0.0) + np.where(idx == last, np.maximum(along, 0.0), 0.0)
    f = f - over * (1.6 if tn.get("dead_end") else 1.0)
    return near, f.astype(np.float32), W.astype(np.float32), f_floor.astype(np.float32)


def check_ports(cav):
    """Every way into a cavern must end well inside it (else a skin of rock is left across its mouth)."""
    cx, fy, cz = cav["c"]
    yw = math.radians(cav["yaw"])
    for pn, pp in cav["ports"].items():
        dx, dz = pp[0] - cx, pp[2] - cz
        lx = dx * math.cos(yw) - dz * math.sin(yw)
        lz = dx * math.sin(yw) + dz * math.cos(yw)
        e = math.hypot(lx / cav["rx"], lz / cav["rz"])
        assert e < 0.85, "port %s of %s is at %.2f of its radius: move it inside" % (pn, cav["name"], e)


def clear_pillars(cav):
    """Pillars standing in the BETA's lanes across the hall (each port to its middle) are left out: a lane carries a
    spread of BETA (to 0.46 of the bore's radius either side) and nothing steers them round rock in a lane."""
    keep = []
    hub = cav.get("hub", cav["c"])
    c = np.array([hub[0], hub[2]], float)
    for (px, pz, pr) in cav.get("pillars", []):
        p = np.array([px, pz], float)
        near = 1e9
        for pp in cav["ports"].values():
            a = np.array([pp[0], pp[2]], float)
            ab = c - a
            t = np.clip((p - a).dot(ab) / ab.dot(ab), 0.0, 1.0)
            near = min(near, float(np.linalg.norm(a + ab * t - p)))
        if near > 1.6 * pr + 55.0:
            keep.append((px, pz, pr))
        else:
            print("  (pillar at %d, %d left out: %.0f m from a lane)" % (px, pz, near))
    return keep


def hangers(cav):
    """Spikes hung from a cavern's roof, none lower than a machine flying across it needs."""
    rng = np.random.default_rng(SEED + sum(ord(c) for c in cav["name"]) * 53)
    out = []
    for _q in range(int(cav["rx"] * cav["rz"] / 7000.0)):
        a, r = rng.uniform(0, math.tau), math.sqrt(rng.uniform(0.0, 0.62))
        x, z = cav["c"][0] + math.cos(a) * r * cav["rx"], cav["c"][2] + math.sin(a) * r * cav["rz"]
        if cav["name"] == "core" and math.hypot(x - SUPERIOR["p"][0], z - SUPERIOR["p"][2]) < SUPERIOR["r"] + 230.0:
            continue  # (the Superior's tails' room)
        out.append((float(x), float(z), float(rng.uniform(9.0, 20.0)), float(cav["c"][1] + rng.uniform(0.42, 0.72) * cav["h"])))
    return out


def cavern_field(cav, q):
    cx, fy, cz = cav["c"]
    yw = math.radians(cav["yaw"])
    rx, rz, h = cav["rx"], cav["rz"], cav["h"]
    b = 0.78 * h
    cy = fy + 0.22 * h
    dx, dz = q[:, 0] - cx, q[:, 2] - cz
    lx = dx * math.cos(yw) - dz * math.sin(yw)
    lz = dx * math.sin(yw) + dz * math.cos(yw)
    ly = q[:, 1] - cy
    e = np.sqrt((lx / rx) ** 2 + (ly / b) ** 2 + (lz / rz) ** 2)
    near = (e < 1.45) & (q[:, 1] > fy - 40.0)
    if not near.any():
        return near, None, None, None
    q, e = q[near], e[near]
    f_ell = (1.0 - e) * min(rx, rz, b)
    f_ell += 0.11 * min(rx, rz) * fbm(q, 150.0, 2, SEED + 11) + 7.0 * fbm(q, 52.0, 2, SEED + 12)
    f_ell += 1.3 * np.sin(q[:, 1] * (2 * math.pi / 27.0) + 2.0 * fbm(q, 80.0, 1, SEED + 13)) * np.clip((fbm(q, 190.0, 1, SEED + 20) + 0.1) * 2.5, 0.0, 1.0)
    # (terraces: the wall steps back as it goes up; buttresses run down it)
    st = q[:, 1] / 74.0 + 0.7 * fbm(q, 170.0, 1, SEED + 17)
    f_ell += 8.0 * (0.5 + 0.5 * np.cos(2 * math.pi * st)) ** 2 * np.clip(0.55 + 1.2 * fbm(q, 210.0, 1, SEED + 23), 0.0, 1.0)  # (rounded, and not all the way round)
    ang = np.arctan2(q[:, 2] - cz, q[:, 0] - cx)
    rh = np.hypot((q[:, 0] - cx) / rx, (q[:, 2] - cz) / rz)  # (gone before the crown, where they'd all run into one point)
    f_ell -= np.clip((rh - 0.35) / 0.35, 0.0, 1.0) * (6.0 + 10.0 * min(1.0, cav["k"])) * np.maximum(0.0, np.cos(ang * round((rx + rz) * 0.5 / 34.0) + 2.0 * fbm(q, 170.0, 1, SEED + 18))) ** 4
    f_floor = q[:, 1] - fy + 1.7 * fbm(q, 52.0, 2, SEED + 14)
    f = smin(f_ell, f_floor, 12.0)
    # the pillars left standing: waisted in the middle, flared where they meet the floor and the roof
    for (px, pz, pr) in cav.get("pillars", []):  # (clear_pillars has been over them)
        dxz = np.hypot(q[:, 0] - px, q[:, 2] - pz)
        m = dxz < 2.6 * pr + 80.0  # (only what's near it)
        if not m.any():
            continue
        t = (q[m, 1] - (fy + 0.45 * h)) / (0.55 * h)
        rad = pr * (0.75 + 0.9 * t * t) + 0.22 * pr * fbm(q[m], 46.0, 2, SEED + 16 + int(px))
        rad = rad * (1.0 + 0.08 * np.cos(5.0 * np.arctan2(q[m, 2] - pz, q[m, 0] - px) + q[m, 1] / 38.0))
        f[m] = smin(f[m], dxz[m] - rad, 14.0)
    for (px, pz, pr, py) in cav.get("hang", []):  # (spikes hung from the roof, down to py)
        dxz = np.hypot(q[:, 0] - px, q[:, 2] - pz)
        m = (dxz < 1.8 * pr + 80.0) & (q[:, 1] > py - 80.0)
        if not m.any():
            continue
        rad = pr * np.clip((q[m, 1] - py) / 90.0, -0.6, 1.5) + 0.2 * pr * fbm(q[m], 34.0, 1, SEED + 19 + int(px))
        f[m] = smin(f[m], dxz[m] - rad, 16.0)
    if cav["name"] == "core":
        sp = SUPERIOR
        t = np.clip((q[:, 1] - sp["p"][1]) / (sp["h"] * 0.97), 0.0, 1.0)
        rad = 0.95 * sp["r"] * np.maximum(1.0 - t ** 2.4, 0.0) ** 0.62 * (0.82 + 0.18 * np.sin(np.minimum(1.0, t * 2.2) * math.pi * 0.5))
        f = np.minimum(f, np.maximum(np.hypot(q[:, 0] - sp["p"][0], q[:, 2] - sp["p"][2]) - rad, np.where(t >= 1.0, q[:, 1] - sp["p"][1] - 0.97 * sp["h"], -1e3)))
    return near, f.astype(np.float32), np.full(len(q), float(min(rx, rz)), np.float32), f_floor.astype(np.float32)


def shaft_field(sh, q):
    dxz = np.hypot(q[:, 0] - sh["x"], q[:, 2] - sh["z"])
    near = (dxz < sh["r"] * 1.5 + 40.0) & (q[:, 1] > sh["y0"] - 60.0) & (q[:, 1] < sh["y1"] + 60.0)
    if not near.any():
        return near, None, None, None
    q, dxz = q[near], dxz[near]
    f_side = sh["r"] - dxz + 0.14 * sh["r"] * fbm(q, 52.0, 2, SEED + 21)
    f = np.minimum(f_side, np.minimum(q[:, 1] - sh["y0"], sh["y1"] - q[:, 1]))
    return near, f.astype(np.float32), np.full(len(q), float(sh["r"]), np.float32), (q[:, 1] - sh["y0"]).astype(np.float32)


# ------------------------------------------------------------------------------------------------------------------
# THE TILES. Three passes over every core: the field (carve), then what comes of it (finish: the distance, the floors, the mesh, the
# collision's bricks, each with PAD voxels of its neighbours), then what sees what (see).
W = {}  # a worker's own: the curves, the sparse distance field


def prims():
    """Every primitive with its box (for which tiles it touches)."""
    curves = {tn["name"]: curve(tn["pts"]) for tn in TUNNELS}
    HOLES[:] = plan(curves)
    boxes = []
    for cav in CAVERNS:
        check_ports(cav)
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        boxes.append(("t", tn, cv["A"].min(axis=0) - cv["reach"], cv["A"].max(axis=0) + cv["reach"]))
    for cav in CAVERNS:
        cx, fy, cz = cav["c"]
        r = max(cav["rx"], cav["rz"]) * 1.45
        boxes.append(("c", cav, np.array([cx - r, fy - 40, cz - r]), np.array([cx + r, fy + cav["h"] * 1.4, cz + r])))
    for sh in SHAFTS:
        r = sh["r"] * 1.5 + 40
        boxes.append(("s", sh, np.array([sh["x"] - r, sh["y0"] - 60, sh["z"] - r]), np.array([sh["x"] + r, sh["y1"] + 60, sh["z"] + r])))
    for h in HOLES:
        r = h["r"] * 1.6 + 36.0
        boxes.append(("h", h, np.minimum(h["a"], h["b"]) - r, np.maximum(h["a"], h["b"]) + r))
    return curves, boxes


HOLES = []
stretch()  # (every process: the workers import this too)


def init_carve(caverns):
    CAVERNS[:] = caverns  # (the parent's: its pillars already cleared out of the lanes)
    W["curves"], W["boxes"] = prims()


def carve(job):
    """A tile's field: (its key, F, its size-grid cells), or None if it's all rock."""
    key, tlo = job
    thi = tlo + TM
    c = (np.arange(TILE) + 0.5) * VS
    X, Y, Z = np.meshgrid(tlo[0] + c, tlo[1] + c, tlo[2] + c, indexing="ij")
    q = np.stack([X.ravel(), Y.ravel(), Z.ravel()], axis=1)
    F = np.full(len(q), -80.0, np.float32)
    Fh = np.full(len(q), 1000.0, np.float32)  # the height over its floor of what's there
    S = np.zeros(len(q), np.float32)
    for kind, prim, blo, bhi in W["boxes"]:
        if np.any(bhi < tlo) or np.any(blo > thi):
            continue
        near, f, w, g = tunnel_field(prim, W["curves"][prim["name"]], q) if kind == "t" else (cavern_field(prim, q) if kind == "c" else (shaft_field(prim, q) if kind == "s" else hole_field(prim, q)))
        if f is None:
            continue
        if kind == "h":  # (a mouth: a small round at its edge)
            F[near], Fh[near] = smax(F[near], f, 7.0), np.where(f > F[near], g, Fh[near])
        else:
            F[near], Fh[near] = union(F[near], Fh[near], f, g)
        S[near] = np.maximum(S[near], np.where(f > 0.0, w, 0.0))
    if F.max() < -30.0:
        return None
    sk = int(SIZE_CELL / VS)
    S = S.reshape(TILE // sk, sk, TILE // sk, sk, TILE // sk, sk).max(axis=(1, 3, 5))
    return key, F.reshape((TILE,) * 3), S


def true_distance(F):
    """The smooth field is a fair surface but not a distance: near the surface it's divided by its gradient, further out the
    exact distance to the other side (a Euclidean distance transform)."""
    gx, gy, gz = np.gradient(F, VS)
    near = F / np.maximum(np.sqrt(gx * gx + gy * gy + gz * gz), 0.2)
    op = F > 0.0
    if not op.any():
        return np.full(F.shape, -80.0, np.float32)
    if op.all():
        return np.full(F.shape, 80.0, np.float32)
    d_out = ndimage.distance_transform_edt(op).astype(np.float32) * VS
    d_in = ndimage.distance_transform_edt(~op).astype(np.float32) * VS
    far = np.where(op, d_out - 0.5 * VS, -(d_in - 0.5 * VS))
    return np.where(np.abs(F) < 2.0 * VS, near, far).astype(np.float32)


def padded(fields, key):
    """A tile's field with PAD voxels of its neighbours (none: rock)."""
    P = np.full((TILE + 2 * PAD,) * 3, -80.0, np.float32)
    cut = {-1: (slice(0, PAD), slice(TILE - PAD, TILE)), 0: (slice(PAD, PAD + TILE), slice(0, TILE)), 1: (slice(PAD + TILE, None), slice(0, PAD))}
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                F = fields.get((key[0] + dx, key[1] + dy, key[2] + dz))
                if F is not None:
                    P[cut[dx][0], cut[dy][0], cut[dz][0]] = F[cut[dx][1], cut[dy][1], cut[dz][1]]
    return P


def init_finish(kpts, kval, lines, grown):
    W["ktree"], W["kval"] = cKDTree(kpts), kval
    W["ltree"], W["lright"] = cKDTree(lines[0]), lines[1]
    W["gtree"], W["grad"] = cKDTree(grown[0]), grown[1]


def lines_and_growth(curves):
    """For the mesh's look: the conduits along the floors (points down each, and which way's right of it), and what's grown rather than
    bored (the obstacles, the burrows' rims: points and how far each reaches)."""
    lp, lr, gp, gr = [], [], [], []
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        if cv["w"].max() < 30.0:
            continue
        s = cv["s"]
        for sd in (-1.0, 1.0):
            ends = np.clip(np.minimum(s, s[-1] - s) / 140.0, 0.0, 1.0)  # (no wandering at its ends: the next tunnel's go on from there)
            lat = sd * cv["w"] * (0.34 + 0.13 * ends * ends * (3.0 - 2.0 * ends) * np.sin(s / 83.0 + sd * 1.3 + len(tn["name"])))
            q = cv["p"] + cv["r"] * lat[:, None]
            q[:, 1] += ridge_at(cv, s)
            lp.append(q)
            lr.append(-sd * cv["r"])  # (toward the middle: between the two both read the same way. With both to the right the change-over drew a third, torn line)
        for o in cv["obs"]:
            i = int(np.clip(np.searchsorted(s, o["s"]), 0, len(s) - 1))
            # (only their edges are worn pale, fading into the same rock as the walls: painted whole, they looked stuck on)
            H = cv["h"][i]
            if o["t"] in ("pillars", "fangs"):
                for cl, cs, r in o["c"]:
                    for h in np.arange(0.3 * H, 0.6 * H, 12.0) if o["t"] == "pillars" else np.arange(38.0, 38.0 + 0.3 * H, 10.0):
                        gp.append(cv["p"][i] + cv["r"][i] * cl + cv["t"][i] * cs + [0, h, 0])
                        gr.append(r * 1.1 + 12.0)
                continue
            if o["t"] == "baffle":
                rim = [(o["gap"] + sg * (o["gw"] + 9.0), h) for sg in (-1.0, 1.0) for h in np.arange(12.0, 0.9 * H, 11.0)]
            elif o["t"] == "iris":
                rim = [(o["gap"] + (o["a"] + 9.0) * math.cos(a), 0.42 * o["b"] + 14.0 + (o["b"] + 9.0) * math.sin(a)) for a in np.linspace(0.0, math.pi, 24)]
            else:
                rim = [(la, min(LINTEL_H if o["t"] == "lintel" else o["hh"] + 45.0, 0.72 * H) + 12.0) for la in np.arange(-0.9 * cv["w"][i], 0.9 * cv["w"][i], 11.0)]
            for la, h in rim:
                if (la / cv["w"][i]) ** 2 < 1.0:
                    gp.append(cv["p"][i] + cv["r"][i] * la + [0, h, 0])
                    gr.append(o["T"] + 20.0)
    for cav in CAVERNS:
        for pp in cav["ports"].values():
            a, b = np.array(pp, float), np.array(cav.get("hub", cav["c"]), float)
            n = int(np.linalg.norm(b - a) / 2.0) + 2
            q = a + (b - a) * np.linspace(0, 1, n)[:, None]
            d = (b - a) / max(np.linalg.norm(b - a), 1e-6)
            rt = np.array([-d[2], 0.0, d[0]])
            q += rt * (26.0 * np.sin(np.linspace(0, 9.0, n)))[:, None]
            lp.append(q)
            lr.append(np.repeat(rt[None, :], n, axis=0))
        for (px, pz, pr) in cav["pillars"]:
            for h in np.arange(0.3 * cav["h"], 0.62 * cav["h"], 16.0):
                gp.append(np.array([px, cav["c"][1] + h, pz]))
                gr.append(pr * 1.1 + 12.0)
        for (px, pz, pr, py) in cav["hang"]:
            for h in np.arange(0.0, 45.0, 14.0):
                gp.append(np.array([px, py + h, pz]))
                gr.append(pr * 1.6 + 10.0)
    for h in HOLES:
        gp.append(h["p"])
        gr.append(h["r"] * 1.7)
    # (where two come together one of them stops short: side by side they swapped over again and again, a tangle of broken lines at every junction)
    for n in range(1, len(lp)):
        old = np.concatenate(lp[:n])
        tip = np.concatenate([np.isin(np.arange(len(q)), (0, len(q) - 1)) for q in lp[:n]] + [[True]])  # (end to end with one: right up to it)
        d, i = cKDTree(old).query(lp[n], distance_upper_bound=16.0)
        keep = ~np.isfinite(d) | (tip[i] & (d > 2.0))
        lp[n], lr[n] = lp[n][keep], lr[n][keep]
    return (np.vstack(lp), np.vstack(lr)), (np.array(gp), np.array(gr))


def finish(job):
    """What comes of a tile, from its field and PAD voxels of its neighbours': (key, the distance as bytes, the floors
    [column x, column z, y], the mesh's LODs)."""
    key, tlo, P = job
    P = ndimage.gaussian_filter(np.clip(P, -24.0, 24.0), 0.7, mode="nearest")  # (what's narrower than the grid: gone, for the mesh and for what stands on it alike)
    D = true_distance(P)
    plo = tlo - PAD * VS
    core = np.s_[PAD:PAD + TILE, PAD:PAD + TILE, PAD:PAD + TILE]
    qd = (np.clip(np.round(D[core] / Q), -127, 127) + 128).astype(np.uint8)
    # every floor in every column: going up, rock to open with at least 4 voxels of open over it
    op = D > 0.0
    ok = op.copy()
    for k in range(1, 4):
        ok[:, :-k, :] &= op[:, k:, :]
    trans = ok[core] & ~op[PAD:PAD + TILE, PAD - 1:PAD + TILE - 1, PAD:PAD + TILE]
    ix, iy, iz = np.nonzero(trans)
    a = D[ix + PAD, iy + PAD - 1, iz + PAD]
    b = D[ix + PAD, iy + PAD, iz + PAD]
    y = tlo[1] + (iy - 0.5) * VS + VS * (-a) / np.maximum(b - a, 1e-6)
    floors = np.stack([ix + key[0] * TILE, iz + key[2] * TILE, y], axis=1)
    lods = []
    for step in (1, 2, 4):
        lods.append(tile_mesh(P, D, tlo, plo, step))
    return key, qd, floors, lods


def tile_mesh(P, D, tlo, plo, step):
    """Marching cubes over a tile (every `step` voxels, up to and with its neighbours' first), normals off the field, ambient occlusion
    and the depth's look baked per vertex: (centre, radius, verts, normals, custom RGBA8, indices), or None."""
    e = PAD + TILE + 1
    G = P[PAD:e:step, PAD:e:step, PAD:e:step]
    if G.min() >= 0.0 or G.max() <= 0.0:
        return None
    verts, faces, _, _ = measure.marching_cubes(G, level=0.0, spacing=(VS * step,) * 3)
    if len(faces) == 0:
        return None

    def at(F, p):
        return ndimage.map_coordinates(F, ((p - plo) / VS - 0.5).T, order=1, mode="nearest")
    verts = verts + tlo + 0.5 * VS
    n = np.stack([at(P, verts + o) - at(P, verts - o) for o in np.eye(3) * 3.0], axis=1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    # the winding: Godot's front faces are clockwise, seen from the open side (the normal's)
    v0, v1, v2 = verts[faces[:, 0]], verts[faces[:, 1]], verts[faces[:, 2]]
    flip = np.einsum("ij,ij->i", np.cross(v1 - v0, v2 - v0), n[faces[:, 0]] + n[faces[:, 1]] + n[faces[:, 2]]) > 0.0
    faces[flip] = faces[flip][:, ::-1]
    ao = np.zeros(len(verts))
    for dist in (6.0, 16.0, 40.0):
        ao += np.clip(at(D, verts + n * dist) / dist, 0.0, 1.0)
    k = W["kval"][W["ktree"].query(verts)[1]]
    # (b: how far right of the nearest conduit, 24 m either way; a: how grown it is)
    _d, li = W["ltree"].query(verts)
    dl = verts - W["ltree"].data[li]
    sg = np.clip(np.einsum("ij,ij->i", dl, W["lright"][li]) / 24.0, -1.0, 1.0)
    sg = np.where(np.abs(dl[:, 1]) > 14.0, -1.0, sg)
    sg = np.where(np.abs(np.einsum("ij,ij->i", dl * [1, 0, 1], W["lright"][li][:, [2, 1, 0]] * [-1, 0, 1])) > 5.0, -1.0, sg)  # (past a conduit's end: none)
    gd, gi = W["gtree"].query(verts)
    grown = np.clip((1.0 - gd / W["grad"][gi]) * 1.4, 0.0, 1.0)
    cust = np.stack([ao / 3.0, np.clip(k / 1.2, 0, 1), sg * 0.5 + 0.5, grown], axis=1)
    cust = np.clip(np.round(cust * 255.0), 0, 255).astype(np.uint8)
    lo_c, hi_c = verts.min(axis=0), verts.max(axis=0)
    ctr = np.round((lo_c + hi_c) * 0.5)
    # (rounded, to 1/64 m and 1/128: nothing you'd see, and the file packs to half)
    return (ctr, float(np.linalg.norm(hi_c - lo_c) * 0.5), (np.round((verts - ctr) * 64.0) / 64.0).astype(np.float32),
            (np.round(n * 128.0) / 128.0).astype(np.float32), cust, faces.ravel().astype(np.uint32))


class Field:
    """The distance field, sparse: the tiles there are; everything else rock."""

    def __init__(self, lo, slots, store):
        self.lo, self.slots, self.store = lo, slots, store

    def _get(self, i):
        shp = np.array(self.slots.shape) * TILE
        ok = np.all((i >= 0) & (i < shp), axis=1)
        j = np.where(ok[:, None], i, 0)
        t = j // TILE
        sl = self.slots[t[:, 0], t[:, 1], t[:, 2]]
        ok &= sl >= 0
        r = j - t * TILE
        v = (self.store[np.where(ok, sl, 0), r[:, 0], r[:, 1], r[:, 2]].astype(np.float32) - 128.0) * Q
        return np.where(ok, v, -63.5)

    def near(self, p):
        """The nearest voxel's (for marching rays: quick)."""
        return self._get(np.floor((p - self.lo) / VS).astype(np.int64))

    def __call__(self, p):
        p = np.atleast_2d(p)
        c = (p - self.lo) / VS - 0.5
        i = np.floor(c).astype(np.int64)
        f = c - i
        out = np.zeros(len(p))
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                    out += w * self._get(i + [dx, dy, dz])
        return out


def init_see(lo, slots, path, srcs, tgts, mids):
    W["field"] = Field(lo, slots, np.load(path, mmap_mode="r"))
    W["srcs"], W["tgts"], W["mids"] = srcs, tgts, mids


def see(i):
    """The tiles (after i) with something of theirs in sight of tile i: rays from points in its open to points just off their rock
    and in their open, a few dozen first, a few hundred for the ones not seen yet."""
    rng = np.random.default_rng(SEED + i)
    mids, field = W["mids"], W["field"]
    js = [j for j in range(i + 1, len(mids)) if np.linalg.norm(mids[j] - mids[i]) < SEE]
    seen = []
    for rays in (40, 160):
        if not js:
            break
        a = np.concatenate([W["srcs"][i][rng.integers(0, len(W["srcs"][i]), rays)] for _ in js])
        b = np.concatenate([W["tgts"][j][rng.integers(0, len(W["tgts"][j]), rays)] for j in js])
        who = np.repeat(np.arange(len(js)), rays)
        L = np.linalg.norm(b - a, axis=1)
        dv = (b - a) / np.maximum(L, 1e-6)[:, None]
        t = np.zeros(len(a))
        hit = np.zeros(len(js), bool)
        live = np.arange(len(a))
        for _ in range(900):
            d = field.near(a[live] + dv[live] * t[live][:, None])
            t[live] += np.maximum(d * 0.95, 2.0)
            through = live[(d >= 0.0) & (t[live] >= L[live])]
            hit[who[through]] = True
            live = live[(d >= 0.0) & (t[live] < L[live])]
            live = live[~hit[who[live]]]
            if len(live) == 0:
                break
        seen += [js[k] for k in np.nonzero(hit)[0]]
        js = [js[k] for k in np.nonzero(~hit)[0]]
    return i, seen


def floor_near(idx0, fy, nz, lo, x, z, y_guess):
    ix = int(math.floor((x - lo[0]) / VS))
    iz = int(math.floor((z - lo[2]) / VS))
    c = ix * nz + iz
    ys = fy[idx0[c]:idx0[c + 1]]
    if len(ys) == 0:
        return None
    return float(ys[np.argmin(np.abs(ys - y_guess))])


def wopen(path, mode, **kw):
    """open() for writing, tried again: a running game holds the file for a moment (Windows: Errno 22 or 13)."""
    import time
    for k in range(180):
        try:
            return open(path, mode, **kw)
        except OSError:
            if k == 0:
                print("  (%s is held by something: waiting)" % os.path.basename(path))
            time.sleep(1.0)
    return open(path, mode, **kw)


def write_packed(path, magic, raw):
    """A file: its magic (its first letter small: zstd), its length unpacked, the rest packed (hive_slim.pack; VoxelTunnels._unpack)."""
    with wopen(path, "wb") as fh:
        fh.write(hive_slim.pack(magic, raw))


def write_mesh(path, chunks):
    """chunks: (its section, its LOD, (centre, radius, verts, normals, custom, indices))."""
    chunks = hive_slim.slim_all(chunks)
    out = [struct.pack("<I", len(chunks))]
    for sec, lod, (c, r, v, nn, cu, ix) in chunks:
        out += [struct.pack("<4fIIII", c[0], c[1], c[2], r, lod, sec, len(v), len(ix)), v.tobytes(), nn.tobytes(), cu.tobytes(), ix.tobytes()]
    write_packed(path, b"HVM2", b"".join(out))


def write_sdf(path, tiles, dims, S, lo):
    """The distance field in 8^3 bricks (a byte, 128 + the distance in Q m steps): a brick all far rock or all far open is a
    code, not stored."""
    per = TILE // BRICK
    nb = np.array(dims) * per
    index = np.full(nb, -1, np.int32)
    data, n = [], 0
    for (tx, ty, tz), qd in tiles.items():
        b = qd.reshape(per, BRICK, per, BRICK, per, BRICK).transpose(0, 2, 4, 1, 3, 5).reshape(per ** 3, BRICK ** 3)
        rock = b.max(axis=1) <= 1
        opn = b.min(axis=1) >= 255
        keep = ~rock & ~opn
        ids = np.where(rock, -1, -2)
        ids[keep] = n + np.arange(keep.sum())
        n += int(keep.sum())
        data.append(b[keep].tobytes())
        index[tx * per:(tx + 1) * per, ty * per:(ty + 1) * per, tz * per:(tz + 1) * per] = ids.reshape(per, per, per)
    Sq = np.clip(np.round(S / 2.0), 0, 255).astype(np.uint8)
    raw = struct.pack("<4f", lo[0], lo[1], lo[2], VS) + struct.pack("<4I", BRICK, *[int(x) for x in nb]) + struct.pack("<f3I", SIZE_CELL, *S.shape) \
        + struct.pack("<I", n) + index.astype("<i4").tobytes() + Sq.tobytes() + b"".join(data)
    write_packed(path, b"HVS2", raw)
    return n, int(np.prod(nb))


def write_floors(path, idx0, fy, lo, nx, nz):
    write_packed(path, b"HVF2", struct.pack("<3f2I", lo[0], lo[2], VS, nx, nz) + struct.pack("<I", len(fy)) + idx0.astype("<i4").tobytes() + fy.astype("<f4").tobytes())


# ------------------------------------------------------------------------------------------------------------------
def main():
    t0 = time.time()
    sys.stdout.reconfigure(line_buffering=True)
    check_apart()
    for cav in CAVERNS:
        cav["pillars"] = clear_pillars(cav)
        cav["hang"] = hangers(cav)
    curves, boxes = prims()
    lo = np.floor(np.min([b[2] for b in boxes], axis=0) / TM) * TM
    hi = np.ceil(np.max([b[3] for b in boxes], axis=0) / TM) * TM
    dims = tuple(int(round(x)) for x in (hi - lo) / TM)
    nx, ny, nz = (d * TILE for d in dims)
    # the tiles anything might be in: a primitive's points within its reach
    want = set()
    for kind, prim, blo, bhi in boxes:
        a = np.floor((blo - lo) / TM).astype(int)
        b = np.ceil((bhi - lo) / TM).astype(int)
        for tx in range(a[0], b[0]):
            for ty in range(a[1], b[1]):
                for tz in range(a[2], b[2]):
                    key = (tx, ty, tz)
                    if key in want:
                        continue
                    if kind == "t":
                        cv = curves[prim["name"]]
                        tl = lo + np.array(key) * TM
                        dd = np.maximum(np.maximum(tl - cv["A"], cv["A"] - (tl + TM)), 0.0)
                        if np.sqrt((dd * dd).sum(axis=1)).min() > cv["reach"]:
                            continue
                    want.add(key)
    print("%.1f x %.1f x %.1f km, %d tiles of %d to carve" % (*(hi - lo) / 1000.0, len(want), int(np.prod(dims))))
    cores = max(2, (os.cpu_count() or 4) - 2)
    S = np.zeros(tuple(int(d * TM / SIZE_CELL) for d in dims), np.float32)
    per = int(TM / SIZE_CELL)
    fields = {}
    with mp.Pool(cores, init_carve, (CAVERNS,)) as pool:
        for got in pool.imap_unordered(carve, [(k, lo + np.array(k) * TM) for k in sorted(want)], chunksize=2):
            if got is not None:
                key, F, s3 = got
                fields[key] = F
                S[key[0] * per:(key[0] + 1) * per, key[1] * per:(key[1] + 1) * per, key[2] * per:(key[2] + 1) * per] = s3
    print("carved: %d tiles, %.1f s" % (len(fields), time.time() - t0))
    kp, kv = [], []
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        kp.append(cv["p"])
        kv.append(np.full(len(cv["p"]), tn["k"]))
    for cav in CAVERNS:
        kp.append(np.array([cav["c"]]))
        kv.append(np.array([cav["k"]]))
    for sh in SHAFTS:
        kp.append(np.array([[sh["x"], (sh["y0"] + sh["y1"]) * 0.5, sh["z"]]]))
        kv.append(np.array([sh["k"]]))
    kp, kv = np.vstack(kp), np.concatenate(kv)

    # (and the neighbours of what's carved: the marching cubes' last row can fall in one)
    tiles, floors, meshes = {}, [], {}
    with mp.Pool(cores, init_finish, (kp, kv) + lines_and_growth(curves)) as pool:
        for key, qd, fl, lods in pool.imap_unordered(finish, ((k, lo + np.array(k) * TM, padded(fields, k)) for k in sorted(fields)), chunksize=1):
            tiles[key] = qd
            floors.append(fl)
            meshes[key] = lods
    del fields
    # THE SECTIONS: the tiles with any open in them
    keys = sorted(k for k in tiles if tiles[k].max() > 128)
    slots = np.full(dims, -1, np.int32)
    store = np.zeros((len(keys), TILE, TILE, TILE), np.uint8)
    for si, k in enumerate(keys):
        slots[k] = si
        store[si] = tiles[k]
    smp = Field(lo, slots, store)
    floors = np.vstack(floors)
    col = floors[:, 0].astype(np.int64) * nz + floors[:, 1].astype(np.int64)
    order = np.lexsort((floors[:, 2], col))
    col, fy = col[order], floors[order, 2].astype(np.float32)
    idx0 = np.concatenate([[0], np.cumsum(np.bincount(col, minlength=nx * nz))]).astype(np.int32)
    print("finished: %d sections, %d floors, %.1f s" % (len(keys), len(fy), time.time() - t0))

    def floor_at(x, z, y_guess):
        return floor_near(idx0, fy, nz, lo, x, z, y_guess)

    # --- THE BETA'S GRAPH -------------------------------------------------------------------------------------------
    verts, vid = [], {}
    nodes = []

    def vertex(name, p):
        if name not in vid:
            vid[name] = len(verts)
            verts.append({"p": [round(float(c), 2) for c in p], "n": -1, "name": name})
        return vid[name]

    def wall_profile(axis, right):
        """Distance from axis to the rock round the section (the plane of right and up), PROF_N angles: th 0 straight
        down, +90 right, 180 the crown (TunnelNav's own angle). March the distance field."""
        n = len(axis)
        th = -math.pi + np.arange(PROF_N) * (2 * math.pi / PROF_N)
        dirs = right[:, None, :] * np.sin(th)[None, :, None] - np.array([0, 1.0, 0])[None, None, :] * np.cos(th)[None, :, None]
        o = np.repeat(axis[:, None, :], PROF_N, axis=1).reshape(-1, 3)
        dv = dirs.reshape(-1, 3)
        t = np.zeros(len(o))
        done = np.zeros(len(o), bool)
        for _ in range(120):
            d = smp(o + dv * t[:, None])
            done |= d < 0.0
            t = np.where(done, t, np.minimum(t + np.maximum(d * 0.9, 1.0), 900.0))
        return t.reshape(n, PROF_N)

    edges = []
    off = []

    def add_edge(a, b, pts_xyz, cave=False, size_hint=None):
        """A bore edge along floor points: its axis, radius, wall profile."""
        P = np.array(pts_xyz, dtype=np.float64)
        floors = []
        for p in P:
            f = floor_at(p[0], p[2], p[1])
            if f is None or abs(f - p[1]) > 12.0:
                off.append("%s-%s at %s: %s" % (verts[a]["name"], verts[b]["name"], p.round(), "no floor" if f is None else "floor %.0f m off" % (f - p[1])))
            floors.append(p[1] if f is None else f)
        P[:, 1] = floors
        sd = np.diff(P, axis=0)
        sd = np.vstack([sd, sd[-1:]])
        right = np.stack([-sd[:, 2], np.zeros(len(sd)), sd[:, 0]], axis=1)
        right /= np.maximum(np.linalg.norm(right, axis=1, keepdims=True), 1e-9)
        # the crown over each floor point, then the axis a share of the way up
        up_t = np.zeros(len(P))
        o = P + [0, 6.0, 0]
        stop = np.zeros(len(P), bool)
        for _ in range(160):
            d = smp(o + [0, 1, 0] * up_t[:, None])
            stop |= d < 0.0
            up_t = np.where(stop, up_t, np.minimum(up_t + np.maximum(d * 0.9, 1.0), 900.0))
        hgt = up_t + 6.0
        rr = np.clip(0.42 * hgt / AXIS_K, 10.0, 600.0)
        axis = P + np.stack([np.zeros(len(P)), AXIS_K * rr, np.zeros(len(P))], axis=1)
        prof = wall_profile(axis, right)
        half_w = np.minimum(prof[:, PROF_N // 4], prof[:, 3 * PROF_N // 4])  # (th -90, +90: the sides at the axis)
        rmin = float(half_w.min())
        if rmin < 24.0:
            k = int(np.argmin(half_w))
            print("  (edge %s-%s narrowest %.1f m at %s, height %.0f)" % (verts[a]["name"], verts[b]["name"], rmin, P[k].round(), hgt[k]))
        size = size_hint or ("n" if rmin < 24.0 else ("w" if rmin >= 60.0 else "m"))
        # OPEN points: in a cavern, or where another way opens off (the rock past twice as far, at some angle over the floor, as it is round
        # most of this way): nothing there to crawl on, a crawler comes down to the floor before it (TunnelNav "open")
        wall = [j for j in range(PROF_N) if abs(-math.pi + j * 2 * math.pi / PROF_N) > 1.1]
        own = np.median(prof[:, wall], axis=0)
        opn = np.array([int(cave or (pf[wall] > 1.7 * own + 12.0).any()) for pf in prof])
        edges.append({"a": a, "b": b, "t": "bore", "size": size, "open": opn.tolist(), "rmin": round(rmin, 2), "rmax": round(float(half_w.max()), 2),
                      "pts": [[round(float(c), 2) for c in p] for p in P], "rad": [round(float(r), 2) for r in rr],
                      "walls": [round(float(x), 1) for x in prof.ravel()]})
        verts[a]["p"] = [round(float(c), 2) for c in P[0]]
        verts[b]["p"] = [round(float(c), 2) for c in P[-1]]
        return len(edges) - 1

    def resample(pts, step=18.0):
        pts = np.asarray(pts, dtype=np.float64)
        seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
        arc = np.concatenate([[0.0], np.cumsum(seg)])
        n = max(2, int(math.ceil(arc[-1] / step)) + 1)
        s = np.linspace(0, arc[-1], n)
        return np.stack([np.interp(s, arc, pts[:, i]) for i in range(3)], axis=1)

    gate_edges = {}
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        cuts = [(0, tn["a"])] + [(cv["ci"][i], nm) for i, nm in tn.get("splits", [])] + [(len(cv["p"]) - 1, tn["b"])]
        for gi, g in enumerate(cv["gates"]):  # (a short edge across each sealer: shut till it's shot open, the rest of the way isn't)
            for sg, d in (("a", -26.0), ("b", 26.0)):
                cuts.append((int(np.searchsorted(cv["s"], g["s"] + d)), "%s_g%d%s" % (tn["name"], gi, sg)))
        cuts.sort()
        line = cv["p"] + cv["r"] * lane_at(cv, cv["s"])[:, None]
        line[:, 1] += ridge_at(cv, cv["s"])
        for (i0, na), (i1, nb) in zip(cuts, cuts[1:]):
            a = vertex(na, cv["p"][i0])
            b = vertex(nb, cv["p"][i1])
            e = add_edge(a, b, resample(line[i0:i1 + 1], 14.0))
            if na.endswith("a") and "_g" in na and nb == na[:-1] + "b":
                gate_edges[na[:-1]] = e
    for cav in CAVERNS:
        hub = cav.get("hub", cav["c"])
        hv = vertex(cav["v"], hub)
        for pn, pp in cav["ports"].items():
            pv = vertex(pn, pp)
            add_edge(pv, hv, resample([pp, hub]), cave=True)
    spawns = []
    for sh in SHAFTS:
        top, bot = vid[sh["top"]], vid[sh["bottom"]]
        ni = len(nodes)
        tp, bp = np.array(verts[top]["p"]), np.array(verts[bot]["p"])
        nodes.append({"id": sh["name"], "kind": "chimney", "ports": [top, bot],
                      "well": [sh["x"], sh["z"], sh["r"], round(float(bp[1]), 2), round(float(tp[1]), 2)]})
        verts[top]["n"] = ni
        verts[bot]["n"] = ni
        out = np.array([sh["wall"][0], 0.0, sh["wall"][1]])
        out /= np.linalg.norm(out)
        ys = np.arange(tp[1] - 6.0, bp[1] + 4.0, -14.0)
        o = np.array([[sh["x"], y, sh["z"]] for y in ys])
        t = np.zeros(len(ys))
        for _ in range(120):  # (out to the rock, at each height)
            d = smp(o + out * t[:, None])
            t = np.where(d < 0.0, t, t + np.maximum(d * 0.8, 0.5))
        if t.max() > 1.6 * sh["r"]:
            print("  (%s: no wall to climb at %.0f m up)" % (sh["name"], ys[int(np.argmax(t))] - bp[1]))
        t = np.minimum(t, 1.6 * sh["r"]) - 2.0
        wall = [(o[q] + out * t[q]).tolist() for q in range(len(ys))]
        def ground(q, y0):  # (the floor under q, from y0 down)
            for y in np.arange(y0, y0 - 40.0, -0.5):
                if smp(np.array([[q[0], y, q[2]]]))[0] < 0.0:
                    return [float(q[0]), float(y) + 0.5, float(q[2])]
            return [float(q[0]), y0 - 12.0, float(q[2])]
        lip = ground(np.array(wall[0]) + out * 5.0, float(tp[1]) + 12.0)  # (clear of the rim's round, of the wall's round foot)
        foot = ground(np.array(wall[-1]) - out * 8.0, float(bp[1]) + 12.0)
        pts = [tp.tolist(), lip] + wall + [foot, bp.tolist()]
        edges.append({"a": top, "b": bot, "t": "climb", "node": ni, "size": "m", "rmin": float(sh["r"]), "rmax": float(sh["r"]),
                      "pts": [[round(float(c), 2) for c in p] for p in pts], "modes": [0] + [1] * (len(pts) - 3) + [0, 0]})
        spawns.append({"kind": "shaft_top", "v": top, "p": [round(float(c), 2) for c in tp], "dir": [0, -1, 0], "node": ni})
        spawns.append({"kind": "shaft_bottom", "v": bot, "p": [round(float(c), 2) for c in bp], "dir": [0, 1, 0], "node": ni})
    for cav in CAVERNS:
        if cav.get("den"):  # (a den: they pour out of its middle)
            v = vid[cav["v"]]
            spawns.append({"kind": "den", "v": v, "p": verts[v]["p"], "dir": [0, 0, 1], "node": -1})
    for tn in TUNNELS:
        if tn.get("dead_end"):
            v = vid[tn["b"]]
            cv = curves[tn["name"]]
            dvec = -cv["t"][-1]
            spawns.append({"kind": "mouth", "v": v, "p": verts[v]["p"], "dir": [round(float(c), 3) for c in dvec], "node": -1})
    for e in edges:
        pts = np.array(e["pts"])
        e["len"] = round(float(np.linalg.norm(np.diff(pts, axis=0), axis=1).sum()), 2)
    graph = {"axis_k": AXIS_K, "walls_n": PROF_N, "verts": [{"p": v["p"], "n": v["n"]} for v in verts], "edges": edges,
             "nodes": nodes, "spawns": spawns, "names": {v["name"]: i for i, v in enumerate(verts)}}
    for o in off:
        print("  (edge point %s)" % o)
    print("graph: %d vertices, %d edges, %.1f s" % (len(verts), len(edges), time.time() - t0))

    # --- THE GATES, THE DEFENCES, THE SUPERIOR, THE BURROWS ----------------------------------------------------------------
    PF = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_factory_props.json"), encoding="utf8"))
    HULLS = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_factory_props_hull.json"), encoding="utf8"))

    def place(name, at, yaw, k, sc=1.0):
        """A prop's place (the trunk's: tools/gen_hive_trunk.py place), sc times its size."""
        c, s = math.cos(yaw) * sc, math.sin(yaw) * sc
        return {"m": name, "k": k, "x": [round(c, 4), 0.0, round(s, 4)], "y": [0.0, round(sc, 4), 0.0], "z": [round(-s, 4), 0.0, round(c, 4)],
                "o": [round(float(v), 2) for v in at]}

    props, gates, caps, defences, solids = [], [], [], [], []
    for tn in TUNNELS:
        cv = curves[tn["name"]]
        for gi, g in enumerate(cv["gates"]):
            i = int(np.searchsorted(cv["s"], g["s"]))
            p, tt = cv["p"][i], cv["t"][i] * [1, 0, 1]
            tt = tt / np.linalg.norm(tt)
            sc = max(2.35 * g["W"] / PF["sealer"]["w"], 1.3 * g["H"] / PF["sealer"]["h"])
            back = (PF["sealer"]["d"] * 0.5 - 8.0) * sc
            at = p + tt * back - [0, 42.0 * sc, 0]  # (sunk: its opening comes down near the floor)
            yaw = math.atan2(tt[0], -tt[2])
            sec_p = [float(p[0]), float(p[1] + 0.4 * g["H"]), float(p[2])]
            caps.append({"p": [round(v, 2) for v in sec_p], "n": [round(float(-tt[0]), 4), 0.0, round(float(-tt[2]), 4)], "r": round(1.35 * max(g["W"], g["H"] * 0.6), 1), "gate": len(gates)})
            gates.append({"closed": place("sealer", at, yaw, tn["k"], sc), "open": place("sealer_open", at, yaw, tn["k"], sc), "hp": g["hp"],
                          "edge": gate_edges["%s_g%d" % (tn["name"], gi)], "at": sec_p})
        for d in cv["defs"]:
            i = int(np.searchsorted(cv["s"], d["s"]))
            q = cv["p"][i] + cv["r"][i] * d["lat"]
            fy_ = floor_at(q[0], q[2], q[1] + float(ridge_at(cv, d["s"])))
            if fy_ is None or abs(fy_ - q[1]) > 40.0:
                continue
            mesh = "turret" if d["kind"] == "turret" else "pustules"
            pl = place(mesh, (q[0], fy_, q[2]), d["turn"], tn["k"])
            for part in HULLS[mesh]:
                solids.append({"c": [round(pl["o"][0] + part["c"][0] * pl["x"][0] + part["c"][1] * pl["z"][0], 2), round(pl["o"][2] + part["c"][0] * pl["x"][2] + part["c"][1] * pl["z"][2], 2)],
                               "r": part["r"], "y0": round(pl["o"][1] + part["y0"], 1), "y1": round(pl["o"][1] + part["y1"], 1), "prop": len(props)})
            defences.append({"kind": d["kind"], "p": pl["o"], "prop": len(props), "h": PF[mesh]["h"]})
            props.append(pl)
    print("%d sealers, %d turrets, %d pustules, %d burrow mouths (%s); %d obstacles" % (len(gates), sum(d["kind"] == "turret" for d in defences),
          sum(d["kind"] == "pustule" for d in defences), len(HOLES), ", ".join("%s %d" % (z, sum(h["size"] == z for h in HOLES)) for z in "sml"), sum(len(cv["obs"]) for cv in curves.values())))

    # --- THE TSFs' NAVMESH: the floors with room for a machine, as quads ------------------------------------------
    st = int(NAV_CELL / VS)
    cols = {}
    for ix in range(0, nx, st):
        for iz in range(0, nz, st):
            c = ix * nz + iz
            ys = fy[idx0[c]:idx0[c + 1]]
            if len(ys):
                cols[(ix // st, iz // st)] = ys
    cand = []
    for (cx, cz), ys in cols.items():
        x = lo[0] + (cx * st + 0.5) * VS
        z = lo[2] + (cz * st + 0.5) * VS
        for y in ys:
            cand.append((cx, cz, x, float(y), z))
    cand = np.array(cand)
    body = np.stack([cand[:, 2], cand[:, 3] + NAV_BODY, cand[:, 4]], axis=1)
    clear = smp(body) >= NAV_CLEAR
    if defences:  # (round the turrets and the pustules)
        dt_ = cKDTree(np.array([d["p"] for d in defences]))
        clear &= dt_.query(cand[:, [2, 3, 4]])[0] > 30.0
    walk = {}
    nav_v = []
    for row, ok in zip(cand, clear):
        if ok:
            walk.setdefault((int(row[0]), int(row[1])), []).append((float(row[3]), len(nav_v)))
            nav_v.append([round(float(row[2]), 2), round(float(row[3]), 2), round(float(row[4]), 2)])
    step_max = NAV_CELL * 0.75  # (37 degrees)

    def match(key, y):
        best = None
        for yy, vi in walk.get(key, []):
            if abs(yy - y) <= step_max and (best is None or abs(yy - y) < abs(best[0] - y)):
                best = (yy, vi)
        return best

    polys = []
    for (cx, cz), lst in walk.items():
        for y, va in lst:
            b = match((cx + 1, cz), y)
            c = match((cx + 1, cz + 1), y)
            d = match((cx, cz + 1), y)
            if b and c and d and abs(c[0] - y) <= step_max * 1.4 and abs(b[0] - d[0]) <= step_max * 1.4:
                polys.append([va, b[1], c[1], d[1]])
            else:  # (three of the four: the triangle, so a gap running slantwise across the cells stays joined)
                q4 = [(y, va), b, c, d]
                have = [q for q in q4 if q]
                if len(have) == 3 and max(q[0] for q in have) - min(q[0] for q in have) <= step_max * 1.4:
                    polys.append([q[1] for q in have])
  # (x0 z0, x1 z0, x1 z1, x0 z1: the trunk's handedness)
    # keep the one big connected floor (and anything else big): crumbs in corners are dropped
    # (joined only where two quads share an edge: that's all the navigation server joins)
    par = list(range(len(polys)))

    def find(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    by_edge = {}
    for pi, pl in enumerate(polys):
        for k in range(len(pl)):
            e = (min(pl[k], pl[(k + 1) % len(pl)]), max(pl[k], pl[(k + 1) % len(pl)]))
            if e in by_edge:
                ra, rb = find(pi), find(by_edge[e])
                if ra != rb:
                    par[ra] = rb
            else:
                by_edge[e] = pi
    sizes = {}
    for pi in range(len(polys)):
        r = find(pi)
        sizes[r] = sizes.get(r, 0) + 1
    keep = {r for r, n in sizes.items() if n >= 60}
    polys = [pl for pi, pl in enumerate(polys) if find(pi) in keep]
    used = sorted({k for pl in polys for k in pl})
    remap = {k: i for i, k in enumerate(used)}
    nav_v = [nav_v[k] for k in used]
    polys = [[remap[k] for k in pl] for pl in polys]
    # (its corners eased off the rock, so a machine that keeps to it isn't scraping along)
    V = np.array(nav_v)
    home = V.copy()
    for _it in range(5):
        hs = [np.array([0.0, h, 0.0]) for h in (8.0, 10.0, 15.0)]
        D = np.stack([smp(V + h) for h in hs])
        d = D.min(axis=0)
        i = np.where(d < 7.0)[0]
        if len(i) == 0:
            break
        P = V[i] + np.stack(hs)[D[:, i].argmin(axis=0)]
        gx = smp(P + [3.0, 0, 0]) - smp(P - [3.0, 0, 0])
        gz = smp(P + [0, 0, 3.0]) - smp(P - [0, 0, 3.0])
        gl = np.maximum(np.hypot(gx, gz), 1e-6)
        V[i, 0] += gx / gl * (7.0 - d[i])
        V[i, 2] += gz / gl * (7.0 - d[i])
        off = V - home
        ol = np.maximum(np.hypot(off[:, 0], off[:, 2]), 1e-6)
        V = home + off * np.minimum(1.0, 0.45 * NAV_CELL / ol)[:, None]  # (never so far that a cell folds over)
    nav_v = [[round(float(q), 2) for q in v] for v in V]
    print("navmesh: %d vertices, %d quads in %d pieces (largest %d), %.1f s" % (len(nav_v), len(polys), len(keep), max(sizes.values()), time.time() - t0))

    if max(sizes.values()) < 0.97 * len(polys):
        json.dump({"nav": {"sections": [{"verts": nav_v, "polys": polys}]}}, wopen(os.path.join(ROOT, "recordings", "hive_nav_broken.json"), "w"))
        if os.path.basename(OUT_LAYOUT) == "hive_voxel_layout.json":  # (other levels build on this file: tools/gen_hive_spire.py)
            sys.exit("THE NAVMESH IS IN PIECES: nothing written")
        print("  THE NAVMESH IS IN PIECES")

    # --- WHAT SEES WHAT ---------------------------------------------------------------------------------------------
    rng = np.random.default_rng(SEED)
    mids, srcs, tgts = [], [], []
    for si, k in enumerate(keys):
        tl = lo + np.array(k) * TM
        op = np.argwhere(tiles[k] > 128 + int(4.0 / Q))
        if len(op) == 0:
            op = np.argwhere(tiles[k] > 128)
        src = tl + (op[rng.integers(0, len(op), 160)] + 0.5) * VS
        me = meshes[k][0]
        tg = src[:60]
        if me is not None:
            pick = rng.integers(0, len(me[2]), 160)
            tg = np.vstack([tg, me[0] + me[2][pick] + me[3][pick] * 6.0])
        mids.append(tl + TM * 0.5)
        srcs.append(src)
        tgts.append(tg)
    tmp = os.path.join(tempfile.gettempdir(), "hive_voxel_store_%d.npy" % os.getpid())
    np.save(tmp, store)
    raw_see = [{si} for si in range(len(keys))]
    with mp.Pool(cores, init_see, (lo, slots, tmp, srcs, tgts, mids)) as pool:
        for i, js in pool.imap_unordered(see, range(len(keys)), chunksize=1):
            for j in js:
                raw_see[i].add(j)
                raw_see[j].add(i)
    os.remove(tmp)
    # next door: through a shared face with open on both sides of it
    nextto = [set() for _ in keys]
    for si, k in enumerate(keys):
        for ax in range(3):
            o = list(k)
            o[ax] += 1
            if o[ax] < dims[ax] and slots[tuple(o)] >= 0:
                a = np.take(tiles[k], TILE - 1, axis=ax) > 128
                b = np.take(tiles[tuple(o)], 0, axis=ax) > 128
                if (a & b).any():
                    nextto[si].add(int(slots[tuple(o)]))
                    nextto[int(slots[tuple(o)])].add(si)
    # (what it and everything next door sees: nothing missed at an edge, nothing pops in as you cross)
    pvs = [sorted(set().union(*[raw_see[n] for n in nextto[si] | {si}])) for si in range(len(keys))]
    # (and what's round what it sees: a wall that runs a few metres into the next tile is too small for the rays to hit there, and left a hole)
    seen = [set(q) for q in pvs]
    for si in range(len(keys)):
        for j in pvs[si]:
            k = keys[j]
            for da in (-1, 0, 1):
                for db in (-1, 0, 1):
                    for dc in (-1, 0, 1):
                        o = (k[0] + da, k[1] + db, k[2] + dc)
                        if all(0 <= o[q] < dims[q] for q in range(3)) and slots[o] >= 0:
                            seen[si].add(int(slots[o]))
                            seen[int(slots[o])].add(si)
    pvs = [sorted(q) for q in seen]
    ring = [sorted(set().union(*[nextto[n] for n in nextto[si] | {si}]) - {si}) for si in range(len(keys))]
    print("sight: a section sees %.0f others (most %d) of %d, %.1f s" % (np.mean([len(x) for x in pvs]), max(len(x) for x in pvs), len(keys), time.time() - t0))

    # --- THE MESH, THE COLLISION -------------------------------------------------------------------------------------
    sec_of = {k: si for si, k in enumerate(keys)}
    chunks = [(sec_of[k], lod, c) for k in keys for lod, c in enumerate(meshes[k]) if c is not None]
    # (a wall's face just over the edge of a tile that's otherwise solid: drawn with the section next to it, or there's a hole in the wall)
    lost = 0
    for k in meshes:
        if k in sec_of:
            continue
        near = sorted((abs(a) + abs(b) + abs(c), (k[0] + a, k[1] + b, k[2] + c)) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1))
        host = next((q for _d, q in near if q in sec_of), None)
        me = meshes[k][0]
        if me is not None:  # (the one it faces, if there is)
            q = tuple(int(x) for x in np.floor((np.asarray(me[0]) + me[2].mean(axis=0) + me[3].mean(axis=0) * 24.0 - lo) / TM))
            host = q if q in sec_of else host
        for lod, c in enumerate(meshes[k]):
            if c is not None and host is not None:
                chunks.append((sec_of[host], lod, c))
            elif c is not None:
                lost += 1
    if lost:
        print("  (%d pieces of mesh with no section by them: left out)" % lost)
    tris = [sum(len(c[5]) // 3 for _, l, c in chunks if l == lod) for lod in range(3)]
    tris0, tris1 = tris[0], tris[1]
    write_mesh(OUT_MESH, chunks)
    print("mesh: %s tris the LODs, %.1f MB, %.1f s" % (tris, os.path.getsize(OUT_MESH) / 1e6, time.time() - t0))
    stored, total = write_sdf(OUT_SDF, tiles, dims, S, lo)
    write_floors(OUT_FLOORS, idx0, fy, lo, nx, nz)
    print("collision: %d of %d bricks stored (%.1f MB), floors %.1f MB" % (stored, total, os.path.getsize(OUT_SDF) / 1e6, os.path.getsize(OUT_FLOORS) / 1e6))

    def section_of(p):
        k = tuple(int(x) for x in np.floor((np.array(p, float) - lo) / TM))
        return sec_of.get(k, -1)

    # --- THE POINTS, THE LAYOUT -----------------------------------------------------------------------------------------
    wps = {}
    for nm, ((x, z), yaw) in POINTS.items():
        # (in a tunnel: onto its lane, away from what stands in the way)
        near_c = min(((float(np.hypot(curves[tn["name"]]["p"][:, 0] - x, curves[tn["name"]]["p"][:, 2] - z).min()), tn["name"]) for tn in TUNNELS))
        in_cav = any(math.hypot((x - c_["c"][0]) / c_["rx"], (z - c_["c"][2]) / c_["rz"]) < 1.0 for c_ in CAVERNS)
        if near_c[0] < 60.0 and not in_cav:
            cv = curves[near_c[1]]
            s0 = float(cv["s"][int(np.argmin(np.hypot(cv["p"][:, 0] - x, cv["p"][:, 2] - z)))])
            for d in [v * sg for v in range(0, 200, 6) for sg in (1, -1)]:
                s1 = s0 + d
                if 0.0 < s1 < cv["s"][-1] and min([abs(s1 - o["s"]) - o["T"] - (26.0 if o["t"] != "hump" else 60.0) - (42.0 if o["t"] in ("pillars", "fangs") else 0.0) for o in cv["obs"]] + [abs(s1 - g["s"]) - 70.0 for g in cv["gates"]] + [1e9]) > 0.0:
                    i = int(np.searchsorted(cv["s"], s1))
                    q = cv["p"][i] + cv["r"][i] * float(lane_at(cv, s1))
                    x, z = round(float(q[0]), 1), round(float(q[2]), 1)
                    break
        f = floor_at(x, z, 0.0 if nm == "vox_start" else -1e9)
        # (the floor nearest the curves' own there: the level the point is meant on)
        best = None
        for tn in TUNNELS:
            cv = curves[tn["name"]]
            dd = np.hypot(cv["p"][:, 0] - x, cv["p"][:, 2] - z)
            i = int(np.argmin(dd))
            if best is None or dd[i] < best[0]:
                best = (dd[i], cv["p"][i, 1])
        for cav in CAVERNS:
            dd = math.hypot(cav["c"][0] - x, cav["c"][2] - z)
            if dd < max(cav["rx"], cav["rz"]) and (best is None or dd < best[0]):
                best = (dd, cav["c"][1])
        f = floor_at(x, z, best[1])
        wps[nm] = {"x": float(x), "z": float(z), "y": round(float(f if f is not None else best[1]), 2), "yaw": yaw, "role": "tunnel"}
    json.dump({"_doc": "Generated by tools/gen_hive_voxel.py: the voxel tunnels' named points.", "waypoints": wps},
              wopen(OUT_POINTS, "w", encoding="utf8"), indent=1)
    layout = {
        "_doc": "Generated by tools/gen_hive_voxel.py: THE HIVE'S TUNNELS FROM VOXELS. Drawn and collided by scripts/voxel_tunnels.gd "
                "(mesh, sdf, floors: the .bin files); the BETA's graph (with each point's wall profile, 'walls') for scripts/tunnel_nav.gd; "
                "the TSFs' navmesh for scripts/tunnel_navmesh.gd.",
        "voxel": {"mesh": "res://data/zones/hive_voxel_mesh.bin", "sdf": "res://data/zones/hive_voxel_sdf.bin",
                  "floors": "res://data/zones/hive_voxel_floors.bin", "tile": TM, "lo": [float(x) for x in lo],
                  "tiles": [list(k) for k in keys]},  # (section i: the tile tiles[i], its corner lo + tile x it)
        "sections": [{"name": "%d,%d,%d" % k} for k in keys], "pvs": pvs, "sec_next": ring,
        "look": {"material": "voxel", "lod_end": list(LOD_END), "fog": 0.0011, "lamp_range": 1300.0, "lamp_energy": 50.0,
                 "lamp_angle": 40.0, "fill_range": 90.0, "fill_energy": 1.2, "ambient": 0.03, "prop_lod0": 170.0},
        "lights": [{"p": list(l["p"]), "range": l["range"], "k": l["k"], "kind": l["kind"], "sec": section_of(l["p"])} for l in LIGHTS],
        "graph": graph,
        "solid_rounds": True, "props_kits": ["res://assets/hive/trunk/hive_factory_props.glb"],
        "props": [dict(pl, sec=section_of(np.array(pl["o"]) + [0, 12.0, 0])) for pl in props], "solids": solids, "caps": caps,
        "gates": [dict({k_: v_ for k_, v_ in g.items() if k_ != "at"}, sec=section_of(g["at"])) for g in gates],
        "defences": [dict(d, sec=section_of(np.array(d["p"]) + [0, 12.0, 0])) for d in defences],
        "superior": {"p": [float(v) for v in SUPERIOR["p"]], "r": SUPERIOR["r"], "h": SUPERIOR["h"], "scale": SUPERIOR["scale"], "sec": -1},
        "holes": [{"p": [round(float(v), 1) for v in h["p"]], "q": [round(float(v), 1) for v in h["a"] + (h["b"] - h["a"]) * 0.86], "th": round(h["th"], 3), "size": h["size"],
                   "r": h["r"], "side": 1.0 if h["th"] >= 0 else -1.0, "floor": round(float(h["p"][1]), 1), "cav": bool(h.get("cav"))} for h in HOLES],
        "lead_to": [wps["vox_core"]["x"], wps["vox_core"]["y"], wps["vox_core"]["z"]],  # (--tunnel-lead's far point: the core)
        "nav": {"sections": [{"name": "voxel", "verts": nav_v, "polys": polys}]},
        "stats": {"tris_lod0": tris0, "tris_lod1": tris1, "nav_quads": len(polys), "graph_edges": len(edges), "tiles": len(keys), "vs": VS},
    }
    json.dump(layout, wopen(OUT_LAYOUT, "w", encoding="utf8"), separators=(",", ":"))
    print("layout %.1f MB, all done in %.1f s" % (os.path.getsize(OUT_LAYOUT) / 1e6, time.time() - t0))
    if "--preview" in sys.argv:
        preview(tiles, dims, lo, graph, nav_v, polys)


def preview(tiles, dims, lo, graph, nav_v, polys):
    from PIL import Image, ImageDraw
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    top = np.zeros((dims[0] * TILE, dims[2] * TILE), bool)
    depth = np.full(top.shape, -1)
    side = np.zeros((dims[2] * TILE, dims[1] * TILE), bool)  # z, y
    for (tx, ty, tz), qd in tiles.items():
        o = qd > 128
        sl = np.s_[tx * TILE:(tx + 1) * TILE, tz * TILE:(tz + 1) * TILE]
        top[sl] |= o.any(axis=1)
        depth[sl] = np.maximum(depth[sl], np.where(o, np.arange(TILE)[None, :, None] + ty * TILE, -1).max(axis=1))
        side[tz * TILE:(tz + 1) * TILE, ty * TILE:(ty + 1) * TILE] |= np.transpose(o.any(axis=0))
    img = np.zeros(top.shape + (3,), np.uint8)
    lvl = np.clip((depth - depth[top].min()) / max(1, depth[top].max() - depth[top].min()), 0, 1)
    img[..., 0] = np.where(top, 60 + 160 * lvl, 12)
    img[..., 1] = np.where(top, 60 + 120 * lvl, 12)
    img[..., 2] = np.where(top, 70 + 90 * lvl, 14)
    im = Image.fromarray(np.transpose(img, (1, 0, 2))).resize(top.shape, Image.NEAREST)
    dr = ImageDraw.Draw(im)

    def px(p):
        return ((p[0] - lo[0]) / VS, (p[2] - lo[2]) / VS)
    for pl in polys[::3]:
        a = px(nav_v[pl[0]])
        dr.point(a, fill=(60, 140, 220))
    for e in graph["edges"]:
        pts = [px(p) for p in e["pts"]]
        dr.line(pts, fill=(255, 90, 60) if e["t"] == "bore" else (255, 230, 60), width=3)
    for v in graph["verts"]:
        x, y = px(v["p"])
        dr.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(255, 255, 255))
    im.save(os.path.join(PREVIEW_DIR, "voxel_top.png"))
    im2 = Image.fromarray(np.where(np.transpose(side)[::-1], 200, 15).astype(np.uint8)).resize(side.shape, Image.NEAREST)
    im2.save(os.path.join(PREVIEW_DIR, "voxel_side.png"))
    print("preview: %s" % PREVIEW_DIR)


if __name__ == "__main__":
    main()
