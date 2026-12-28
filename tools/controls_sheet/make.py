#!/usr/bin/env python3
"""The CONTROLS SHEET: the default keys on one landscape A4 page (the Developer 2026-12-12).

    python tools/controls_sheet/make.py

Reads the bindings from scripts/key_binds.gd (defaults() and GROUPS), and the words and the keyboard from
data/controls_card.json (the F1 card's too), so the sheet always has the game's own keys: run it again after a key changes. Stops if an action has no short label here or sits on a key that isn't drawn.
Writes deliverables/controls_sheet/controls_{print,dark}.{pdf,png} (Edge, headless, makes the PDF; PyMuPDF the PNG).
"""
import html, json, re, subprocess, sys, tempfile, time
from pathlib import Path

import pymupdf

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "deliverables" / "controls_sheet"
EDGE = Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")

# --- the game's table ---------------------------------------------------------------------------------------------
src = (ROOT / "scripts" / "key_binds.gd").read_text(encoding="utf8")
groups_src = src[src.index("const GROUPS := ["):src.index("## Pairs that share a key")]
GROUP = {}  # action -> MOVEMENT / WEAPONS / VIEW / COMMS / OTHER
g = ""
for m in re.finditer(r'\["([A-Z]+)", \[|\["([a-z_]+)", "', groups_src):
    if m.group(1):
        g = m.group(1)
    else:
        GROUP[m.group(2)] = g
body = src[src.index("static func defaults()"):src.index("## Once a run: every action")]
body = re.sub(r"#.*", "", body)
KEYS = {}  # action -> ["W"], ["ALT", "M:XBUTTON1"]
for a, codes in re.findall(r'"([a-z_]+)": \[([^\]]*)\]', body):
    KEYS[a] = []
    for c in codes.split(","):
        mb = re.search(r"MOUSE_BUTTON_(\w+)", c)
        KEYS[a].append("M:" + mb.group(1) if mb else re.search(r"KEY_(\w+)", c).group(1))
assert set(KEYS) == set(GROUP), set(KEYS) ^ set(GROUP)

# --- the words and the keyboard, shared with the game's F1 card (scripts/controls_card.gd) ----------------------------
CARD = json.loads((ROOT / "data" / "controls_card.json").read_text(encoding="utf8"))
CAP, FIXED, COMBOS, WHAT = CARD["caps"], CARD["fixed"], CARD["combos"], CARD["what"]
KEYS.pop("free_camera", None)  # (spectating only, on the graphics preset's key: it has no cap of its own)
assert set(CAP) == set(KEYS), set(CAP) ^ set(KEYS)
U = 15.35  # mm a key, across
V = 16.6  # and down
BOARD = []  # (code, legend, x, y, width, height), in key widths
for y, items in CARD["rows"]:
    x = 0.0
    for it in items:
        if not isinstance(it, list):
            x += it
            continue
        BOARD.append((it[0], it[1], x, y, it[2], 1))
        x += it[2]
DRAWN = {b[0] for b in BOARD}
MOUSE_DRAWN = {"M:LEFT", "M:RIGHT", "M:MIDDLE", "M:WHEEL_UP", "M:WHEEL_DOWN", "M:XBUTTON1", "M:XBUTTON2"}
for a, ks in KEYS.items():
    for k in ks:
        if k != "KP_ENTER" and k not in DRAWN | MOUSE_DRAWN:  # (numpad Enter: said in the foot)
            sys.exit(f"{a} is on {k}: not on the sheet")

esc = html.escape
def on_key(code):
    """The action shown on a key's cap (R's second, the new sortie, is in the foot)."""
    a = [x for x, ks in KEYS.items() if code in ks and CAP[x]]
    if len(a) > 1:
        sys.exit(f"{code}: {a} share a key")
    return a[0] if a else None

def key_svg(code, legend, x, y, w, h):
    a = on_key(code)
    cls = GROUP[a].lower() if a else ("fixed" if code in FIXED else "none")
    lines = CAP[a] if a else FIXED.get(code, [])
    px, py, gap = x * U, y * V, 0.45
    pw, ph = w * U - gap * 2, h * V - gap * 2
    if code == "ENTER":  # (the UK Enter: wide above, narrow and a row deeper below)
        l, t, r, b = px + gap, py + gap, px + w * U - gap, py + 2 * V - gap
        n, s, q = l + 0.25 * U, py + V - gap, 1.3
        shape = (f'<path d="M{l+q},{t} H{r-q} Q{r},{t} {r},{t+q} V{b-q} Q{r},{b} {r-q},{b} H{n+q} Q{n},{b} {n},{b-q} V{s} H{l+q} '
                 f'Q{l},{s} {l},{s-q} V{t+q} Q{l},{t} {l+q},{t} Z"/>')
    else:
        shape = f'<rect x="{px+gap:.2f}" y="{py+gap:.2f}" width="{pw:.2f}" height="{ph:.2f}" rx="1.3"/>'
    big = len(legend) == 1 or re.fullmatch(r"F\d+", legend)
    s = f'<g class="key {cls}">{shape}<text class="{"lg" if big else "lw"}" x="{px+1.7:.2f}" y="{py+(5.1 if big else 4.5):.2f}">{esc(legend)}</text>'
    y0 = py + V - 2.1 - (len(lines) - 1) * 2.7
    for i, t in enumerate(lines):
        s += f'<text class="cap" data-w="{w*U-2.5:.2f}" x="{px+1.7:.2f}" y="{y0+i*2.7:.2f}">{esc(t)}</text>'
    return s + "</g>"

# --- the mouse, in the space under the Ins / Del block ---------------------------------------------------------------
def mouse_svg():
    x0, y0 = 15.25 * U, 3.45 * V
    cx, w, top, bot = x0 + 1.5 * U, 16.4, y0 + 2.0, y0 + 42.0
    l, r, mid = cx - w / 2, cx + w / 2, top + 14.5
    s = '<g class="mouse">'
    s += (f'<path class="btn weapons" d="M{cx-0.4},{top} H{l+6} Q{l},{top} {l},{top+7} V{mid} H{cx-0.4} Z"/>'
          f'<path class="btn weapons" d="M{cx+0.4},{top} H{r-6} Q{r},{top} {r},{top+7} V{mid} H{cx+0.4} Z"/>'
          f'<path class="shell" d="M{l},{mid+0.8} H{r} V{bot-8.5} Q{r},{bot} {cx},{bot} Q{l},{bot} {l},{bot-8.5} Z"/>'
          f'<rect class="wheel" x="{cx-1.7}" y="{top+3.6}" width="3.4" height="7.4" rx="1.7"/>'
          f'<rect class="btn movement" x="{l-0.9}" y="{mid+7.4}" width="2.2" height="5.6" rx="0.8"/>'
          f'<rect class="btn weapons" x="{l-0.9}" y="{mid+14.0}" width="2.2" height="5.6" rx="0.8"/>')
    def call(side, y, name, lines, cls, tx, ty):
        ax = x0 + 0.6 if side < 0 else x0 + 3 * U - 0.6
        an = "start" if side < 0 else "end"
        tw = {"M4": 5.2, "M5": 5.2, "WHEEL": 10.8}.get(name, 6.6)  # (the line starts just past the name)
        ex = x0 + 0.6 + tw if side < 0 else x0 + 3 * U - 0.6 - tw
        o = f'<polyline class="lead" points="{ex},{y-1.05} {ex+(2 if side < 0 else -2)},{y-1.05} {tx},{ty}"/>' if tx else ""
        o += f'<text class="ml" text-anchor="{an}" x="{ax}" y="{y}">{name}</text>'
        for i, t in enumerate(lines):
            o += f'<text class="cap c-{cls}" data-w="13.6" text-anchor="{an}" x="{ax}" y="{y+3.1+i*2.7}">{esc(t)}</text>'
        return o
    s += call(-1, y0 + 5.2, "LMB", CAP["fire_l"], "weapons", l + 3.2, top + 7.5)
    s += call(1, y0 + 5.2, "RMB", CAP["fire_r"], "weapons", r - 3.2, top + 7.5)
    s += call(1, y0 + 16.6, "WHEEL", CAP["cruise_up"], "movement", cx + 1.2, top + 9.4)
    s += call(1, y0 + 28.6, "MMB", CAP["grip"], "weapons", None, None)
    s += call(-1, y0 + 22.2, "M4", CAP["dodge"], "movement", l - 0.9, mid + 9.2)
    s += call(-1, y0 + 32.0, "M5", CAP["rack_fire"], "weapons", l - 0.9, mid + 16.8)
    s += f'<text class="ml" text-anchor="middle" x="{cx}" y="{bot-9.2}">MOVE</text><text class="cap c-movement" data-w="15" text-anchor="middle" x="{cx}" y="{bot-6.3}">TURN / AIM</text>'
    return s + "</g>"

# --- the combinations; {action} = that action's key ------------------------------------------------------------------
SHOW = {"ALT": "Left Alt", "CTRL": "Ctrl", "SHIFT": "Shift", "SPACE": "Space", "TAB": "Tab", "CAPSLOCK": "Caps Lock", "ENTER": "Enter", "ESCAPE": "Esc",
        "M:LEFT": "LMB", "M:RIGHT": "RMB", "M:MIDDLE": "MMB"}
def kc(tok):
    if tok.startswith("{"):
        k = KEYS[tok[1:-1]][0]
        tok = SHOW.get(k, k)
    return f"<kbd>{esc(tok)}</kbd>"
def keys(s):
    """'{jump} {jump}' -> key caps, '=1' -> a plain cap; '+', '/' and words between them stay as text."""
    return " ".join(kc(t) if t[0] == "{" else kc(t[1:]) if t[0] == "=" else f"<i>{esc(t)}</i>" for t in s.split())
def combos_html():
    o = ""
    for col in COMBOS:
        o += '<div class="col">'
        for cls, title, rows in (sec.values() for sec in col):
            o += f'<section class="{cls}"><h2>{title}</h2>'
            if rows is None:
                o += '<div class="what">' + "".join(f"<span>{kc(k)} {esc(t)}</span>" for k, t in WHAT) + "</div>"
            else:
                for k, t in rows:
                    t = re.sub(r"=(\d)", lambda m: kc(m.group(1)), esc(t))
                    o += f"<p><b>{keys(k)}</b><em>{t}</em></p>"
            o += "</section>"
        o += "</div>"
    return o

# --- the page -----------------------------------------------------------------------------------------------------
THEMES = {
    "print": {"bg": "#ffffff", "ink": "#14202a", "dim": "#5b6b76", "line": "#b9c4cb", "blank": "#f5f7f8", "blank_ink": "#a3afb7", "kbd": "#ffffff",
              "movement": ("#d8ecfa", "#1f6fa8"), "weapons": ("#fde3d3", "#b8480f"), "view": ("#daf0de", "#23743a"), "comms": ("#e9e0f8", "#6a45ad"),
              "other": ("#fbecc0", "#866000"), "fixed": ("#e1e6e9", "#4b5a64")},
    "dark": {"bg": "#05090d", "ink": "#eaf6fc", "dim": "#8fa9b8", "line": "#2b4250", "blank": "#0a1117", "blank_ink": "#465a66", "kbd": "#0f1a22",
             "movement": ("#0c2c40", "#73d9ff"), "weapons": ("#3d1d0b", "#ff9a52"), "view": ("#0e3119", "#74e08c"), "comms": ("#281a45", "#bd9dff"),
             "other": ("#3a2d06", "#ffcf4a"), "fixed": ("#1b262d", "#b3c3cc")},
}
version = re.search(r'config/version="([^"]+)"', (ROOT / "project.godot").read_text(encoding="utf8")).group(1)

def page(t):
    c = THEMES[t]
    css = "".join(
        f".key.{g} rect,.key.{g} path,.btn.{g}{{fill:{c[g][0]};stroke:{c[g][1]}}} .key.{g} text.lg,.key.{g} text.lw,.c-{g}{{fill:{c[g][1]}}} "
        f"section.{g} h2,.leg .{g}{{color:{c[g][1]}}} .leg .{g}::before{{background:{c[g][0]};border-color:{c[g][1]}}}"
        for g in ("movement", "weapons", "view", "comms", "other", "fixed"))
    board = "".join(key_svg(*b) for b in BOARD)
    legend = "".join(f'<span class="{g}">{n}</span>' for g, n in (("movement", "MOVEMENT"), ("weapons", "WEAPONS"), ("view", "VIEW"), ("comms", "COMMS"),
                                                                  ("other", "OTHER"), ("fixed", "FIXED")))
    return f"""<!doctype html><html lang="en"><meta charset="utf-8"><title>NDIV controls</title><style>
@font-face{{font-family:B;src:url(file:///C:/Windows/Fonts/bahnschrift.ttf);font-weight:300 700;font-stretch:75% 100%}}
@page{{size:297mm 210mm;margin:0}} *{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:297mm;height:210mm;overflow:hidden}}
body{{position:relative;background:{c['bg']};color:{c['ink']};font-family:B,'Yu Gothic';padding:7mm 8mm 0;-webkit-print-color-adjust:exact;print-color-adjust:exact}}
header{{display:flex;align-items:baseline;height:10.5mm;gap:4mm}} h1{{font-size:20pt;line-height:1;font-weight:700;letter-spacing:.06em}}
h1 small{{font:600 13pt 'Yu Gothic';margin-left:2mm;color:{c['dim']};letter-spacing:.1em}} .game{{font-size:11pt;color:{c['dim']};letter-spacing:.08em}}
.leg{{margin-left:auto;display:flex;gap:5mm;font-size:8.5pt;font-weight:600;letter-spacing:.04em}}
.leg span::before{{content:'';display:inline-block;width:3mm;height:3mm;border:.3mm solid;border-radius:.6mm;margin-right:1.3mm;vertical-align:-.4mm}}
svg{{display:block;width:281mm;height:{6.25*V+0.5:.2f}mm;overflow:visible}} svg text{{font-family:B;fill:{c['ink']}}}
.key rect,.key path,.btn,.shell,.wheel{{stroke-width:.28}} .key.none rect,.key.none path{{fill:{c['blank']};stroke:{c['line']}}} .key.none text{{fill:{c['blank_ink']}!important}}
.shell{{fill:{c['blank']};stroke:{c['line']}}} .wheel{{fill:{c['bg']};stroke:{c['movement'][1]}}} .lead{{fill:none;stroke:{c['dim']};stroke-width:.22}}
.lg{{font-size:4.8px;font-weight:700}} .lw{{font-size:3.2px;font-weight:700;font-stretch:85%}} .ml{{font-size:3.1px;font-weight:700}}
.cap{{font-size:2.6px;font-weight:600;font-stretch:75%;letter-spacing:.02px}}
main{{display:grid;grid-template-columns:53fr 50fr 59fr 60fr 52fr;gap:0 5mm;margin-top:4.2mm}}
section{{margin-bottom:4.2mm}} h2{{font-size:9.5pt;font-weight:700;letter-spacing:.06em;border-bottom:.3mm solid currentColor;padding-bottom:.6mm;margin-bottom:1.3mm;line-height:1.1}}
p{{display:flex;align-items:baseline;gap:1.8mm;font-size:8.8pt;line-height:1.2;margin-bottom:2.1mm}} p b{{flex:none;font-weight:600;white-space:nowrap}} em{{font-style:normal;font-stretch:88%}}
i{{font-style:normal;color:{c['dim']}}} kbd{{display:inline-block;font:700 7.8pt B;font-stretch:80%;min-width:4mm;text-align:center;padding:.35mm .9mm;border:.25mm solid {c['dim']};border-radius:.7mm;background:{c['kbd']};line-height:1.15}}
.what{{display:grid;grid-template-columns:1fr 1.35fr;gap:1.9mm 2mm;font-size:8.8pt;font-stretch:82%;white-space:nowrap}}
footer{{position:absolute;left:8mm;right:8mm;bottom:5mm;display:flex;justify-content:space-between;font-size:7.6pt;color:{c['dim']}}}
{css}</style><body>
<header><h1>CONTROLS<small>操縦</small></h1><span class="game">NDIV</span><div class="leg">{legend}</div></header>
<svg viewBox="0 0 281 {6.25*V+0.5:.2f}">{board}{mouse_svg()}</svg>
<main>{combos_html()}</main>
<footer><span>Default keys, v{version}. Change them: Esc &gt; SETTINGS &gt; CONTROLS. FIXED keys can't be changed.</span>
<span>R after the sortie: new sortie. Numpad Enter: chat too.</span></footer>
<pre id="chk" hidden></pre><script>
document.fonts.ready.then(()=>{{const o=[];document.querySelectorAll('[data-w]').forEach(e=>{{const w=e.getComputedTextLength();if(w>+e.dataset.w)o.push('WIDE '+e.textContent+' '+w.toFixed(1)+' > '+e.dataset.w)}});
const f=document.querySelector('footer').getBoundingClientRect().top;document.querySelectorAll('.col').forEach((c,i)=>{{const l=c.lastElementChild.getBoundingClientRect().bottom;if(l>f)o.push('COLUMN '+i+' runs into the foot');}});
document.querySelectorAll('p,.what span').forEach(e=>{{if(e.scrollWidth>e.clientWidth+1)o.push('WIDE ROW '+e.textContent);if(e.tagName=='P'&&e.offsetHeight>26)o.push('WRAPS '+e.textContent)}});
document.getElementById('chk').textContent='CHECK font='+document.fonts.check('10px B')+'\\n'+o.join('\\n')+'\\nEND'}})</script></body></html>"""

def to_pdf(html_text, pdf, tmp):
    """Edge prints the page (its launcher comes back early: wait for the file to be there and whole)."""
    h = tmp / f"{pdf.stem}.html"
    h.write_text(html_text, encoding="utf8")
    pdf.unlink(missing_ok=True)
    subprocess.run([str(EDGE), "--headless=new", "--disable-gpu", "--no-first-run", "--allow-file-access-from-files", f"--user-data-dir={tmp / 'edge'}",
                    "--virtual-time-budget=3000", "--no-pdf-header-footer", f"--print-to-pdf={pdf}", h.as_uri()], capture_output=True, timeout=90)
    for _ in range(120):
        if pdf.exists() and pdf.read_bytes()[-1024:].rstrip().endswith(b"%%EOF"):
            return pymupdf.open(pdf)
        time.sleep(0.25)
    sys.exit(f"Edge wrote no {pdf.name}")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        tmp = Path(tmp)
        d = to_pdf(page("print").replace('id="chk" hidden', 'id="chk" style="position:absolute;left:0;top:0;font-size:5pt"'), tmp / "check.pdf", tmp)
        m = re.search(r"CHECK.*?END", d[0].get_text(), re.S)  # (the page's own script: labels too wide, rows that wrap, columns too long)
        d.close()
        print(m.group(0) if m else "NO CHECK RAN")
        for t in THEMES:
            d = to_pdf(page(t), OUT / f"controls_{t}.pdf", tmp)
            r = d[0].rect
            print(f"controls_{t}.pdf: {len(d)} page(s), {r.width/72*25.4:.0f} x {r.height/72*25.4:.0f} mm")
            d[0].get_pixmap(dpi=300).save(OUT / f"controls_{t}.png")
            d.close()
    print(f"{len(KEYS)} actions on the sheet")


main()
