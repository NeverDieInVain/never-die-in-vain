"""THE WING'S STAND-INS for six missions' wing lines (wingvoice, the Developer 2026-12-21: "Record every voice").

A generated pilot in slot 01-04 says a story line (st_*) only through data/pilot_pool.json "map" (scripts/pilot_radio.gd
line_for): with no map entry it says nothing, and with a generic one it says a generic bark (HORDE's "All Taka units, weapons
free..." came out as any weapons_free take). The 82 wing lines of HIVE BEACH: HORDE, INCURSION: KUNIHARA, DOGFIGHT ARENA /
INTERCEPT, CULLING OPERATION: THE LINE, and the mothballed CULLING OPERATION and LASERJAGD: DEEP STRIKE (their lines are still in
data/radio_lines_cull.json / _strike.json) had no take at all (the gate's audit_radio_audio, 2026-12-21).

Each line becomes its own pool category, its id without "st_" (st_hh_01_beach -> hh_01_beach), with ONE take, hh_01_beach.a:
the line's own words for every voice (no gender split, no personality takes; THE SEAWALL's sw_0N_* the same way,
tools/sortie/gen_seawall_lines.py). The map points the story id at it; a line that had a generic stand-in keeps that as the
"alt" (a voice without the new take falls back to it).

The Japanese: the radio line's meaning (its "en" is the subtitle, unchanged), re-worded where it read as one gender (わ / のよ /
なさい, ぜ / かよ / 見ろよ) so it works from a man or a woman, natural military radio; GPT checked every line and picked its one
eleven_v4 tag from the scene (room kurenai-recast-tags, 2026-12-21), tempered by the v4 restraint: orders, contacts, en route
[tense] / [calm]; none of these is loud. v4_say: the same line with only the words v4 misreads in kana (names, いっき, ベータ).
The subtitle writes BETA in Latin letters, v4_say ベータ. A trailing "……" ends on 。 in v4_say (v4_text.mjs would make it ！).

Record: node tools/voice/wing_pool.mjs (every pool voice with a bank; kana voices say タカ as たか). This script only writes
the pool's lines and map: python tools/sortie/gen_wing_pool_lines.py
"""
import json
import os
import re
from collections import OrderedDict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = ["radio_lines_cull.json", "radio_lines_horde.json", "radio_lines_incursion.json", "radio_lines_intercept.json",
       "radio_lines_line.json", "radio_lines_strike.json"]

# id -> (ja, v4 tag, v4_say or None)
W = OrderedDict([
    # CULLING OPERATION (mothballed 2026-11-27; scripts/sortie_hunt.gd still says them in a "cull" hunt)
    ("st_cl_01_drop", ("タカ小隊、群れの中に降りる！互いに援護して、撃ち続けろ！", "[tense]", None)),
    ("st_cl_01_drop_lasers", ("この群れにはレーザー級がいる。低く飛べ！下から潜り込んで、レーザー級を先に潰す！", "[tense]", None)),
    ("st_cl_01_drop_wall", ("正面には出るな！横と後ろから撃て。そこなら装甲が薄い！", "[tense]", None)),
    ("st_cl_01_wall", ("了解、壁はこっちで止める！全機、私に続け！", "[tense]", None)),
    ("st_cl_01_help", ("シデン、持ちこたえろ！今行く！", "[tense]", "しでん、持ちこたえろ！今行く！")),
    # HIVE BEACH: HORDE
    ("st_hh_01_beach", ("タカ全機、兵器使用自由。奴らは浜一帯に広がってる。真ん中には飛び込むな。外側から削って、足を止めずに動き続けろ。", "[tense]", None)),
    ("st_hh_02_columns", ("平原からまだ降りてくる！何列もの縦隊で、全部こっちに向かってる！", "[tense]", "へいげんからまだ降りてくる！何列もの縦隊で、全部こっちに向かってる！")),
    ("st_hh_03_columns", ("なら、斜面で迎え撃つ。海神のところに固まらせるな。", "[tense]", "なら、斜面で迎え撃つ。わだつみのところに固まらせるな。")),
    ("st_hh_01_secure", ("みんな、よくやった。少し息を整えろ。ここからは、奴らを上陸艇に近づけない。", "[relieved]", None)),
    ("st_hh_02_tanks", ("見て……浜に戦車が上がってる。本当に、やれるかもしれないって気がしてきた。", "[relieved]", None)),
    ("st_hh_03_tanks", ("気を抜くな。ハイヴはまだ、本気でこっちに気づいてもいない。", "[grim]", None)),
    ("st_hh_01_reload", ("聞いての通りだ。弾薬か推進剤が半分を切ってる機体は、補給ベイに入れ。急げ。", "[tense]", None)),
    ("st_hh_01_trench", ("タカ、私に続け。浜沿いに西へ、崖の下を抜けてあの溝に入る。私が言うまで、誰も上がるな。", "[tense]", None)),
    ("st_hh_02_trench", ("壁がこんなに高いなんて……峡谷の底を飛んでるみたいだ。", "[calm]", None)),
    ("st_hh_03_trench", ("見とれるのは後にしろ。上の連中に見つかったら、ここで終わりだ。", "[grim]", None)),
    ("st_hh_01_heavy_dead", ("全機、私のところに集まれ。陸軍がドリフトの入口へ前進する。私たちも同行する。", "[calm]", None)),
    ("st_hh_01_push", ("タカ、ここからは私たちが陸軍の目と牙だ。戦車から離れず、流れてくる奴らを寄せつけるな。", "[tense]", None)),
    ("st_hh_03_laser", ("光線級！門のそばから、まだ出てくる！低く飛べ！", "[tense]", None)),
    ("st_hh_02_laser", ("また光線級！トンネルから出てくる、すぐそこだ！", "[tense]", None)),
    ("st_hh_01_gate", ("跳躍モードで入口の周りを回れ。陸軍には何も近づけるな。", "[tense]", "ちょうやくモードで入口の周りを回れ。陸軍には何も近づけるな。")),
    ("st_hh_01_done", ("全機、私に続け。帰還する。", "[relieved]", None)),
    # INCURSION: KUNIHARA
    ("st_in_01_launch", ("タカ全機、私について街道を上がれ。第二小隊も同行する。", "[calm]", None)),
    ("st_in_02_city", ("国原の写真、見たことがある。街ができあがったばかりだったのに。", "[sad]", "くにはらの写真、見たことがある。街ができあがったばかりだったのに。")),
    ("st_in_03_city", ("じゃあ、なるべく壊さないようにしよう。", "[wry]", None)),
    ("st_in_01_ceiling", ("突破してきた中にレーザー級はいない。だが、上がれば前線のレーザー級に見られる。高度百メートル以下を飛べ。", "[calm]", None)),
    ("st_in_01_in", ("いた。街中に入り込んでる。タカ全機、兵器使用自由。広い道を使って、足を止めるな。", "[tense]", None)),
    ("st_in_01_two", ("これで二方向だ。近い群れから片づけろ。後ろに回り込まれるな。", "[tense]", None)),
    ("st_in_02_three", ("三方向から？いったい何体抜けてきたんですか？", "[nervous]", None)),
    ("st_in_01_three", ("数が多いのは分かってた。互いに離れすぎず、撃ち続けろ。", "[tense]", None)),
    ("st_in_01_closed", ("聞いての通りだ。ここで片をつける。", "[tense]", None)),
    ("st_in_03_done", ("ほら、見て。街はほとんど残ってる。", "[relieved]", None)),
    ("st_in_03_abort", ("まだ、あんなに残ってるのに……", "[grim]", "まだ、あんなに残ってるのに。")),
    # DOGFIGHT ARENA (INTERCEPT's lines; the mothballed INTERCEPT's own: hostile, ambush, human, why, hit_me, second, noise, runner)
    ("st_ic_01_in", ("了解。全機、低く飛べ。向こうも戦術機なら、こっちもレーダーに映ってるはずだ。", "[tense]", None)),
    ("st_ic_02_who", ("何者なんですか？こんなところで、何をしてるんですか？", "[nervous]", None)),
    ("st_ic_03_who", ("脱走兵だろう。もう負けたと思ってる連中だ。", "[grim]", None)),
    ("st_ic_02_who_b", ("それか、誰かの汚れ仕事か。", "[grim]", "それか、誰かのよごれ仕事か。")),
    ("st_ic_01_who", ("詮索はそこまで。何者だろうと、ここにいていい連中じゃない。", "[calm]", None)),
    ("st_ic_01_hostile", ("撃ってきた！全機、兵器使用自由！相手はBETAじゃない、戦術機だ。遮蔽物を使って、頭を使え！", "[tense]",
                          "撃ってきた！全機、兵器使用自由！相手はベータじゃない、戦術機だ。遮蔽物を使って、頭を使え！")),
    ("st_ic_01_ambush", ("待ち伏せだ！高台から来る！散開して、遮蔽物に入れ！", "[tense]", None)),
    ("st_ic_02_human", ("あの中に、人が乗ってるんですよね……", "[nervous]", "あの中に、人が乗ってるんですよね。")),
    ("st_ic_01_human", ("分かってる。だが、向こうは撃ってくる。迷えば死ぬ。", "[grim]", None)),
    ("st_ic_03_flank", ("右から一機、回り込んでくる！", "[tense]", "右からいっき、回り込んでくる！")),
    ("st_ic_02_flank", ("左！左の建物の陰に一機いる！", "[tense]", "ひだり！ひだりの建物の陰にいっきいる！")),  # (v4 said 左 as "sori")
    ("st_ic_04_flank", ("後ろだ、上から来る！", "[tense]", None)),
    ("st_ic_03_kill", ("一機撃墜！……落とした、んだよね。", "[grim]", "いっき撃墜！……落とした、んだよね。")),
    ("st_ic_02_kill", ("落とした！……くそっ。本当に、落としたんだ。", "[grim]", None)),
    ("st_ic_01_kill", ("一機撃墜。気を抜くな、まだいる！", "[tense]", "いっき撃墜。気を抜くな、まだいる！")),
    ("st_ic_01_why", ("だったら、なぜ撃ってくる！話がしたいなら降りてこい！", "[tense]", None)),
    ("st_ic_hit_me", ("被弾した！くそっ、あいつらの弾は重い！", "[tense]", None)),
    ("st_ic_01_second", ("増援だ！全機、背中を見せるな！", "[tense]", None)),
    ("st_ic_01_noise", ("よりによって……BETAが来る前に終わらせる！", "[tense]", "よりによって……ベータが来る前に終わらせる！")),
    ("st_ic_01_runner", ("逃がすか！私が追う。全機、続け！", "[tense]", None)),
    ("st_ic_01_after", ("……みんな、無事か。", "[calm]", None)),
    ("st_ic_02_after", ("BETAじゃなかった。人間だった。", "[sad]", "ベータじゃなかった。人間だった。")),
    ("st_ic_03_after", ("先に撃ってきたのは向こうだ。忘れろ。", "[grim]", None)),
    ("st_ic_01_after_b", ("忘れなくていい。でも今は、帰ろう。", "[gentle]", None)),
    # CULLING OPERATION: THE LINE
    ("st_lc_01_in", ("タカ全機、今日はレーザー級狩りじゃない。数を減らすのが仕事だ。波の先頭を叩いて、倒せるだけ倒す。低く飛べ。群れの中にはまだレーザー級がいる。", "[tense]", None)),
    ("st_lc_01_push1", ("数が減ってきた。タカ全機、前に出る。押し返せ。私から離れるな。", "[tense]", None)),
    ("st_lc_01_push2", ("まだ押せる。そのまま前へ出ろ。撃ち続けろ。", "[tense]", None)),
    ("st_lc_01_out", ("聞いての通りだ。タカ全機、離脱する。防衛線まで、低いまま戻れ。", "[tense]", None)),
    ("st_lc_03_out", ("二千体も倒して、まだあんなに残ってるなんて……", "[exhausted]", "二千体も倒して、まだあんなに残ってるなんて。")),
    # LASERJAGD: DEEP STRIKE (mothballed 2026-11-27)
    ("st_sk_01_in", ("タカ・ワン、了解。全機、地面すれすれを飛べ。光線級に姿を見せるな。", "[tense]", None)),
    ("st_sk_02_quiet", ("静かすぎる……誰もいない田舎が、こんなに気味悪いとは思わなかった。", "[nervous]", None)),
    ("st_sk_03_quiet", ("あの町、上岡だよね。去年の夏は、あそこに親戚がいたんだ。", "[sad]", "あの町、かみおかだよね。去年の夏は、あそこに親戚がいたんだ。")),
    ("st_sk_01_quiet", ("今は見ないで。前だけ見て。", "[gentle]", None)),
    ("st_sk_02_guns", ("砲弾だ！前線の砲が、まだここまで届いてる！", "[tense]", None)),
    ("st_sk_03_rockets", ("頭の上をロケット弾が越えていく！北の大群に落ちてる！", "[tense]", None)),
    ("st_sk_01_screen_done", ("遮蔽網、片づいた！全機、残弾を報告！", "[tense]", "しゃへいもう、片づいた！全機、残弾を報告！")),  # (v4: "shabii")
    ("st_sk_01_drop", ("了解、補給地点へ！コンテナの横に降りて止まれば開く！丸い方が燃料だ！", "[tense]", None)),
    ("st_sk_01_form", ("全機、私のところに集まれ！補給地点へは一緒に行く！", "[tense]", None)),
    ("st_sk_01_divert", ("陽動の間に降りる！ぐずぐずするな。必要な物を取ったら、すぐ離れろ！", "[tense]", None)),
    ("st_sk_01_drop_failed", ("……了解。弾を節約しろ。一発ずつ、確実に当てていけ。", "[grim]", None)),
    ("st_sk_01_lull", ("少し息を整えよう。ここなら奴らからは見えない。", "[calm]", None)),
    ("st_sk_02_lull", ("これで半分は終わった、ってことですよね？", "[relieved]", None)),
    ("st_sk_03_lull", ("残りの半分は、あの大群の中だけどね。", "[wry]", None)),
    ("st_sk_01_lull_b", ("だから今のうちに休んでおけ。中に入ったら、止まった瞬間に終わりだ。", "[grim]", None)),
    ("st_sk_02_lull_b", ("分かってます。……生きて帰れたら、何か甘いものが食べたいな。", "[gentle]", None)),
    ("st_sk_01_horde", ("全機、聞いての通りだ！足を止めるな。狙うのはレーザー級だけ！突入する！", "[tense]", None)),
    ("st_sk_01_late", ("一分……了解。全機、動き続けろ。推進剤は節約しろ。", "[tense]", None)),
    ("st_sk_02_late", ("早く……後ろから来てる！", "[nervous]", None)),
    ("st_sk_01_payoff", ("……見て。あそこが、北の平地だった場所だ。", "[calm]", None)),
    ("st_sk_01_moved", ("遠回りか……了解。全機、推進剤の残量を確認しろ。", "[grim]", None)),
])
# The generic stand-ins these lines had before (data/pilot_pool.json map, by hand for HORDE, tools/sortie/gen_line.py for THE
# LINE): kept as the "alt".
ALT = {
    "st_hh_01_beach": "weapons_free", "st_hh_02_columns": "more", "st_hh_03_columns": "engage", "st_hh_01_secure": "relief",
    "st_hh_02_tanks": "relief", "st_hh_03_tanks": "gripe_reply", "st_hh_01_reload": "lull", "st_hh_01_trench": "intro_lead",
    "st_hh_02_trench": "quiet", "st_hh_03_trench": "gripe_reply", "st_hh_01_heavy_dead": "sl_move", "st_hh_01_push": "sl_hold",
    "st_hh_03_laser": "in_sight", "st_hh_02_laser": "in_sight", "st_hh_01_gate": "sl_hold", "st_hh_01_done": "home",
    "st_lc_01_in": "sl_move", "st_lc_01_push1": "sl_move", "st_lc_01_push2": "sl_move", "st_lc_01_out": "sl_recall",
    "st_lc_03_out": "relief",
}


def cat_of(sid):
    return sid[3:]  # (st_hh_01_beach -> hh_01_beach)


def build():
    radio = {}
    for f in SRC:
        radio.update(json.load(open(os.path.join(ROOT, "data", f), encoding="utf-8"))["lines"])
    lines, pmap = OrderedDict(), OrderedDict()
    for sid, (ja, tag, say) in W.items():
        r = radio[sid]
        assert str(r.get("speaker")) in ("01", "02", "03", "04"), sid
        e = OrderedDict(tags=r.get("tags", ""), ja=ja, en=r["en"], v4_tag=tag, v4_loud=False)
        if say and say != ja:
            e["v4_say"] = say
        lines["%s.a" % cat_of(sid)] = e
        m = OrderedDict(cat=cat_of(sid))
        if sid in ALT:
            m["alt"] = ALT[sid]
        pmap[sid] = m
    return lines, pmap


def write(lines, pmap):
    # (pilot_pool.json is hand-formatted: entries inserted / replaced as text, as gen_seawall_lines.py does)
    pp = os.path.join(ROOT, "data", "pilot_pool.json")
    raw = open(pp, encoding="utf-8").read()
    nl = "\r\n" if "\r\n" in raw else "\n"
    body = raw.replace("\r\n", "\n")
    for k in pmap:  # the old map entry: one line or several, with its comma (or the map's last, with the comma before it)
        b2 = re.sub(r'\n  "%s": \{[^}]*\},' % re.escape(k), "", body)
        if b2 == body:
            b2 = re.sub(r',\n  "%s": \{[^}]*\}(?=\n \})' % re.escape(k), "", body)
        body = b2
    for k in lines:
        body = re.sub(r',\n  "%s": \{\n(?:   [^\n]*\n)*?  \}(?=,\n|\n \})' % re.escape(k), "", body)
    i = body.index('\n "map": {') + len('\n "map": {')
    body = body[:i] + "".join('\n  "%s": %s,' % (k, json.dumps(v, ensure_ascii=False)) for k, v in pmap.items()) + body[i:]
    j = body.index('\n },\n "map": {')
    body = body[:j] + "".join(",\n  %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False, indent=1).replace("\n", "\n  ").replace('\n   }', '\n  }'))
                              for k, v in lines.items()) + body[j:]
    chk = json.loads(body)
    assert all(chk["map"].get(k) == dict(v) for k, v in pmap.items()) and all(chk["lines"].get(k) == dict(v) for k, v in lines.items())
    with open(pp, "w", encoding="utf-8", newline="") as f:
        f.write(body.replace("\n", nl))
    print(len(lines), "pool stand-ins,", sum(1 for v in pmap.values() if "alt" in v), "with the old generic stand-in as alt")


if __name__ == "__main__":
    write(*build())
