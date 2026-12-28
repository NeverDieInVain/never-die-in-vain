"""GPT image jobs for the SET 4 portrait busts (2026-11-02, the Developer: "the portraits now need redoing, to reflect the
new hardsuit design and also the hairstyles we have"): one bust per set 4 hairstyle (Set4Pilot.HAIR_F / HAIR_M, and the
men's receding for the cast) in the new hardsuit, in the 2D anime style of the style sheet as ever. Same keys and frame
as make_jobs.py (green hair, cyan irises, light peach skin, flat magenta), so process.py cuts them, plus the piping's
trim mask (s4_* ids). References: the style sheet first (the authority), the hardsuit sheet for the suit only, that
style's hair sheet (docs/art/pilots/set4/meshy_views) for the cut only.

  python tools/portraits/make_set4_jobs.py neutral [ids...] > jobs.json   # ids: s4_fbob, s4_mcrewcut, ...
  python tools/portraits/make_set4_jobs.py talk [ids...]    > jobs.json   # mouth-open frames (needs the masters)
  node tools/art_request.mjs jobs.json
  (copy each portrait4-<id> render to docs/gpt/images/portrait-<id>-<stamp>.png) then python tools/portraits/process.py <ids>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from make_jobs import FRAME, KEYS, MAN, SHEET, STYLE, TALK, WOMAN  # noqa: E402

V = "docs/art/pilots/set4/meshy_views/"
SUIT_F = "art-inbox/aaMeshy Masters/_Base Female/BaldHardsuit_Female_v2_front.png"
SUIT_M = "art-inbox/aaMeshy Masters/_Base Male/BaldHardsuit_Male_front.png"
SUIT = ("wears the NEW hardsuit of the second attached image (the suit's authority; take only the suit from it, never its "
        "face, head, proportions or art style): a glossy black form-fitting pilot bodysuit with a raised black neck ring "
        "with small blue-lit fittings, thin glowing orange piping lines running down the chest and over the shoulders, and "
        "segmented gunmetal-grey armour plates on the shoulders and upper arms. No harness straps, no webbing, no navy, no red patch. ")
OPAQUE = (" The fringe and any hair over the face are fully opaque: nothing of the eyebrows or eyes is drawn through or "
          "over the hair. Nothing on the head but hair and plain dark hair ties. ")
TAIL = " The face, eyes and drawing are in the anime style of the FIRST image, the 2D style sheet, exactly as the existing portraits."

# id -> (body, hair sheet, the cut)
HAIRS = {
    "s4_fbob": ("f", "hair_bob", "the short layered bob of the third attached image: a straight heavy fringe down to the eyebrows, the sides falling straight to the jaw, smooth and neat."),
    "s4_fponytail": ("f", "hair_ponytail", "the high ponytail of the third attached image: the hair drawn back smoothly and tied high at the back of the crown, the tail visible behind the head, a side-swept fringe and short strands in front of the ears."),
    "s4_fpigtails": ("f", "hair_pigtails", "the low pigtails of the third attached image: two bunches tied low behind the ears with dark ties, hanging forward over the front of the shoulders, a soft fringe."),
    "s4_fmedium": ("f", "hair_medium", "the medium-length layered hair of the third attached image: loose layers to just above the shoulders, a side-swept fringe, wisps framing the face."),
    "s4_fpixie": ("f", "hair_pixie", "the short pixie cut of the third attached image: cropped close at the sides and back, a longer tousled top and a short side-swept fringe."),
    "s4_fbraid": ("f", "hair_braid", "the braided ponytail of the third attached image: the hair drawn back into a high ponytail worked into one thick three-strand braid hanging behind her, side-swept bangs and a short strand in front of each ear."),
    "s4_ftwintails": ("f", "hair_twintails", "the high twintails of the third attached image: two tails tied high on either side of the head with dark ties, falling to the upper arms, a full fringe."),
    "s4_ftopbun": ("f", "hair_topbun", "the top bun of the third attached image: all the hair gathered up into one round bun on top of the head, a few loose strands at the temples, a light fringe."),
    "s4_fspacebuns": ("f", "hair_spacebuns", "the space buns of the third attached image: two round buns high on either side of the head, a straight fringe and short side locks."),
    "s4_mcrewcut": ("m", "mhair_crewcut", "the short military crew cut of the third attached image: about 2 cm on top brushed slightly up at the front, tapered very short at the sides and back."),
    "s4_mspiky": ("m", "mhair_spiky", "the short spiky hair of the third attached image: chunky textured spikes up and back over the top, shorter at the sides, a few short spikes over the forehead."),
    "s4_mmedium": ("m", "mhair_medium", "the medium-length men's layered cut of the third attached image: thick and loose, the fringe swept to one side above the eyebrows, the sides over the tops of the ears."),
    "s4_msidepart": ("m", "mhair_sidepart", "the neat short side part of the third attached image: a clear parting on one side, the top combed across with a little volume at the front, short tidy sides."),
    "s4_mslickback": ("m", "mhair_slickback", "the slicked-back hair of the third attached image: combed straight back from the forehead with a slight shine, no fringe, short sides."),
    "s4_mmessy": ("m", "mhair_messy", "the short tousled messy hair of the third attached image: a textured top with loose strands falling forward into a short ragged fringe."),
    "s4_mreceding": ("m", "mhair_receding", "the short hair of the third attached image with a clearly RECEDING hairline: pulled far back at both temples into a deep M with a short tuft in the middle, cut short and neat. He is in his late forties, a little lined about the eyes."),
}


def neutral(ids) -> list:
    out = []
    for i in ids:
        body, sheet, cut = HAIRS[i]
        subj = WOMAN if body == "f" else MAN
        if i == "s4_mreceding":
            subj = MAN.replace("a handsome young anime man", "a handsome older anime man")
        p = STYLE + subj + SUIT + "Hair: " + cut + OPAQUE + KEYS + FRAME + TAIL
        out.append({"name": "portrait4-" + i, "size": "1024x1024", "prompt": p,
                    "refs": [SHEET, SUIT_F if body == "f" else SUIT_M, V + sheet + "_front.png"]})
    return out


def talk(ids) -> list:
    out = []
    for i in ids:
        src = None
        for f in sorted(os.listdir("docs/gpt/images")):
            if f.startswith("portrait-%s-" % i) and "-talk" not in f:
                src = "docs/gpt/images/" + f
        if src:
            out.append({"name": "portrait-%s-talk" % i, "size": "1024x1024", "prompt": TALK, "refs": [SHEET, src]})
    return out


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "neutral"
    ids = sys.argv[2:] or list(HAIRS)
    print(json.dumps({"items": neutral(ids) if mode == "neutral" else talk(ids)}, indent=1))
