"""TSF-NET's documents, drafted outside the game: docs/terminal_docs/draft.md -> a page to read, then the game's data.

  python tools/terminal_docs_draft.py           docs/terminal_docs/draft.html (each document with its picture, the
                                                old text folded under it)
  python tools/terminal_docs_draft.py --apply   writes the draft into data/terminal_lore.json and copies its new
                                                pictures from docs/terminal_docs/pics to assets/terminal

The draft's "pic:" is the picture's path in the project; one that isn't there yet is looked for in
docs/terminal_docs/pics. A document without "pic:" keeps the picture it has. A block "## + title" is a small change
elsewhere (the code, the manual): shown on the page, put in by hand.
"""
import base64
import html
import io
import json
import os
import re
import shutil
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs", "terminal_docs")
LORE = os.path.join(ROOT, "data", "terminal_lore.json")
PAPER = "#f4f3ee"


def draft():
    out = {}
    cur = None
    for ln in open(os.path.join(DOCS, "draft.md"), encoding="utf-8").read().split("\n"):
        if ln.startswith("## "):
            cur = out[ln[3:].strip()] = {"body": []}
        elif cur is not None:
            m = re.match(r"(title|pic|fig): (.*)", ln) if not cur["body"] else None
            if m:
                cur[m[1]] = m[2].strip()
            elif ln.strip():
                cur["body"].append(ln.strip())
    return out


def pic_src(p):
    """The picture as it stands: in the draft's own folder if it's new, else in the project."""
    new = os.path.join(DOCS, "pics", p.replace("assets/terminal/", ""))
    return new if p.startswith("assets/terminal/") and os.path.exists(new) else os.path.join(ROOT, p)


def inline(p):
    """The picture inside the page itself (a page opened from the app can't reach the rest of the project)."""
    im = Image.open(p).convert("RGB")
    im.thumbnail((800, 800), Image.LANCZOS)
    b = io.BytesIO()
    im.save(b, "JPEG", quality=76, optimize=True)
    return "data:image/jpeg;base64," + base64.b64encode(b.getvalue()).decode()


def illus(p):
    plate = p.startswith("assets/terminal/beta/") or p.startswith("assets/terminal/tsf/")
    return {"image": "res://" + p, "fit": "contain", "bg": PAPER} if plate else {"image": "res://" + p, "fit": "cover"}


def page(lore, new):
    h = ["""<!DOCTYPE html><html lang="en"><meta charset="utf-8"><title>TSF-NET documents, draft</title>
<meta name="viewport" content="width=device-width, initial-scale=1"><style>
body{margin:0 auto;max-width:60rem;padding:2rem 1.25rem;background:#e9e7df;color:#1d2230;font:17px/1.55 Georgia,serif}
h1,h2,nav,figcaption,summary,.n{font-family:Tahoma,Verdana,sans-serif}h1{font-size:1.6rem}h2{font-size:1.15rem;margin:0 0 .75rem}
article{background:#fbfaf6;border:1px solid #c5c2b6;padding:1.25rem 1.5rem;margin:0 0 1.5rem}
figure{margin:0 0 1rem}figure div{aspect-ratio:2/1;background:#f4f3ee;border:1px solid #c5c2b6;overflow:hidden}
figure img{width:100%;height:100%;display:block}.contain{object-fit:contain}.cover{object-fit:cover}
figcaption,.n{font-size:.8rem;color:#555b6b;margin-top:.4rem}p{max-width:42rem;margin:0 0 .8rem}
details{border-top:1px solid #d8d5ca;margin-top:1rem;padding-top:.6rem;color:#555b6b;font-size:.9rem}summary{cursor:pointer;font-size:.8rem}
nav{font-size:.85rem;margin-bottom:1.5rem;line-height:1.9}nav a{margin-right:.9rem;color:#23407a}</style>
<h1>TSF-NET documents: draft</h1><p>New wording and pictures for the computer in the pilots' quarters. The old text is folded under each one.</p><nav>"""]
    for e in lore["entries"]:
        if e["id"] in new:
            h.append('<a href="#%s">%s</a>' % (e["id"], html.escape(new[e["id"]].get("title", e["title"]))))
    h.append("</nav>")
    for e in lore["entries"]:
        d = new.get(e["id"])
        if d is None:
            continue
        h.append('<article id="%s"><h2>%s</h2>' % (e["id"], html.escape(d.get("title", e["title"]))))
        il = illus(d["pic"]) if "pic" in d else e.get("illus", {})
        cap = html.escape(d.get("fig", e.get("caption", "")))
        if "image" in il:
            src = inline(pic_src(il["image"].replace("res://", "")))
            h.append('<figure><div><img class="%s" src="%s" alt=""></div><figcaption>%s%s</figcaption></figure>'
                     % (il.get("fit", "cover"), src, cap, "" if "pic" in d else " (picture kept)"))
        else:
            h.append('<p class="n">%s (picture kept as it is)</p>' % cap)
        h += ["<p>%s</p>" % html.escape(p) for p in d["body"]]
        h.append("<details><summary>Old text</summary>%s</details></article>"
                 % "".join("<p>%s</p>" % html.escape(p) for p in e.get("body", "").split("\n\n")))
    for k, d in new.items():
        if k.startswith("+"):
            h.append("<article><h2>%s</h2>%s</article>" % (html.escape(k[1:].strip()), "".join("<p>%s</p>" % html.escape(p) for p in d["body"])))
    with open(os.path.join(DOCS, "draft.html"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(h))


def put(text, start, end, key, value):
    """Swap one key's value inside text[start:end] (an entry), the file's own layout left alone."""
    m = re.compile(r'"%s": ' % key).search(text, start, end)
    assert m, "no %s in the entry at %d" % (key, start)
    _, stop = json.JSONDecoder().raw_decode(text, m.end())
    return text[:m.end()] + json.dumps(value, ensure_ascii=False) + text[stop:]


def apply(lore, new):
    with open(LORE, encoding="utf-8", newline="") as f:
        text = f.read()
    for k, d in new.items():
        if k.startswith("+"):
            continue
        was = {key: v for key, v in next(e for e in lore["entries"] if e["id"] == k).items()}
        vals = {"body": "\n\n".join(d["body"])}
        if "title" in d:
            vals["title"] = d["title"]
        if "fig" in d:
            vals["caption"] = d["fig"]
        if "pic" in d:
            vals["illus"] = illus(d["pic"])
            src, dst = pic_src(d["pic"]), os.path.join(ROOT, d["pic"])
            if os.path.abspath(src) != os.path.abspath(dst):
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copyfile(src, dst)
        for key, v in vals.items():
            if was.get(key) == v:
                continue
            start = text.index('"id": "%s"' % k)
            end = text.find('"id": "', start + 6)
            text = put(text, start, end if end > 0 else len(text), key, v)
    now = {e["id"]: e for e in json.loads(text)["entries"]}
    for e in lore["entries"]:  # (nothing but these changed)
        d = new[e["id"]]
        assert now[e["id"]]["body"] == "\n\n".join(d["body"]) and list(now[e["id"]]) == list(e), e["id"]
        for key in set(e) - {"body", "title", "caption", "illus"}:
            assert now[e["id"]][key] == e[key], (e["id"], key)
    with open(LORE + ".tmp", "w", encoding="utf-8", newline="") as f:
        f.write(text)
    os.replace(LORE + ".tmp", LORE)


if __name__ == "__main__":
    lore = json.load(open(LORE, encoding="utf-8"))
    new = draft()
    ids = {e["id"] for e in lore["entries"]}
    docs = {k for k in new if not k.startswith("+")}
    assert docs == ids, "not the same documents: %s" % (docs ^ ids)
    for k, d in new.items():
        assert "pic" not in d or os.path.exists(pic_src(d["pic"])), "%s: no picture %s" % (k, d["pic"])
        print("%-18s %3d words" % (k, sum(len(p.split()) for p in d["body"])))
    if "--apply" in sys.argv:
        apply(lore, new)
    else:
        page(lore, new)
