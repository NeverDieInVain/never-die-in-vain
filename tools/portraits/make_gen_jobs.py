"""GPT image jobs for the GENERATED pilots' portraits (scripts/pilot_gen.gd, data/pilot_pool.json "portraits").

Same pipeline and keys as make_jobs.py (green hair key, cyan iris key, light peach skin, flat magenta
background), so tools/portraits/process.py cuts them into the same layers and the game recolours hair,
eyes and skin per pilot. What changes is the FACE: each id is a distinct person (age, build, features,
scars, glasses...). Always references the Developer's style sheet (docs/ref/pilot_style_sheet.png) as the
authority, never a previous render (re-generations drift).

  python tools/portraits/make_gen_jobs.py neutral [ids...] > jobs.json    # the masters
  python tools/portraits/make_gen_jobs.py talk [ids...]    > jobs.json    # mouth-open frames (needs the masters)
  node tools/art_request.mjs jobs.json
  python tools/portraits/process.py g00 g01 ...                            # cut into assets/portraits/pilot/

To add more faces: append to FACES (keep ids stable; data/pilot_pool.json lists which exist).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from make_jobs import FRAME, KEYS, SHEET, STYLE, SUIT, TALK  # noqa: E402

# id: (body, chibi hair style index, subject sentence). Body f/m; hair style = Chibi.HAIR_STYLES
# (0 Short, 1 Long, 2 Ponytail, 3 Twin tails, 4 Bob) the chibi uses for the same pilot.
FACES = {
    "g00": ("f", 0, "an adult Japanese woman, early twenties, a boyish short undercut with a choppy fringe, a determined jaw, a small healed scar on one cheek, steady narrowed eyes"),
    "g01": ("f", 2, "a veteran woman pilot in her mid thirties, faint lines at the eye corners, long hair tied back in a low thick braid over one shoulder, stern tired eyes, a no-nonsense mouth"),
    "g02": ("f", 3, "a very young woman pilot, nineteen, a round friendly face with light freckles across the nose, hair in two high bunches, big bright hopeful eyes"),
    "g03": ("f", 4, "a woman in her late twenties with Southeast Asian features, a sharp straight-cut bob with a blunt fringe, cool unimpressed half-lidded eyes"),
    "g04": ("f", 0, "a grizzled woman pilot in her forties, very short cropped hair, a pale scar across the bridge of the nose, hard weathered face, crow's feet, a thin unsmiling mouth"),
    "g05": ("f", 1, "a woman in her early twenties with South Asian features, long straight hair with a side parting, thick expressive brows, an earnest serious look"),
    "g06": ("f", 4, "a woman in her twenties with messy shoulder-length layered hair, sleepy smug half-closed eyes, a small sticking plaster across the nose, a lopsided closed-mouth smirk"),
    "g07": ("f", 0, "a Black woman in her twenties, short tightly coiled natural hair, high cheekbones, a confident closed-mouth grin, bold brows"),
    "g08": ("f", 2, "a woman in her twenties wearing thin rectangular glasses, a neat high ponytail, an analytical focused look, a mole under one eye"),
    "g09": ("f", 4, "a small, nervous young woman of eighteen, a short bob held with a hair clip, very big anxious eyes, slightly raised worried brows"),
    "g10": ("f", 2, "a woman in her late twenties with Eastern European features, hair braided up into a crown with a tail behind, sharp cheekbones, cold pale stare"),
    "g11": ("f", 1, "a woman in her thirties wearing a black eyepatch over her left eye, long wavy hair, a wry knowing look, a thin scar running out from under the patch"),
    "g12": ("m", 0, "an adult Japanese man in his twenties, a buzz cut, a square jaw, a scar cutting through one eyebrow, intense flat stare"),
    "g13": ("m", 0, "a veteran man in his forties, crew cut, heavy brows, a short stubble beard, deep lines, a weary but immovable look"),
    "g14": ("m", 4, "a baby-faced young man of nineteen, a mop of soft curly hair, nervous wide eyes, a slight worried frown"),
    "g15": ("m", 1, "a man in his late twenties with Korean features, a swept-back undercut with long top hair falling to one side, a cocky closed-mouth smirk"),
    "g16": ("m", 0, "a Black man in his thirties, close-cropped hair, a neat goatee, calm heavy-lidded eyes, a composed steady face"),
    "g17": ("m", 2, "a studious man in his twenties wearing round glasses, longish hair tied in a small low ponytail, a thoughtful look"),
    "g18": ("m", 1, "a broad man in his twenties with Polynesian features, thick wavy shoulder-length hair, a wide nose, warm confident eyes"),
    "g19": ("m", 0, "an older pilot in his late forties, receding hairline with the hair slicked back, a thick moustache, deep lines, a gruff hard stare"),
    "g20": ("m", 0, "a young man in his early twenties with Western European features, freckles, short spiky hair, a cheeky closed-mouth grin"),
    "g21": ("m", 4, "a young man in his twenties with shaggy hair over his eyes, a bandage wrapped around his forehead, a hollow thousand-yard stare"),
    "g22": ("m", 1, "a man in his thirties with South Asian features, a neat full beard, side-parted hair to the jaw, calm dignified eyes"),
    "g23": ("m", 0, "a wild young man in his twenties with a short mohawk, a silver ring in one ear, intense manic eyes, a toothy closed grin"),
    # batch 2 (2026-10-08)
    "g24": ("f", 2, "a tall Japanese woman in her thirties, a severe low bun, thin rimless glasses, sharp intelligent eyes, a cool composed look"),
    "g25": ("f", 0, "a young woman of twenty with a pixie cut and a bandaged cheek, a stubborn pout, fierce narrowed eyes"),
    "g26": ("f", 1, "a woman in her twenties with Korean features, long straight hair with blunt bangs, a calm unreadable expression, a small beauty mark by the lip"),
    "g27": ("f", 4, "a Black woman in her thirties with a short bob of loose curls, a scar through her lower lip, a hard steady stare"),
    "g28": ("f", 3, "a cheerful young woman of nineteen with Western European features, freckles, two low pigtails, a wide closed-mouth smile"),
    "g29": ("f", 0, "a Japanese woman in her forties with grey-streaked short hair swept back, crow's feet, a veteran's tired half-smile"),
    "g30": ("m", 4, "a young Japanese man of eighteen with a neat bowl cut, a nervous swallow, big earnest eyes"),
    "g31": ("m", 1, "a man in his thirties with Eastern European features, shoulder-length hair tied loosely, a broken nose, a dry smirk"),
    "g32": ("m", 0, "a Japanese man in his twenties with a tidy side part and a thin face, a cigarette tucked behind one ear, a sardonic look"),
    "g33": ("m", 2, "a man in his twenties with Southeast Asian features, a topknot with shaved sides, a calm focused stare"),
    "g34": ("m", 0, "a heavyset Japanese man in his thirties with a buzzed head and a round friendly face, small eyes, a good-natured grin"),
    "g35": ("m", 4, "a pale young man in his twenties with messy dark-rimmed eyes, a long fringe, an eyebrow piercing, a moody frown"),
}

HAIR_NOTE = ("(the hair, and any beard, moustache or stubble, is part of the green hair key; the eyepatch, glasses, "
             "plasters, bandages and earrings keep their own normal colours, never green or cyan)")


def neutral(ids) -> list:
    out = []
    for gid in ids:
        body, _style, subj = FACES[gid]
        who = ("Subject: %s, a TSF pilot drawn by the same artist as the sheet, mouth closed. " % subj)
        if body == "f":
            who += "She "
        else:
            who += "He "
        out.append({"name": "portrait-%s" % gid, "size": "1024x1024",
                    "prompt": STYLE + who + SUIT + "An original character, not the sheet's pilot: a different face. " + HAIR_NOTE + ". " + KEYS + FRAME})
    return out


def talk(ids) -> list:
    found = {}
    for f in sorted(os.listdir("docs/gpt/images")):
        stem = f.rsplit("-", 1)[0]
        for gid in ids:
            if stem == "portrait-" + gid:
                found[gid] = "docs/gpt/images/" + f
    return [{"name": "portrait-%s-talk" % gid, "size": "1024x1024", "prompt": TALK, "refs": [SHEET, p]} for gid, p in found.items()]


SUIT4_F = "art-inbox/aaMeshy Masters/_Base Female/BaldHardsuit_Female_v2_front.png"
SUIT4_M = "art-inbox/aaMeshy Masters/_Base Male/BaldHardsuit_Male_front.png"
SUIT4 = ("Redraw the second attached image EXACTLY: the identical person, face, expression, hair and hairstyle, glasses, "
         "eyepatch, scars, framing and position, the same pure green hair key, cyan iris key and flat magenta #FF00FF "
         "background, the same line art. The ONLY change: the clothing. Replace the old navy flight suit, its harness straps, "
         "buckles and red patch with the NEW hardsuit of the third attached image (take only the suit from it): a glossy black "
         "form-fitting pilot bodysuit with a raised black neck ring with small blue-lit fittings, thin glowing orange piping "
         "lines down the chest and over the shoulders, and segmented gunmetal-grey armour plates on the shoulders and upper "
         "arms. No harness, no webbing, no headset. The first attached image is the style authority.")


def suit4(ids) -> list:
    """The generated faces moved into the set 4 hardsuit (2026-11-02, the Developer: "build the rest"): each master
    redrawn with only its clothes changed; then talk frames from the new masters as ever."""
    found = {}
    for f in sorted(os.listdir("docs/gpt/images")):
        stem = f.rsplit("-", 1)[0]
        for gid in ids:
            if stem == "portrait-" + gid:
                found[gid] = "docs/gpt/images/" + f
    return [{"name": "portrait-%s" % gid, "size": "1024x1024", "prompt": SUIT4,
             "refs": [SHEET, p, SUIT4_F if FACES[gid][0] == "f" else SUIT4_M]} for gid, p in found.items()]


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "neutral"
    ids = sys.argv[2:] or list(FACES)
    if mode == "neutral":
        print(json.dumps({"references": [SHEET], "items": neutral(ids)}, indent=1))
    elif mode == "suit4":
        print(json.dumps({"items": suit4(ids)}, indent=1))
    elif mode == "meta":
        print(json.dumps({gid: {"body": "male" if b == "m" else "female", "hair_style": s} for gid, (b, s, _) in FACES.items()}, indent=1))
    else:
        print(json.dumps({"items": talk(ids)}, indent=1))
