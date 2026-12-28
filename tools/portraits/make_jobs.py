"""Writes the GPT image jobs for the layered pilot portraits (see scripts/pilot_portrait.gd).

Every portrait is a keyed master: the hair (and the meme hats) painted in pure green, the irises in
pure cyan, on a flat magenta background, so tools/portraits/process.py can cut it out and build the
recolour masks. Always references the Developer's style sheet as the authority (no style drift).

  python tools/portraits/make_jobs.py neutral > jobs.json   # the masters
  python tools/portraits/make_jobs.py talk    > jobs.json   # mouth-open variants (needs the masters)
  node tools/art_request.mjs jobs.json
"""
import json
import os
import sys

SHEET = "docs/ref/pilot_style_sheet.png"

STYLE = ("Bust-up dialogue portrait for a game, drawn in EXACTLY the art style of the attached character sheet "
         "(the authority): clean modern anime game art, crisp dark line art, soft cel shading, cute but grown-up "
         "faces with large expressive eyes like the sheet's EXPRESSIONS heads. ")
SUIT = ("wears the sheet's dark navy fortified flight suit: high padded collar, grey-blue shoulder armour plates, "
        "olive webbing harness straps with metal buckles across the chest, small red shoulder patch. ")
FRAME = ("Head and shoulders, cropped at mid-chest, face nearly frontal (turned very slightly), centred, the top of "
         "the head about 6% below the top edge. No helmet, no headset, no visor band, no ear pieces, no head-mounted gear, no text, no frame, no logo. Background: "
         "perfectly flat solid magenta #FF00FF everywhere around the figure, no gradient, no shadow, no floor.")
KEYS = ("IMPORTANT COLOUR KEYS (the game recolours these later): paint ALL of the hair in shades of pure saturated "
        "green only (midtone #00C000, lighter green highlights, darker green shadows; hair ties stay dark grey), and "
        "paint the irises in shades of saturated cyan only (#00C8FF, darker cyan at the top, dark pupil, white "
        "catchlights). Skin: light peach (#F6D2BC) with soft pink cheeks. ")

WOMAN = "Subject: an adult woman TSF pilot (the sheet's pilot), calm neutral expression, mouth closed. She "
MAN = "Subject: an adult man TSF pilot, a handsome young anime man drawn by the same artist, calm neutral expression, mouth closed. He "

# hair style index (Chibi.HAIR_STYLES: Short, Long, Ponytail, Twin tails, Bob) -> [woman, man]
HAIR = [
    ["Hair: short fluffy tousled hair just covering the ears, a messy layered fringe and one ahoge strand sticking up on top.",
     "Hair: short messy spiky hair like an anime protagonist, a spiky fringe and one ahoge strand on top."],
    ["Hair: very long straight hair falling past the shoulders down the back, a fringe and long side locks framing the face.",
     "Hair: shoulder-length loose layered hair with a long fringe and side locks to the jaw."],
    ["Hair: tied up in a high ponytail (the tail visible behind the head, swinging out to one side), a fringe and side locks.",
     "Hair: longish hair tied back in a short low ponytail, loose fringe strands falling over the forehead."],
    ["Hair: long twin tails tied high on both sides of the head with small dark grey hair ties, a fringe.",
     "Hair: medium-long hair with two long tied side locks hanging down in front of the shoulders, a fringe."],
    ["Hair: the sheet's short layered bob with a fringe, the sides reaching the jaw.",
     "Hair: a shaggy mop-top with a full fringe covering the eyebrows, the sides covering the ears."],
]

MEME_BODY = "The character wears the sheet's flight suit: " + SUIT.replace("wears the sheet's ", "") + \
    "The character is an original design for this game (not a copy of any existing artwork), drawn in the same anime game style as the sheet. "
GREEN_HAT = ("IMPORTANT COLOUR KEY: paint the {what} in shades of pure saturated green only (midtone #00C000, lighter green "
             "highlights, darker green shadows) so the game can recolour it. ")
MEMES = {
    "frog": "Subject: a cartoon frog pilot inspired by the classic smug internet frog meme: an anthropomorphic green frog "
            "(skin #5F9A3A, NOT the key green), wide flat face, big round eyes with heavy half-closed lids, broad brownish-red "
            "lips, calm unimpressed look. Eyes: white with small dark pupils (no cyan). ",
    # apu: redrawn 2026-10-07 from the Developer's own sheet, docs/art/apu_ref.png (the authority; see
    # docs/art/apu_portrait_job.json / apu_portrait_talk_job.json, which pass that sheet as the first reference).
    "apu": "Subject: Apu, the cute baby frog pilot of the attached docs/art/apu_ref.png: big soft rounded green frog head "
           "(#5E9E3C), large wobbly white eyes with big glossy black pupils and white sparkle highlights, heavy droopy upper "
           "lids (sad, innocent, adorable), a small slightly open mouth with soft brown lips, small green three-pronged hands "
           "raised beside the cheeks. No hat. ",
    "peepo": "Subject: a frog pilot inspired by the 'Peepo' frog meme: green frog face (skin #4F8F3C), big round bulging white "
             "eyes with large black pupils looking up, a small content smile, wearing a short-peaked soft cap. " +
             GREEN_HAT.format(what="cap") + "Do not use that key green anywhere else; the frog's skin stays the #4F8F3C green. ",
    "wojak": "Subject: a pilot inspired by the 'feels guy' (Wojak) meme: a pale bald man with a simple, minimal face, small "
             "sad tired eyes under sad slanted brows, a small nose, a flat small mouth, melancholic look. Skin: light peach "
             "(#F6D2BC). Eyes small and dark. ",
    "doomer": "Subject: a pilot inspired by the 'Doomer' meme: a pale gloomy young man with a simple minimal face, tired "
              "half-closed eyes with dark bags, an unlit cigarette between the lips, wearing a black knit beanie. " +
              GREEN_HAT.format(what="beanie") + "Skin: light peach (#F6D2BC). ",
    "doge": "Subject: a shiba inu dog pilot inspired by the 'Doge' meme: an anthropomorphic shiba inu with tan and cream fur, "
            "a sideways smug glance with raised brows, mouth closed. ",
    "chad": "Subject: a pilot inspired by the 'Chad' meme: an extremely square-jawed handsome man, chiselled chin, stubble, "
            "confident calm stare, slicked-back hair. " + GREEN_HAT.format(what="hair") + "Skin: light peach (#F6D2BC). ",
}
MEME_FRAME = FRAME + " Mouth closed."


def neutral() -> list:
    items = []
    for s, pair in enumerate(HAIR):
        for b, body in enumerate(["f", "m"]):
            subj = WOMAN if body == "f" else MAN
            items.append({"name": "portrait-%s%d" % (body, s), "size": "1024x1024",
                          "prompt": STYLE + subj + SUIT + pair[b] + " " + KEYS + FRAME})
    for k, desc in MEMES.items():
        items.append({"name": "portrait-%s" % k, "size": "1024x1024", "prompt": STYLE + desc + MEME_BODY + MEME_FRAME})
    return items


TALK = ("Redraw the second attached image EXACTLY: identical character, pose, framing, hair, colours (keep the pure green "
        "and cyan colour keys and the flat magenta #FF00FF background), line art and position of every element. The ONLY "
        "change: the mouth is open, mid-sentence, speaking on the radio (a small open anime speaking mouth). The first "
        "attached image is the style authority.")


def talk(masters: dict) -> list:
    return [{"name": name + "-talk", "size": "1024x1024", "prompt": TALK, "refs": [SHEET, path]}
            for name, path in masters.items()]


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "neutral"
    if mode == "neutral":
        print(json.dumps({"references": [SHEET], "items": neutral()}, indent=1))
    else:
        # masters: docs/gpt/images/portrait-<id>-<stamp>.png (latest of each)
        found = {}
        for f in sorted(os.listdir("docs/gpt/images")):
            if f.startswith("portrait-") and "-talk" not in f and "test" not in f:
                found[f.rsplit("-", 1)[0]] = "docs/gpt/images/" + f
        print(json.dumps({"items": talk(found)}, indent=1))
