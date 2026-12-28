# Builds the four VN window mock-ups (HTML + CSS only: nothing here touches the game) and shoots them with headless Edge.
#   python docs/art/vn_window/src/build.py
import pathlib, subprocess, tempfile
ROOT = pathlib.Path("docs/art/vn_window").resolve()
SRC = ROOT / "src"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
LINE = "Honestly? I don't always manage it. I pick one small job, the next waypoint or the next reload, and I look at nothing else until it's done. Ask me again after your tenth sortie."
OPTS = ["How are you holding up?", "Any advice for the next sortie?", "How's your machine?", "Talk later"]
BASE = """*{box-sizing:border-box;margin:0}body{width:1280px;background:#000;font-family:Bahnschrift,'Segoe UI',Arial,sans-serif}
.f{position:relative;width:1280px;height:720px;overflow:hidden;border-bottom:4px solid #000}
.bg{position:absolute;inset:-20px;background:url(bg.png) center/cover;filter:blur(5px) brightness(.62) saturate(.9)}
.s{position:absolute;object-fit:contain}.q{display:flex;gap:16px}"""
QUICK = '<div class="q"><span>LOG</span><span>PROFILE</span><span>AUTO</span></div>'


def opts():
    return "".join(f'<div class="opt"><b>{i + 1}</b>{t}</div>' for i, t in enumerate(OPTS))


def frame(body, turn):
    return f'<div class="f {"turn" if turn else "read"}"><div class="bg"></div>{body(turn)}</div>'


# 1: classic ADV. One speaker, big and centred; one wide box; the menu floats over her when it's your turn.
A_CSS = """.her{height:700px;left:290px;top:30px}.turn .her{filter:brightness(.7)}
.box{position:absolute;left:36px;right:36px;bottom:22px;height:196px;background:rgba(8,10,20,.93);border:1px solid rgba(205,170,255,.65);border-radius:10px;padding:30px 34px;color:#fbfaf5;font-size:26px;line-height:1.32}
.tab{position:absolute;left:30px;top:-20px;background:#c9a2ff;color:#111;font-size:22px;padding:5px 26px;border-radius:6px;letter-spacing:.06em}.tab.me{background:#6cc3dd}
.q{position:absolute;right:26px;bottom:10px;font-size:13px;color:#a9b4c4;letter-spacing:.08em}.go{position:absolute;right:28px;bottom:34px;color:#c9a2ff;font-size:20px}
.menu{position:absolute;left:36px;right:36px;top:352px;display:grid;grid-template-columns:1fr 1fr;gap:10px}
.opt{background:rgba(8,10,20,.86);border:1px solid rgba(205,170,255,.55);border-radius:6px;color:#fff;font-size:22px;padding:13px 22px;text-align:center;position:relative}.opt b{position:absolute;left:16px;color:#ffc14d;font-weight:400}
.in{position:absolute;left:34px;right:34px;bottom:40px;height:46px;border:1px solid #6cc3dd;border-radius:6px;background:rgba(0,0,0,.45);color:#8e9aa8;font-size:19px;padding:10px 14px}.sm{font-size:21px;color:#c8ccd2}"""


def A(turn):
    h = '<img class="s her" src="kurenai.png">'
    if not turn:
        return h + f'<div class="box"><div class="tab">KURENAI</div>{LINE}<div class="go">&#9660;</div>{QUICK}</div>'
    return h + f'<div class="menu">{opts()}</div><div class="box"><div class="tab me">BLOSSOM</div><span class="sm">Your turn.</span><div class="in">Say anything...</div>{QUICK}</div>'


# 2: the two-shot. Both on stage facing each other; the one with the floor is lit and forward.
B_CSS = """.her{height:690px;top:50px;right:-70px}.me{height:730px;top:-10px;left:-130px;transform:scaleX(-1)}
.read .me{filter:brightness(.42) saturate(.6)}.turn .her{filter:brightness(.42) saturate(.6)}
.box{position:absolute;left:150px;right:150px;bottom:22px;height:190px;background:rgba(8,10,20,.88);border-top:3px solid #c9a2ff;border-radius:4px;padding:28px 36px;color:#fbfaf5;font-size:26px;line-height:1.32}.turn .box{border-color:#6cc3dd}
.tab{position:absolute;top:-22px;font-size:22px;padding:4px 24px;color:#111;background:#c9a2ff;right:30px;border-radius:3px;letter-spacing:.06em}.turn .tab{right:auto;left:30px;background:#6cc3dd}
.q{position:absolute;right:26px;bottom:10px;font-size:13px;color:#a9b4c4;letter-spacing:.08em}.go{position:absolute;right:28px;bottom:32px;color:#c9a2ff;font-size:20px}
.menu{position:absolute;left:150px;right:150px;top:372px;display:grid;grid-template-columns:1fr 1fr;gap:8px}
.opt{background:rgba(8,10,20,.9);border-left:3px solid #6cc3dd;color:#fff;font-size:20px;padding:12px 16px}.opt b{color:#ffc14d;font-weight:400;margin-right:12px}
.in{position:absolute;left:34px;right:34px;bottom:38px;height:46px;border:1px solid #6cc3dd;border-radius:4px;background:rgba(0,0,0,.45);color:#8e9aa8;font-size:19px;padding:10px 14px}.sm{font-size:21px;color:#c8ccd2}"""


def B(turn):
    h = '<img class="s me" src="01.png"><img class="s her" src="kurenai.png">'
    if not turn:
        return h + f'<div class="box"><div class="tab">KURENAI</div>{LINE}<div class="go">&#9660;</div>{QUICK}</div>'
    return h + f'<div class="menu">{opts()}</div><div class="box"><div class="tab">BLOSSOM</div><span class="sm">Your turn.</span><div class="in">Say anything...</div>{QUICK}</div>'


# 3: warm cel. The base's Warm 90s Anime look: cream paper, ink outline, a hard shadow, a speech tail to her.
C_CSS = """.bg{filter:blur(4px) brightness(.8) saturate(1.05) sepia(.22)}.her{height:690px;right:-20px;top:30px}.turn .her{filter:brightness(.82)}
.me{width:190px;height:190px;left:44px;bottom:36px;transform:scaleX(-1);background:#8fb3c0;border:4px solid #2a1f2d;border-radius:14px;box-shadow:-6px 6px 0 #2a1f2d}
.box{position:absolute;left:44px;right:300px;bottom:30px;height:200px;background:#f6ecd6;border:4px solid #2a1f2d;border-radius:18px;box-shadow:8px 8px 0 #2a1f2d;padding:32px 34px;color:#2a1f2d;font-size:25px;line-height:1.32;font-weight:600}
.tail{position:absolute;right:-30px;top:44px;width:0;height:0;border-left:30px solid #2a1f2d;border-top:16px solid transparent;border-bottom:16px solid transparent}
.tab{position:absolute;left:26px;top:-24px;background:#c2413f;color:#fff6e0;border:4px solid #2a1f2d;font-size:22px;padding:3px 24px;transform:rotate(-2deg);border-radius:8px;letter-spacing:.06em}
.q{position:absolute;right:22px;bottom:10px;font-size:13px;color:#6d5a54;letter-spacing:.08em;font-weight:600}.go{position:absolute;right:24px;bottom:32px;color:#c2413f;font-size:20px}
.turn .box{left:250px;right:44px}.turn .tab{background:#2f7f8f}
.menu{position:absolute;left:250px;width:470px;top:190px;display:flex;flex-direction:column;gap:10px}
.opt{background:#f6ecd6;border:3px solid #2a1f2d;border-radius:12px;box-shadow:4px 4px 0 #2a1f2d;color:#2a1f2d;font-size:21px;font-weight:600;padding:9px 18px}.opt b{color:#c2413f;margin-right:12px}
.in{position:absolute;left:30px;right:30px;bottom:38px;height:50px;border:3px solid #2a1f2d;border-radius:10px;background:#fffaf0;color:#8b7a70;font-size:19px;padding:10px 14px}.sm{font-size:21px;color:#5a4a48}"""


def C(turn):
    if not turn:
        return f'<img class="s her" src="kurenai.png"><div class="box"><div class="tail"></div><div class="tab">KURENAI</div>{LINE}<div class="go">&#9660;</div>{QUICK}</div>'
    return f'<img class="s her" src="kurenai.png"><img class="s me" src="01.png"><div class="menu">{opts()}</div><div class="box"><div class="tab">BLOSSOM</div><span class="sm">Your turn.</span><div class="in">Say anything...</div>{QUICK}</div>'


# 4: datalink. The TSF world's look: chamfered steel panels, amber type, corner brackets on the speaker.
CUT = "clip-path:polygon(18px 0,100% 0,100% calc(100% - 18px),calc(100% - 18px) 100%,0 100%,0 18px)"
D_CSS = f""".bg{{filter:blur(6px) brightness(.45) saturate(.5)}}.her{{height:700px;right:10px;top:40px}}.turn .her{{filter:brightness(.6) saturate(.7)}}
.br{{position:absolute;right:60px;top:44px;width:560px;height:420px;background:linear-gradient(#ffc14d,#ffc14d) 0 0/34px 2px,linear-gradient(#ffc14d,#ffc14d) 0 0/2px 34px,linear-gradient(#ffc14d,#ffc14d) 100% 0/34px 2px,linear-gradient(#ffc14d,#ffc14d) 100% 0/2px 34px;background-repeat:no-repeat}}
.box{{position:absolute;left:30px;right:30px;bottom:22px;height:206px;background:#ffc14d;padding:1px;{CUT}}}
.in2{{position:relative;height:100%;background:#0c1016;padding:44px 34px 0;color:#f3efe2;font-size:25px;line-height:1.3;{CUT}}}
.tab{{position:absolute;left:30px;top:12px;color:#ffc14d;font-size:20px;letter-spacing:.14em}}.tab i{{color:#7f8b98;font-style:normal;font-size:14px;margin-left:14px;letter-spacing:.08em}}
.q{{position:absolute;right:30px;top:15px;font-size:13px;color:#7f8b98;letter-spacing:.1em}}.go{{position:absolute;right:30px;bottom:18px;color:#ffc14d;font-size:18px}}
.menu{{position:absolute;left:40px;width:560px;top:190px;display:flex;flex-direction:column;gap:8px}}
.opt{{background:rgba(12,16,22,.93);border-left:3px solid #ffc14d;color:#f3efe2;font-size:20px;padding:11px 16px;{CUT}}}.opt b{{color:#ffc14d;font-weight:400;margin-right:14px}}
.in{{position:absolute;left:34px;right:34px;bottom:30px;height:46px;border:1px solid #ffc14d;background:#05070a;color:#7f8b98;font-size:19px;padding:10px 14px}}.sm{{font-size:21px;color:#b9c0c8}}"""


def D(turn):
    h = '<img class="s her" src="kurenai.png"><div class="br"></div>'
    if not turn:
        return h + f'<div class="box"><div class="in2"><div class="tab">KURENAI<i>CAPTAIN</i></div><div class="q">LOG &nbsp; PROFILE &nbsp; AUTO</div>{LINE}<div class="go">&#9660;</div></div></div>'
    return h + f'<div class="menu">{opts()}</div><div class="box"><div class="in2"><div class="tab">BLOSSOM<i>2ND LT.</i></div><div class="q">LOG &nbsp; PROFILE &nbsp; AUTO</div><span class="sm">Your turn.</span><div class="in">Say anything...</div></div></div>'


# 5 / 6: corner two-shot (the Developer: the dialogue gets in the way). Her small in the top-right corner, you bottom-left, each
# with a compact box of their own; the middle of the screen stays clear, and only the one with the floor has a box up.
CORNER = """.bg{filter:blur(3px) brightness(.8) saturate(1)}.her{height:400px;right:-16px;top:-10px;-webkit-mask-image:linear-gradient(#000 76%,transparent 97%)}.turn .her{filter:brightness(.5) saturate(.7)}
.me{width:210px;height:210px;left:24px;bottom:24px;transform:scaleX(-1)}.read .me{filter:brightness(.5) saturate(.7)}
.box{position:absolute;padding:24px 26px;font-size:22px;line-height:1.3}
.herbox{right:24px;top:318px;width:700px;min-height:150px}.mebox{left:250px;bottom:24px;width:640px;height:98px}
.tab{position:absolute;top:-20px;font-size:19px;padding:2px 20px;letter-spacing:.06em}.herbox .tab{right:24px}.mebox .tab{left:20px}
.q{position:absolute;right:24px;bottom:24px;font-size:13px;letter-spacing:.08em}.go{position:absolute;right:18px;bottom:8px;font-size:16px}
.in{height:46px;margin-top:6px;font-size:18px;padding:10px 14px}
.menu{position:absolute;left:250px;width:640px;bottom:146px;display:grid;grid-template-columns:1fr 1fr;gap:8px}.opt{font-size:18px;padding:9px 14px}.opt b{margin-right:10px;font-weight:400}"""
E_CSS = CORNER + """.box{background:rgba(8,10,20,.9);color:#fbfaf5;border-radius:6px}.herbox{border-top:3px solid #c9a2ff}.mebox{border-top:3px solid #6cc3dd}
.tab{color:#111;border-radius:3px}.herbox .tab{background:#c9a2ff}.mebox .tab{background:#6cc3dd}.q{color:#a9b4c4}.go{color:#c9a2ff}
.me{background:#27364a;border:2px solid #6cc3dd;border-radius:8px}.in{border:1px solid #6cc3dd;border-radius:4px;background:rgba(0,0,0,.45);color:#8e9aa8}
.opt{background:rgba(8,10,20,.9);border-left:3px solid #6cc3dd;color:#fff}.opt b{color:#ffc14d}"""
F_CSS = CORNER + """.bg{filter:blur(3px) brightness(.85) saturate(1.05) sepia(.2)}.box{background:#f6ecd6;color:#2a1f2d;border:4px solid #2a1f2d;border-radius:16px;box-shadow:6px 6px 0 #2a1f2d;font-weight:600}
.tab{color:#fff6e0;border:3px solid #2a1f2d;border-radius:7px;transform:rotate(-2deg)}.herbox .tab{background:#c2413f}.mebox .tab{background:#2f7f8f}.q{color:#6d5a54;font-weight:600}.go{color:#c2413f}
.me{background:#8fb3c0;border:4px solid #2a1f2d;border-radius:14px;box-shadow:-5px 5px 0 #2a1f2d}.in{border:3px solid #2a1f2d;border-radius:10px;background:#fffaf0;color:#8b7a70}
.opt{background:#f6ecd6;border:3px solid #2a1f2d;border-radius:11px;box-shadow:3px 3px 0 #2a1f2d;color:#2a1f2d;font-weight:600}.opt b{color:#c2413f;font-weight:700}"""


def corner(turn):
    h = '<img class="s her" src="kurenai.png"><img class="s me" src="01.png">'
    if not turn:
        return h + f'<div class="box herbox"><div class="tab">KURENAI</div>{LINE}<div class="go">&#9660;</div></div>'
    return h + f'<div class="menu">{opts()}</div><div class="box mebox"><div class="tab">BLOSSOM</div><div class="in">Say anything...</div></div>'


# 7: full body (the Developer's reference, 2026-11-06): her whole figure on the right, your small portrait bottom-left with the
# choices beside it, and her line stays up while you pick, so you can read what you're answering.
G_CSS = """.bg{filter:blur(2px) brightness(.92) saturate(1.05)}.her{height:768px;width:512px;right:-40px;top:-22px}
.me{width:150px;height:150px;left:24px;bottom:24px;transform:scaleX(-1);background:#8fb3c0;border:3px solid #a8323a;border-radius:18px}.read .me{filter:brightness(.6) saturate(.7)}
.plate{position:absolute;left:24px;top:20px;background:#fbf7ee;border:3px solid #a8323a;border-radius:26px;padding:7px 24px;color:#2a1f2d;font-size:19px;font-weight:600}.plate i{display:block;font-style:normal;font-size:13px;color:#6d5a54;font-weight:400}
.q{position:absolute;left:24px;top:22px;gap:8px;font-size:12px;font-weight:600;color:#a8323a}.q span{background:#fbf7ee;border:2px solid #a8323a;border-radius:16px;padding:6px 12px;letter-spacing:.06em}
.box{position:absolute;left:300px;width:640px;top:96px;min-height:138px;background:#fbf7ee;border:3px solid #a8323a;border-radius:22px;padding:28px 28px 22px;color:#2a1f2d;font-size:23px;line-height:1.3;font-weight:600}
.tail{position:absolute;right:-20px;top:38px;width:0;height:0;border-left:20px solid #a8323a;border-top:12px solid transparent;border-bottom:12px solid transparent}
.tab{position:absolute;left:24px;top:-17px;background:#a8323a;color:#fff6e0;font-size:17px;padding:3px 20px;border-radius:14px;letter-spacing:.05em}.go{position:absolute;right:20px;bottom:8px;color:#a8323a;font-size:15px}
.menu{position:absolute;left:190px;width:640px;bottom:24px;display:flex;flex-direction:column;gap:8px}
.opt,.in{border:3px solid #a8323a;border-radius:24px;font-size:20px;font-weight:600;padding:8px 22px;background:#fbf7ee;color:#2a1f2d}.opt b{color:#a8323a;margin-right:12px}.in{background:#fff;color:#8b7a70;font-weight:400}"""


def G(turn):
    h = f'<img class="s her" src="kurenai_full.png"><img class="s me" src="01.png">{QUICK}<div class="box"><div class="tail"></div><div class="tab">KURENAI</div>{LINE}'
    if not turn:
        return h + '<div class="go">&#9660;</div></div>'
    return h + f'</div><div class="menu">{opts()}<div class="in">Say anything...</div></div>'


for key, name, css, fn in [("1", "classic", A_CSS, A), ("2", "two_shot", B_CSS, B), ("3", "warm_cel", C_CSS, C), ("4", "datalink", D_CSS, D), ("5", "corner_dark", E_CSS, corner), ("6", "corner_cel", F_CSS, corner), ("7", "full_body", G_CSS, G)]:
    html = SRC / f"{name}.html"
    (ROOT / f"{key}_{name}.png").unlink(missing_ok=True)
    html.write_text(f'<!doctype html><meta charset="utf-8"><style>{BASE}{css}</style>{frame(fn, False)}{frame(fn, True)}', encoding="utf-8")
    r = subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1", "--window-size=1280,1448",
        f"--user-data-dir={tempfile.mkdtemp()}", f"--screenshot={ROOT / f'{key}_{name}.png'}", html.as_uri()], capture_output=True, text=True, timeout=60)
    print(name, r.returncode, r.stderr[-200:])
