"""CHARACTER DOSSIERS for the named cast (the Developer 2026-10-31: "a character sheet ... to summarise who
they are, how they think, what they know"): one call per character to the chat model with
data/dossier_prompt.txt (the same template CharDossier fills for the generated pilots in game), written
to data/dossiers/<key>.txt for the Developer to read and edit. The game reads them (scripts/char_dossier.gd).

Usage: python tools/gen_dossiers.py [key ...] [--force]
  keys: data/characters.json's characters (default: all of them); an existing file is kept unless --force.
Key: OPENROUTER_API_KEY, else the game's saved settings key (never printed).
"""
import json, os, re, sys, urllib.request, urllib.error

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL = "deepseek/deepseek-v4.1-flash-1017"  # CharChat.MODEL
OUT = os.path.join(ROOT, "data", "dossiers")
SETTINGS = [os.path.expandvars(r"%APPDATA%\Godot\app_userdata\TSF Prototype\settings.cfg"),
            os.path.expandvars(r"%APPDATA%\Godot\app_userdata\NDIV\settings.cfg")]


def key() -> str:
    k = os.environ.get("OPENROUTER_API_KEY", "")
    for f in SETTINGS:
        if k:
            break
        try:
            m = re.search(r'openrouter_key\s*=\s*"([^"]+)"', open(f, encoding="utf-8").read())
            k = m.group(1) if m else ""
        except OSError:
            pass
    return k


def voice(ctx: dict, cid: str) -> str:  # ChatHooks.voice_block for the named cast
    v = ctx.get("voices", {}).get(cid, {})
    if not v:
        return ""
    out = ["HOW YOU TALK (your voice; keep it distinct from everyone else's):"] + ["- " + s for s in v.get("speech", [])]
    if v.get("notices"):
        out.append("What you notice first: %s." % "; ".join(x.lower() for x in v["notices"]))
    return "\n".join(out)


def age_line(age: int) -> str:  # CharDossier.age_line
    if age <= 0:
        return ""
    b = 1998 - age
    k = "%d years old when the BETA took Kashgar in 1973" % (1973 - b) if b < 1973 else "born %d years AFTER Kashgar fell in 1973 (no memory of it, only of growing up in the war)" % (b - 1973) if b > 1973 else "born the year Kashgar fell (1973)"
    return ", %d years old in 1998 (born %d; %s)" % (age, b, k)


def prompt(d: dict, ctx: dict, cid: str) -> str:
    c = d["characters"][cid]
    sh = c.get("sheet", {})
    card = "%s %s, callsign %s. %s %s" % (sh.get("rank", ""), sh.get("name", cid.upper()), sh.get("callsign", "-"), sh.get("bio", ""),
                                          "; ".join("%s: %s" % kv for kv in sh.get("stats", {}).items()))
    t = open(os.path.join(ROOT, "data", "dossier_prompt.txt"), encoding="utf-8").read()
    m = re.match(r"\(You are (\d+) years old", c.get("persona", ""))
    age = int(m.group(1)) if m else int(sh.get("stats", {}).get("AGE", "0") or 0) if str(sh.get("stats", {}).get("AGE", "")).isdigit() else 0
    for k, v in {"AGE": age_line(age), "WORLD": d.get("world", ""), "PRIMER": d.get("primer", ""), "NAME": sh.get("name", cid.upper()), "SHEET": card,
                 "PERSONA": c.get("persona", ""), "VOICE": voice(ctx, cid), "HOME": ""}.items():
        t = t.replace("{{%s}}" % k, v)
    return t


def call(k: str, p: str) -> str:
    body = {"model": MODEL, "max_tokens": 1400, "temperature": 0.7, "reasoning": {"effort": "none", "exclude": True},
            "messages": [{"role": "user", "content": p}]}
    r = urllib.request.Request("https://openrouter.ai/api/v1/chat/completions", json.dumps(body).encode(),
                               {"Authorization": "Bearer " + k, "Content-Type": "application/json", "X-Title": "TSF Lounge"})
    d = json.load(urllib.request.urlopen(r, timeout=90))
    return (d["choices"][0]["message"].get("content") or "").strip()


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    force = "--force" in sys.argv
    d = json.load(open(os.path.join(ROOT, "data", "characters.json"), encoding="utf-8"))
    ctx = json.load(open(os.path.join(ROOT, "data", "chat_context.json"), encoding="utf-8"))
    k = key()
    if not k:
        sys.exit("no OpenRouter key (OPENROUTER_API_KEY or the game's settings)")
    os.makedirs(OUT, exist_ok=True)
    for cid in args or list(d["characters"]):
        f = os.path.join(OUT, cid + ".txt")
        if os.path.exists(f) and not force:
            print("%s: kept" % cid)
            continue
        try:
            t = call(k, prompt(d, ctx, cid))
        except (urllib.error.URLError, KeyError, ValueError) as e:
            print("%s: FAILED (%s)" % (cid, type(e).__name__))
            continue
        if len(t) < 400:
            print("%s: FAILED (short answer)" % cid)
            continue
        open(f, "w", encoding="utf-8", newline="\n").write(t + "\n")
        print("%s: %d chars" % (cid, len(t)))


if __name__ == "__main__":
    main()
