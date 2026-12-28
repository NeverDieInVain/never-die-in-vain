"""The BEACHHEAD trailer, round 3: the VN cut (the Developer 2026-11-07: "use single frame shots from the game and recreate the
scene ... with more VN style static shots"; "lots of close shots of TSFs firing, close shots of Beta being shot up, etc,
cockpit shots of the pilots as they fight"; "the dialogue dips the music out ... keep the music loud").

Stills (assets/cutscenes/trailer/stills, from tools/cutscene/gen_trailer_stills.py) and the GPT cockpit faces
(assets/cutscenes/trailer/faces), each held a moment with a slow push or pan, shaken on the hits, cut on the music;
speed lines and impact frames on the big blows; the lines in the VN dialogue box; split eye-strips on the reactions.
A studio piece (no 3D world): it opens at once and records fast. The sound is mixed outside the game
(tools/cutscene/mix_trailer.py: the music loud, the voices on top).

Writes data/cutscenes/trailer_vn.json.    python tools/cutscene/gen_trailer_vn.py
"""
import json
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCRIPT = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script.json"), encoding="utf8"))
LENS = json.load(open(os.path.join(ROOT, "assets/cutscenes/trailer/vo2/lengths.json"), encoding="utf8"))
OUT = os.path.join(ROOT, "data/cutscenes/trailer_vn.json")
ST = "res://assets/cutscenes/trailer/stills/"
FA = "res://assets/cutscenes/trailer/faces/"
LENGTH = 172.0
events = []


def ev(t, do, **kw):
    e = {"t": round(t, 3), "do": do}
    e.update(kw)
    events.append(e)
    return e


def still(t0, t1, img, z0=1.0, z1=1.07, c0=(0.5, 0.5), c1=None, shake=0.0, fade=0.0):
    """A still held t0..t1, pushing in from z0 to z1 (centre c0 -> c1, 0..1 of the image)."""
    c1 = c1 or c0
    return ev(t0, "cg", dur=round(t1 - t0, 3), image=ST + img + ".png", **{"from": [z0, c0[0], c0[1]]}, to=[z1, c1[0], c1[1]],
              shake=shake, fade=fade, ease="linear")


def face(t0, t1, who, mood="combat", z0=1.12, z1=1.22, c=(0.5, 0.38), shake=0.0, fade=0.0):
    return ev(t0, "cg", dur=round(t1 - t0, 3), image=FA + f"{who}_{mood}.png", **{"from": [z0, c[0], c[1]]}, to=[z1, c[0], c[1] - 0.01],
              shake=shake, fade=fade, ease="linear")


def strips(t0, t1, top, bottom, mood="combat"):
    """Two pilots' eyes, one strip above the other (the anime's split reaction)."""
    for i, who in enumerate([top, bottom]):
        ev(t0, "face", secs=round(t1 - t0, 3), image=FA + f"{who}_{mood}.png", rect=[0, 0.5 * i, 1, 0.5], feather=0.0, fade=0.05,
           fade_out=0.05, focus=[0.5, 0.3], zoom=[2.5, 2.65], who="", text="")


def hit(t, kind="impact", dur=0.2):
    ev(t, "fx", kind=kind, dur=dur, at=[0.5, 0.5])


ACCENT = {"kagari": "#ff7a7a", "tsukikage": "#9fb4ff", "hayabusa": "#ffad5c", "kurenai": "#c49cff", "shirasagi": "#b48cff",
          "kogarashi": "#ff8a50", "ibuki": "#e8b060", "shigure": "#60d0d8", "ace": "#9ccf4a", "a6_pilot": "#7fc8b8", "a10_pilot": "#c9a86a"}
PLATE = {"kagari": "KAGARI", "tsukikage": "TSUKIKAGE", "hayabusa": "HAYABUSA", "ace": "ACE", "kurenai": "CAPT. KURENAI",
         "shirasagi": "SHIRASAGI", "kogarashi": "KOGARASHI", "ibuki": "IBUKI", "shigure": "SHIGURE", "a6_pilot": "WADATSUMI 2",
         "a10_pilot": "THUNDERBOLT 1"}
LINES = sorted(SCRIPT["lines"], key=lambda l: l["t"])
for i, ln in enumerate(LINES):
    secs = LENS[ln["id"]] + 0.6
    if i + 1 < len(LINES):
        secs = min(secs, LINES[i + 1]["t"] - ln["t"] - 0.1)
    if "who" in ln:
        ev(ln["t"], "say", who=PLATE[ln["who"]], text=ln["en"], secs=round(secs, 2), accent=ACCENT[ln["who"]], cps=60, size=30)
        ev(ln["t"] + 0.1, "voice", voice=f"res://assets/cutscenes/trailer/vo2/{ln['id']}.ogg", secs=round(secs, 2))
    else:
        ev(ln["t"], "voice", voice=f"res://audio/radio/{ln['radio']}.wav", secs=round(secs, 2))
ev(0.0, "music", file="res://assets/cutscenes/music/fighting_for_those_we_love.mp3", **{"from": 0.0}, dur=LENGTH, db=-1.0, fade_out=5.0, duck=2.0)
ev(0.0, "fx", kind="bars", dur=LENGTH, size=0.07)

# --- 0:00-1:05 THE FIGHT ON THE BEACH: close on machines firing and BETA being shot up, the pilots' faces between ---
ev(0.0, "fx", kind="fade", dur=3.0, ramp=3.0, out=True)
still(0, 6, "beach_wide", 1.0, 1.1)
ev(3.0, "card", text="1998\nTHE HIVE COAST", secs=4.0)
still(6, 9, "tank_face", 1.0, 1.12)
face(9, 11.2, "hayabusa", shake=3)
still(11.2, 14, "fire_hayabusa", 1.05, 1.15, (0.5, 0.45), shake=2)
still(14, 16.5, "fire_kagari", 1.0, 1.08, shake=2)
still(16.5, 19, "tanks_shot", 1.05, 1.18, shake=4)
still(19, 20, "shell_hit", 1.1, 1.2, shake=10)
hit(19.0, "flash", 0.25)
face(20, 22.5, "kogarashi", shake=4)
still(22.5, 25.5, "fire_kogarashi", 1.0, 1.1, (0.5, 0.4))
still(25.5, 28, "jump_fire", 1.0, 1.1, shake=2)
still(28, 31, "grappler_shot", 1.05, 1.15, shake=3)
face(31, 33, "shirasagi", shake=2)
still(33, 36, "fire_shirasagi", 1.0, 1.08)
still(36, 38.5, "destroyer", 1.0, 1.25, shake=3)
still(38.5, 41, "ships_fire", 1.0, 1.06, shake=5)
face(41, 43, "shigure", shake=3)
still(43, 46, "fire_pair", 1.0, 1.1, shake=2)
still(46, 47.5, "tanks_shot", 1.35, 1.45, (0.4, 0.55), shake=5)
face(47.5, 49.5, "ibuki", shake=3)
still(49.5, 52, "a10_fire", 1.0, 1.1, shake=3)
still(52, 55.5, "beach_wide", 1.4, 1.5, (0.65, 0.5), shake=2)
face(55.5, 58, "a6_pilot", shake=2)
still(58, 61, "a6_fire", 1.0, 1.1, shake=2)
still(61, 64, "tanks_shot", 1.2, 1.3, (0.6, 0.5), shake=3)
# --- 1:04-1:30 THE INTERLUDE: the night before (Kagari, Hayabusa, Tsukikage to Ace) -------------------------------------
still(64, 66, "aftermath", 1.0, 1.05, fade=1.0)
face(66, 73, "kagari", "flashback", 1.0, 1.12, (0.5, 0.35), fade=0.8)
still(73, 75, "quiet_line", 1.0, 1.06, fade=0.6)
face(75, 83, "hayabusa", "flashback", 1.0, 1.12, (0.4, 0.35), fade=0.8)
still(83, 84, "aftermath", 1.1, 1.14, fade=0.4)
face(84, 90, "tsukikage", "flashback", 1.0, 1.12, (0.5, 0.35), fade=0.8)
# --- 1:30-2:08 THE PRESENT: casualties, the Heavy Lasers behind their Forts, Kurenai, Ace --------------------------------
still(90, 93.5, "hl_charge", 1.0, 1.15, fade=0.3)
hit(93.4, "flash", 0.3)
still(93.5, 95.5, "beam_far", 1.0, 1.08, shake=6)
face(95.5, 98.4, "shirasagi", shake=6)
still(98.4, 100.5, "tsf_down", 1.0, 1.1, shake=3)
still(100.5, 102.5, "grappler_on_tsf", 1.05, 1.15, shake=6)
still(102.5, 104, "beam_hit", 1.0, 1.08, shake=8)
hit(102.9, "flash", 0.25)
face(104, 106.5, "a10_pilot", shake=5)
still(106.5, 109.5, "hl_wall", 1.0, 1.1, shake=2)
still(109.5, 112.1, "forts_low", 1.0, 1.08, shake=2)
face(112.1, 115.6, "kurenai", z0=1.1, z1=1.25)
still(115.6, 118, "fort_over_tsf", 1.0, 1.1, shake=2)
still(118, 120.4, "forts_low", 1.25, 1.35, (0.5, 0.35))
face(120.4, 123, "ace", "combat", 1.15, 1.3, (0.5, 0.36))
still(123, 125.8, "ace_head", 1.0, 1.15)
face(125.8, 129, "ace", "calm", 1.2, 1.45, (0.5, 0.33))
# --- 2:09-2:48 THE SWELL: Ace goes in ----------------------------------------------------------------------------------
B = [  # t0, t1, still, z0, z1, centre, shake
    (129.0, 130.5, "ace_launch", 1.0, 1.15, (0.5, 0.5), 8), (130.5, 132.0, "ace_noe", 1.05, 1.25, (0.5, 0.45), 6),
    (132.0, 133.0, "forts_low", 1.3, 1.4, (0.45, 0.4), 4), (133.0, 135.0, "ace_cut_leg", 1.0, 1.2, (0.4, 0.5), 8),
    (135.0, 136.5, "fort_tilts", 1.0, 1.12, (0.5, 0.45), 10), (136.5, 138.0, "ace_airbrake", 1.05, 1.2, (0.5, 0.5), 6),
    (138.0, 139.2, "ace_aim", 1.1, 1.25, (0.5, 0.45), 2), (139.2, 140.0, "cannon", 1.0, 1.15, (0.5, 0.5), 12),
    (140.0, 141.5, "hl_dies", 1.0, 1.15, (0.5, 0.45), 10),
    (144.2, 145.0, "cannon", 1.25, 1.35, (0.55, 0.45), 12), (145.0, 146.5, "hl2_dies", 1.0, 1.15, (0.5, 0.45), 10),
    (146.5, 148.0, "fort_stab", 1.0, 1.15, (0.5, 0.5), 8), (148.0, 149.2, "ace_dash", 1.05, 1.2, (0.5, 0.5), 6),
    (149.2, 150.5, "ace_cut_grappler", 1.0, 1.18, (0.5, 0.5), 10), (150.5, 152.0, "ace_fire_down", 1.0, 1.12, (0.5, 0.5), 5),
    (152.0, 154.0, "wing_watch", 1.0, 1.1, (0.5, 0.5), 3), (154.0, 156.0, "wing_hold", 1.0, 1.1, (0.5, 0.5), 4),
    (158.8, 160.0, "ace_noe", 1.3, 1.45, (0.5, 0.4), 6), (160.0, 161.0, "ace_cut_grappler", 1.3, 1.4, (0.45, 0.45), 10),
    (161.0, 164.5, "fort_falls", 1.0, 1.15, (0.5, 0.5), 6), (164.5, 168.5, "ace_end", 1.0, 1.12, (0.5, 0.45), 0),
]
for t0, t1, img, z0, z1, c, sh in B:
    still(t0, t1, img, z0, z1, c, shake=sh)
strips(141.5, 144.2, "kagari", "tsukikage")
strips(156.0, 158.8, "hayabusa", "kurenai")
hit(129.0, "flash", 0.3)
for t in [133.6, 139.3, 140.2, 144.3, 145.2, 149.6, 160.3]:
    hit(t, "impact", 0.18)
for t, d in [(129.0, 1.5), (130.5, 1.5), (136.5, 1.4), (148.0, 1.2), (158.8, 1.2)]:
    ev(t, "fx", kind="speedlines", dur=d, alpha=0.5, clear=0.28)
ev(161.0, "fx", kind="shake", dur=2.0, size=12)
# --- 2:47 THE END ---
ev(166.5, "fx", kind="fade", dur=LENGTH - 166.5, ramp=2.0)
ev(168.6, "card", text="NDIV\nA free, non-commercial Muv-Luv fan game. Not affiliated with or endorsed by the rights holders.", secs=LENGTH - 168.6)

events.sort(key=lambda e: e["t"])
data = {"title": "BEACHHEAD - TRAILER (VN CUT)",
        "about": "The BEACHHEAD trailer, round 3: game stills and the pilots' faces cut VN-style to 'Fighting for Those we Love'. Generated by "
                 "tools/cutscene/gen_trailer_vn.py: edit there.",
        "zone": "hive_naval", "studio": True, "length": LENGTH, "fps": 30, "filter": "clean", "actors": [], "events": events,
        "camera": [{"t": 0, "at": [0, 10, 0], "look": [0, 10, -10]}]}
with open(OUT, "w", encoding="utf8", newline="\n") as f:
    json.dump(data, f, ensure_ascii=False, indent=1)
    f.write("\n")
print("wrote", OUT, len(events), "events")
