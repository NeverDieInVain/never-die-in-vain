"""The resupply modules' voice script (scripts/resupply.gd): writes data/radio_lines_resupply.json
(st_rs_* radio lines) and adds Kuze's briefing lines sj_b_resupply (and sj_b_resupply_conv: the same
exit with no artillery, the convoy alone) to data/briefing_lines.json.

    python tools/sortie/gen_resupply_lines.py

Speakers (data/radio_lines.json): CP, FD (the corps artillery's fire direction), FP (the frame's crew
chief: the FARP crew's voice), 01 (the SL), 02, 03. All high-stress combat delivery: fast, urgent,
shouted over engines and gunfire. No line names a callsign (free-form takes: tools/voice/lines.mjs),
but st_rs_01_team, a CALL to two of the flight ("to": "pair": the game puts "Taka-4, Taka-2," in front
of its body; its body: node tools/voice/callsigns.mjs bodies st_rs_01_team; a generated SL's take is
the pool's sl_team category, tools/voice/pilotgen.mjs);
the Japanese is what's recorded ("say" where v3 misreads the kanji), the English is the subtitle.
Record: STABILITY=0 node tools/voice/lines.mjs --prefix st_rs_ ; QC: node tools/voice/lines_qc.mjs
--tone "..." <ids> (Gemini); Kuze: node tools/voice/briefing.mjs sj_b_resupply.
"""
import io
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
L = {}

KANA = [("補給弾", "ほきゅうだん"), ("全機", "ぜんき"), ("奴ら", "やつら"), ("砲兵", "ほうへい"), ("弾薬", "だんやく"), ("推進剤", "すいしんざい"), ("補給", "ほきゅう"),
        ("輸送隊", "ゆそうたい"), ("再装填", "さいそうてん"), ("給弾", "きゅうだん"), ("架台", "かだい"), ("弾倉", "だんそう"), ("落下傘", "らっかさん"),
        ("補給弾", "ほきゅうだん"), ("防衛線", "ぼうえいせん"), ("照射", "しょうしゃ"), ("一分", "いっぷん"), ("二分", "にふん"), ("四十秒", "よんじゅうびょう"),
        ("撃て", "うて"), ("射撃自由", "しゃげきじゆう"), ("全滅確認", "ぜんめつかくにん"), ("時間切れ", "じかんぎれ"), ("待機", "たいき"), ("弾着", "だんちゃく"), ("容器", "ようき"), ("満タン", "まんたん")]


def say_of(ja):
    s = ja
    for a, b in KANA:
        s = s.replace(a, b)
    return s if s != ja else None


def add(i, speaker, tags, ja, en, **kw):
    assert i not in L, i
    d = {"speaker": speaker, "tags": tags, "ja": ja, "en": en}
    sy = say_of(ja)
    if sy:
        d["say"] = sy
    d.update(kw)
    L[i] = d


URG = "[urgent] [shouting] [fast]"
# --- CP: the convoy
add("st_rs_cp_convoy", "CP", "[urgent] [crisp] [fast] [commanding]",
    "補給輸送隊が出た！再装填架台を積んでいる、二分で着く！道を空けておけ！",
    "Supply convoy is rolling! Reloading frame aboard, two minutes out! Keep that road clear!", pace=1.12)
add("st_rs_cp_convoy_1min", "CP", "[urgent] [crisp] [fast]",
    "輸送隊、あと一分！お前たちの後ろの道を上がってくる！",
    "Convoy one minute out! Coming up the road behind you!", pace=1.12)
add("st_rs_cp_convoy_hit", "CP", "[alarmed] [shouting] [fast] [urgent]",
    "輸送隊が道路上で襲われている！誰か戻れ、トラックを守れ！",
    "The convoy's under attack on the road! Somebody get back there, cover those trucks!", pace=1.15)
add("st_rs_cp_truck_lost", "CP", "[tense] [urgent] [fast]",
    "トラックを一台失った！補給は足りなくなるぞ！",
    "We've lost a truck! The load's going to be short!", pace=1.12)
add("st_rs_cp_convoy_lost", "CP", "[grim] [urgent] [clipped]",
    "輸送隊は全滅した。補給はない。手持ちの弾で戦え！",
    "The convoy's gone. There's no resupply. Fight with what you've got!", pace=1.08)
# --- the frame's crew chief
add("st_rs_fp_frame_up", "FP", "[shouting over engines] [fast] [gruff]",
    "架台、展開完了！一機ずつ入れ！中に立って動くな、あとはこっちでやる！",
    "Frame's up! One machine at a time! Walk in, stand still, we do the rest!", pace=1.15, max_gap=0.12)
add("st_rs_fp_next", "FP", "[shouting over engines] [fast] [gruff]",
    "よし、出ろ出ろ！次の機体、入れ！",
    "Done, clear the bay! Next machine, in!", pace=1.18, max_gap=0.1)
add("st_rs_fp_empty", "FP", "[shouting] [fast] [gruff] [frustrated]",
    "もう何も残ってない！撤収するぞ！",
    "That's everything we had! We're packing up!", pace=1.15, max_gap=0.12)
add("st_rs_fp_hit", "FP", "[panicked] [shouting over gunfire] [fast]",
    "撃たれてる！奴らがすぐそこだ、急いでくれ！",
    "We're taking fire! They're right on top of us, hurry it up!", pace=1.2, max_gap=0.1, bed="gunfire")
# --- the guns and CP: the drop
add("st_rs_cp_drop_warn", "CP", "[urgent] [crisp] [fast] [commanding]",
    "補給弾、四十秒後に発射！落下傘で降りてくる、レーザー級を潰しておけ、焼かれるぞ！",
    "Supply rounds in forty seconds! They come down on chutes. Clear the Laser-class or they'll burn them!", pace=1.15, salt="2")  # (Gemini QC: the first take had a stray syllable at the end)
add("st_rs_fd_drop_shot", "FD", "[shouting] [fast] [crisp]",
    "射撃指揮所より、補給弾、発射！落下傘は高度三百で開く！",
    "Fire direction: supply rounds, shot, over! Chutes open at three hundred!", pace=1.12, max_gap=0.12)
add("st_rs_cp_drop_lased", "CP", "[alarmed] [urgent] [shouting]",
    "補給容器が照射されている！レーザー級を黙らせろ、弾を捨てているようなものだ！",
    "They're lasing the canisters! Shut those Laser-class up, we're throwing ammo away!", pace=1.15)
add("st_rs_cp_drop_wide", "CP", "[tense] [urgent] [fast]",
    "一つ大きく外れた！取りに行くしかないぞ！",
    "One came down wide! You'll have to go and get it!", pace=1.12)
# The guns hold the supply rounds while the wave's Laser-class live (resupply.drop "clear", "max_hold" 120 s):
# CP says so, reminds them halfway, and calls it when they're down (or the time's up).
add("st_rs_cp_guns_holding", "CP", "[urgent] [commanding] [shouting] [fast]",
    "砲兵は補給弾を待機させている！レーザー級がまだ生きている、叩き落とせ！",
    "Guns are holding the supply rounds! Laser-class still up! Take them down!", pace=1.15)
# The wave's own Laser-class come out with it (the Developer's LASERJAGD notes 2026-10-21 #9 / #10: "laser ceiling
# even though we've just killed the laser class", "she's saying laser class are still up? what?": the hold wave's
# two were there all along, holding the ceiling after THE SKY IS OPEN, and nobody had said a word of them). Now they
# lurk till the wave comes on (exit_rs_fight's "unlurk") and CP calls them as it does.
add("st_rs_cp_wave_lasers", "CP", "[urgent] [shouting] [fast] [alarmed]",
    "波の中に新手のレーザー級、二体だ！天井がまた下がった！奴らを落とせ！",
    "Fresh Laser-class in the wave, two of them! The ceiling's down again! Take them down!", pace=1.15)
# The emergency supply salvo called again (Resupply.request_drop, key 6: one a sortie; the Developer's LASERJAGD
# notes 2026-10-22 #19).
add("st_rs_cp_req_none", "CP", "[urgent] [stern] [fast]",
    "駄目だ！補給弾はもう撃った。手持ちで戦え！",
    "Negative! You've had your supply rounds. Fight with what you've got!", pace=1.15)
add("st_rs_cp_guns_reminder", "CP", "[urgent] [tense] [fast] [commanding]",
    "砲兵はまだ待っている！あと一分だ、それを過ぎたらレーザー級がいても撃つぞ！",
    "Guns are still holding! One more minute, then they fire, Laser-class or not!", pace=1.15)
add("st_rs_cp_guns_free", "CP", "[shouting] [excited]",
    "レーザー級、全部落ちた！砲兵、撃てぇ！容器が来るぞ！",
    "Laser-class down! Guns free! Canisters inbound!", pace=1.2, salt="3")  # (Gemini QC: the first two takes were flat)
add("st_rs_cp_guns_timeout", "CP", "[grim] [urgent] [fast] [clipped]",
    "時間切れだ！補給弾を撃ち込む、レーザー級がいてもだ！焼かれる前に拾え！",
    "Out of time! Supply rounds going in, Laser-class or not! Grab them before they burn!", pace=1.15)
add("st_rs_cp_drop_none", "CP", "[grim] [bitter] [clipped]",
    "全部焼かれた。砲兵が出せるのはここまでだ。",
    "Every canister burned. That's all the guns can spare.", pace=1.05)
# --- the flight
add("st_rs_01_frame", "01", "[shouting] [commanding] [fast]",
    "架台が立った！一機ずつ交代で入れ！残りは援護！",
    "Frame's up! Rotate through it, one at a time! The rest of you, cover them!")
add("st_rs_01_escort", "01", "[shouting] [commanding] [urgent]",
    "輸送隊がやられる！スリー、トラックの援護に回れ！",
    "They're hitting the convoy! Three, get back and cover the trucks!")
# (the hunt team: the guns hold the supply rounds for the hold wave's Laser-class; the SL keeps the line
# and sends the player and one wingman after them: "Four, Two, take those Laser-class, we'll hold here!")
add("st_rs_01_team", "01", "[shouting] [commanding] [urgent]",
    "レーザー級を叩いて！ここは私たちが持たせる！",
    "take those Laser-class, we'll hold here!", to="pair", body="gen", say="レーザーきゅうを叩いて！ここは私たちが持たせる！")
add("st_rs_01_drop", "01", "[shouting] [urgent] [fast]",
    "補給容器、着地！確保しろ！周りに気をつけて！",
    "Canister's down! Secure it! Watch your surroundings!")
add("st_rs_01_drop_beta", "01", "[alarmed] [shouting] [fast]",
    "奴ら、補給容器に向かってる！先に取れ！",
    "They're going for the drop! Get there first!")
add("st_rs_02_reloaded", "02", "[panting] [determined] [fast]",
    "再装填完了！戦線に戻る！",
    "Reloaded! I'm back in!")
add("st_rs_03_reloaded", "03", "[panting] [excited] [shouting]",
    "弾倉も推進剤も満タン！行ける！",
    "Full mags, full tanks! Let's go!")
add("st_rs_03_burned", "03", "[angry] [shouting] [frustrated]",
    "容器が焼かれた！ちくしょう！",
    "They burned the canister! Damn it!")

out = {"_doc": "Resupply (scripts/resupply.gd, docs/sortie_modules.md RESUPPLY): the supply convoy and its reloading frame, the artillery-delivered supply drop. Written by tools/sortie/gen_resupply_lines.py (edit that, re-run it). Speakers: CP, FD (the guns), FP (the frame's crew chief), 01 (the SL), 02, 03. High-stress combat delivery throughout. Record: STABILITY=0 node tools/voice/lines.mjs --prefix st_rs_.",
       "lines": L}
with io.open(os.path.join(ROOT, "data", "radio_lines_resupply.json"), "w", encoding="utf-8", newline="\n") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
    f.write("\n")

# Kuze's briefing line for LASERJAGD's EXIT: RESUPPLY FORWARD.
bp = os.path.join(ROOT, "data", "briefing_lines.json")
raw = io.open(bp, encoding="utf-8", newline="").read()
b = json.loads(raw)
line = {"id": "sj_b_resupply", "speaker": "HQ", "tags": "[cold] [curt] [grim]",
        "ja": "爆撃機は出ない。防衛線まで戻り、陣地を守れ。交代は遅れる。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込む。どちらも当てにするな。トラックは狙われ、容器はレーザー級に焼かれる。補給の間、お前たちは止まっている。それを忘れるな。",
        "en": "No bombers. Fall back to the line and hold it, and relief will be late. A supply convoy brings a reloading frame up behind you, and the guns will fire supply canisters onto your position. Count on neither. The trucks will be hunted and the Laser-class will burn the canisters. While you reload, you are standing still. Remember that."}
sy = say_of(line["ja"].replace("爆撃機", "ばくげきき").replace("レーザー級", "レーザーきゅう").replace("交代", "こうたい"))
line["say"] = sy or line["ja"].replace("爆撃機", "ばくげきき")
ids = [x["id"] for x in b["lines"]]
if "sj_b_resupply" in ids:
    b["lines"][ids.index("sj_b_resupply")] = line
else:
    b["lines"].append(line)
# ... and with ARTILLERY none (exit_resupply's "with" arty:none): no guns, so no canisters: the convoy alone.
conv = {"id": "sj_b_resupply_conv", "speaker": "HQ", "tags": "[cold] [curt] [grim]",
        "ja": "爆撃機は出ない。防衛線まで戻り、陣地を守れ。交代は遅れる。砲がない以上、補給は輸送隊だけだ。後方から再装填架台を運んでくる。当てにするな。トラックは狙われる。補給の間、お前たちは止まっている。それを忘れるな。",
        "en": "No bombers. Fall back to the line and hold it, and relief will be late. With the guns gone, the only supply is a convoy: it brings a reloading frame up behind you. Don't count on it. The trucks will be hunted. While you reload, you are standing still. Remember that.",
        "say": "ばくげききは出ない。ぼうえいせんまで戻り、陣地を守れ。こうたいは遅れる。ほうがない以上、ほきゅうはゆそうたいだけだ。後方からさいそうてんかだいを運んでくる。当てにするな。トラックは狙われる。ほきゅうのあいだ、お前たちは止まっている。それを忘れるな。"}
ids = [x["id"] for x in b["lines"]]
if "sj_b_resupply_conv" in ids:
    b["lines"][ids.index("sj_b_resupply_conv")] = conv
else:
    b["lines"].insert(ids.index("sj_b_resupply") + 1, conv)
nl = "\r\n" if "\r\n" in raw else "\n"
txt = json.dumps(b, ensure_ascii=False, indent=2)  # (the file's own layout: a round trip is byte-identical)
with io.open(bp, "w", encoding="utf-8", newline="") as f:
    f.write(txt.replace("\n", nl) + nl)
# A generated SL's take of the hunt-team call (data/pilot_pool.json: the bark set's "sl_team" category,
# a body after two wing-slot callsigns, recorded by every pool voice: tools/voice/pilotgen.mjs record
# --only lines --cats sl_team; the game's st_rs_01_team maps to it). As text, in place: the pool's own
# layout (hand-wrapped arrays) is left exactly as it is.
pp = os.path.join(ROOT, "data", "pilot_pool.json")
praw = io.open(pp, encoding="utf-8", newline="").read()
pnl = "\r\n" if "\r\n" in praw else "\n"
ptxt = praw.replace("\r\n", "\n")
team = {"tags": "[shouting] [commanding] [urgent]", "ja": "レーザー級を潰せ！ここは持たせる！",
        "en": "take those Laser-class, we'll hold here!", "to": "pair", "say": "レーザーきゅうをつぶせ！ここはもたせる！"}
block = '  "sl_team.a": ' + json.dumps(team, ensure_ascii=False, indent=1).replace("\n", "\n  ") + ",\n"
start = ptxt.find('\n  "sl_team.a": {')
if start >= 0:
    end = ptxt.find("\n  },\n", start) + len("\n  },\n")
    ptxt = ptxt[:start + 1] + block + ptxt[end:]
else:
    at = ptxt.find('\n  "sl_lzg_3.a": {')
    ptxt = ptxt[:at + 1] + block + ptxt[at + 1:]
mp = '  "st_rs_01_team": {\n   "cat": "sl_team"\n  },\n'
if '"st_rs_01_team"' not in ptxt:
    at = ptxt.find('\n "map": {\n') + len('\n "map": {\n')
    ptxt = ptxt[:at] + mp + ptxt[at:]
assert json.loads(ptxt)["lines"]["sl_team.a"]["to"] == "pair"
with io.open(pp, "w", encoding="utf-8", newline="") as f:
    f.write(ptxt.replace("\n", pnl))
print("wrote %d lines, briefing sj_b_resupply, sj_b_resupply_conv, pool sl_team.a" % len(L))
