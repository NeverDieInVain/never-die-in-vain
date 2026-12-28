"""Builds the players' "play together over a VPN" guide (A4 PDF, two pages).

    python tools/vpn_guide.py [out.pdf]     default: tools/release/NDIV_VPN_guide.pdf, which
                                            export_release.sh puts next to the game

For hosts whose internet provider or router blocks incoming connections. Short sentences on purpose: many
readers don't have English as their first language. The button names are Radmin VPN's own help page's
(https://www.radmin-vpn.com/help/) and the game's (scripts/menu.gd, host_settings.gd, server_browser.gd).
"""
import os
import sys

from reportlab.lib.colors import HexColor
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import KeepTogether, PageBreak, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "tools", "release", "NDIV_VPN_guide.pdf")
FONTS = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts")
pdfmetrics.registerFont(TTFont("B", os.path.join(FONTS, "segoeui.ttf")))
pdfmetrics.registerFont(TTFont("BB", os.path.join(FONTS, "segoeuib.ttf")))
pdfmetrics.registerFontFamily("B", normal="B", bold="BB", italic="B", boldItalic="BB")

INK, SOFT, BLUE = HexColor("#16202A"), HexColor("#52616F"), HexColor("#0B6E8F")
LINE, PALE = HexColor("#CBD6DE"), HexColor("#EEF4F7")
DARK, CYAN, AMBER = HexColor("#050B12"), HexColor("#6FD3EE"), HexColor("#E9A93B")
W = A4[0] - 40 * mm - 12  # (the page frame pads 6 pt each side)


def st(name, **k):
    return ParagraphStyle(name, **{"fontName": "B", "fontSize": 11, "leading": 15.5, "textColor": INK, **k})


BODY = st("body")
TITLE = st("title", fontName="BB", fontSize=24, leading=30)
LEAD = st("lead", fontSize=12, leading=17, textColor=SOFT)
HEAD = st("head", fontName="BB", fontSize=14, leading=18, textColor=BLUE)
WHO = st("who", fontSize=10.5, leading=14, textColor=SOFT)
NUM = st("num", fontName="BB", textColor=BLUE, alignment=TA_CENTER)
CELLB = st("cellb", fontName="BB", fontSize=10.5, leading=14)
CELL = st("cell", fontSize=10.5, leading=14)


def steps(head, who, items):
    rows = [[Paragraph(str(i), NUM), x if not isinstance(x, str) else Paragraph(x, BODY)] for i, x in enumerate(items, 1)]
    t = Table(rows, colWidths=[9 * mm, W - 9 * mm])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 0), ("TOPPADDING", (0, 0), (-1, -1), 2),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    return KeepTogether([Paragraph(head, HEAD), Paragraph(who, WHO), Spacer(1, 4), t, Spacer(1, 12)])


def box(text):
    t = Table([[Paragraph(text, BODY)]], colWidths=[W])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), PALE), ("LEFTPADDING", (0, 0), (-1, -1), 10),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 10), ("TOPPADDING", (0, 0), (-1, -1), 7),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 9)]))
    return t


def add_server_bar():
    """The game's ADD SERVER row, filled in with an example."""
    lab = st("lab", fontSize=8.5, leading=11, textColor=AMBER)
    val = st("val", fontSize=8.5, leading=11, textColor=CYAN)
    cells = [Paragraph(x, s) for x, s in [("NAME", lab), ("My friend", val), ("ADDRESS", lab), ("26.10.20.30", val),
                                          ("PORT", lab), ("7777", val), ("SAVE", val)]]
    t = Table([cells], colWidths=[x * mm for x in (13, 30, 19, 35, 13, 17, 15)], hAlign="LEFT")
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), DARK), ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                           ("TOPPADDING", (0, 0), (-1, -1), 6), ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
                           *[("BOX", (c, 0), (c, 0), 0.7, SOFT) for c in (1, 3, 5, 6)]]))
    return t


def problems(rows):
    t = Table([[Paragraph(a, CELLB), Paragraph(b, CELL)] for a, b in rows], colWidths=[52 * mm, W - 52 * mm])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LINEABOVE", (0, 0), (-1, -1), 0.6, LINE),
                           ("LEFTPADDING", (0, 0), (-1, -1), 0), ("TOPPADDING", (0, 0), (-1, -1), 5),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 7)]))
    return t


def footer(c, doc):
    c.setFont("B", 9)
    c.setFillColor(SOFT)
    c.drawString(20 * mm + 6, 11 * mm, "NDIV: playing together with Radmin VPN")
    c.drawRightString(A4[0] - 20 * mm - 6, 11 * mm, "Page %d of 2" % doc.page)


LINK = '<link href="https://www.radmin-vpn.com/" color="#0B6E8F"><u>www.radmin-vpn.com</u></link>'
story = [
    Paragraph("Play NDIV with friends using a VPN", TITLE),
    Spacer(1, 4),
    Paragraph("Use this guide if your friends cannot join your game and opening the ports on your router did not help. "
              "You do not need to change your router.", LEAD),
    Spacer(1, 10),
    box("<b>How it works.</b> Radmin VPN is a free Windows program. It connects your PCs as if they were in the same house. "
        "One player is the <b>host</b>. Everyone, including the host, must install it."),
    Spacer(1, 14),
    steps("1. Install Radmin VPN", "Everyone does this.", [
        "Go to " + LINK + " and download the program. Only use this website.",
        "Install it and open it.",
        "Your VPN address is at the top of the window. It starts with <b>26.</b>",
    ]),
    steps("2. Make a network", "Only the host does this.", [
        "Press <b>Create network</b>.",
        "Type a <b>Network name</b> and a <b>Password</b>. Make up a new password. Do not use one from another account.",
        "Press <b>Create</b>.",
        "Send your friends three things: the network name, the password, and your VPN address (26.x.x.x).",
    ]),
    steps("3. Join the network", "Every friend does this.", [
        "Press <b>Join network</b>.",
        "Type the <b>Network name</b> and <b>Password</b> from the host.",
        "Press <b>Join</b>. You should now see the host's PC in the list.",
    ]),
    PageBreak(),
    steps("4. Start the game", "Only the host does this. Keep Radmin VPN open.", [
        "In NDIV, open <b>MULTIPLAYER</b>, then <b>HOST SETTINGS</b>.",
        "Turn off <b>List this game publicly</b>. You do not need it with a VPN. Press <b>SAVE</b>, then <b>CLOSE</b>.",
        "Press <b>HOST WING</b>. If Windows asks about the firewall, allow both private and public networks.",
        "Wait in the lounge for your friends.",
    ]),
    steps("5. Join the game", "Every friend does this. Keep Radmin VPN open.", [
        "In NDIV, open <b>MULTIPLAYER</b>, then <b>JOIN WING</b>.",
        [Paragraph("Press <b>ADD SERVER</b>. In <b>ADDRESS</b>, type the host's VPN address. Leave <b>PORT</b> as 7777. "
                   "Press <b>SAVE</b>.", BODY), Spacer(1, 4), add_server_bar(), Spacer(1, 3),
         Paragraph("This is an example. Use your host's address.", WHO)],
        "When the server says <b>ONLINE</b>, press <b>JOIN</b>. Next time it will still be in your list.",
    ]),
    Paragraph("If it does not work", HEAD),
    Spacer(1, 5),
    problems([
        ("The server says OFFLINE", "Check that the host is in the lounge and that everyone has Radmin VPN open. Check the address: "
         "it must be the host's 26. address. Then press REFRESH."),
        ("It is still OFFLINE", "On the host's PC, open the Start menu and search for <b>Allow an app through Windows Firewall</b>. "
         "Press <b>Change settings</b>, find NDIV, and tick both <b>Private</b> and <b>Public</b>. If NDIV is not there, press "
         "<b>Allow another app</b> and choose NDIV.exe. If you use another antivirus, allow NDIV and Radmin VPN there too."),
        ("It says MISMATCH", "Everyone needs the same version of NDIV."),
        ("The game is slow or jumps", "If Radmin VPN shows <b>Relay/TCP</b> next to a friend, it could not connect your PCs directly, "
         "so the game may lag. Try a different player as the host."),
    ]),
    Spacer(1, 8),
    box("<b>Stay safe.</b> Only share the network name and password with people you trust, because everyone in the network can "
        "reach your PC. Turn Radmin VPN off when you finish playing."),
]

os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
SimpleDocTemplate(OUT, pagesize=A4, leftMargin=20 * mm, rightMargin=20 * mm, topMargin=16 * mm, bottomMargin=18 * mm,
                  title="Play NDIV with friends using a VPN", author="NDIV").build(story, onFirstPage=footer, onLaterPages=footer)
print("wrote", OUT)
