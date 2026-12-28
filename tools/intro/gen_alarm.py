# THE ALARM (the Developer 2026-11-09): the mission straight after the new intro's klaxon. FIREFLIES' day from Kurenai's class:
# the briefing, the hangar, north up the valley's east side through two packs, the Laser-class open up (the same group that
# shoots Hotaru down), a small hunt for them, too late, back to the Minamida line. Route drawn on terrain v3 and approved:
# docs/missions/the_alarm/route_draft.png.
# Writes data/missions/story_alarm.json, the st_al_* lines into data/radio_lines_story02.json, the al_b* lines into
# data/briefing_lines.json. Voices: node tools/voice/lines.mjs --prefix st_al_ ; node tools/voice/briefing.mjs al_b1 ... al_b5
import json, os, random, re, tempfile
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

LASER_AT = [1500.0, -9400.0]  # FIREFLIES' own Laser-class group (story_01 formation 2)
POINTS = {
    "o1": [2300.0, 9000.0], "o2": [1900.0, 6500.0], "o3": [1500.0, 4300.0], "p1_app": [1250.0, 1800.0],
    "p1": [850.0, -700.0],
    "o5": [1050.0, -2600.0], "p2_app": [1300.0, -3700.0],
    "p2": [1450.0, -4800.0],
    "e1": [2500.0, -6300.0], "e2": [3000.0, -7700.0], "e3": [2850.0, -9050.0],
    "lz_group": LASER_AT,
    "h1": [1150.0, -10650.0], "h2": [-50.0, -10300.0], "h3": [-650.0, -8700.0], "h4": [-450.0, -6500.0], "h5": [300.0, -4300.0],
    "h6": [150.0, -1800.0], "h7": [550.0, 1200.0], "h8": [1150.0, 4300.0], "h9": [1500.0, 6200.0], "line": [1500.0, 7100.0],
    "depot": [-6400.0, -13350.0], "home": "pad",
}

GROUPS = {"pack1": 0, "pack2": 1, "lasers": 2, "screen": 3}
FORM = []
MIX_A = {"tank": 0.7, "warrior": 0.27, "grappler": 0.02, "destroyer": 0.01}
MIX_B = {"tank": 0.62, "warrior": 0.3, "grappler": 0.06, "destroyer": 0.02}


def thin(nest, cells, each, mix):  # (MISSION_RULES 3.6: BEACHHEAD's thin layer)
    for x, z, rx, rz in cells:
        FORM.append({"wx": x, "z": z, "rx": rx, "rz": rz, "count": each, "nest": nest, "asleep": True, "drift": 0.0, "mix": mix})


def scatter(nest, n, box, total, mix, seed, r=(110.0, 85.0), avoid=()):  # (its denser packs: seeded, at least 260 m apart)
    rng = random.Random(seed)
    x0, x1, z0, z1 = box
    got = []
    tries = 0
    while len(got) < n and tries < 4000:
        tries += 1
        p = (rng.uniform(x0, x1), rng.uniform(z0, z1))
        if all((p[0]-q[0])**2 + (p[1]-q[1])**2 >= 260.0**2 for q in got) and all((p[0]-q[0])**2 + (p[1]-q[1])**2 >= q[2]**2 for q in avoid):
            got.append(p)
    w = [rng.uniform(0.6, 1.4) for _ in got]
    k = total / sum(w)
    for p, v in zip(got, w):
        FORM.append({"wx": round(p[0], 1), "z": round(p[1], 1), "rx": r[0] * rng.uniform(0.8, 1.25), "rz": r[1] * rng.uniform(0.8, 1.25),
                     "count": max(6, int(v * k)), "nest": nest, "asleep": True, "drift": 0.0, "mix": mix})


# the two packs on the way north: where the BETA's flank reaches the valley floor, and the mouth of the Ishida side valley
thin(0, [(850.0, -800.0, 480.0, 240.0), (300.0, -1250.0, 420.0, 260.0)], 60, MIX_A)
scatter(0, 4, (150.0, 1450.0, -1500.0, -250.0), 190, MIX_A, 41)
thin(1, [(1500.0, -4900.0, 520.0, 260.0), (2150.0, -4450.0, 420.0, 240.0)], 70, MIX_B)
scatter(1, 5, (800.0, 2500.0, -5500.0, -4250.0), 240, MIX_B, 42)
# the mini-LASERJAGD: three small knots of Laser-class (eight in all), the herd screening them (2-5 Destroyer-class)
for x, z, n, lz in ((1500.0, -9400.0, 3, 16), (1180.0, -9720.0, 3, 14), (1840.0, -9740.0, 2, 12)):
    FORM.append({"wx": x, "z": z, "rx": 55.0, "rz": 45.0, "count": lz, "lasers": n, "laser_spread": 45.0, "nest": 2, "asleep": True, "drift": 0.0, "mix": {"tank": 1.0}})
thin(3, [(1500.0, -9500.0, 700.0, 480.0), (900.0, -10000.0, 520.0, 300.0), (2250.0, -9300.0, 420.0, 300.0)], 55, {"tank": 0.69, "grappler": 0.26, "destroyer": 0.0, "warrior": 0.05})
scatter(3, 5, (500.0, 2600.0, -10350.0, -8750.0), 230, {"tank": 0.68, "grappler": 0.25, "destroyer": 0.017, "warrior": 0.053}, 43, avoid=[(1500.0, -9400.0, 240.0), (1180.0, -9720.0, 240.0), (1840.0, -9740.0, 240.0)])

# ---------------------------------------------------------------- the radio
LINES = {
    # the hangar
    "st_al_cp_board": ("CP", "[urgent] [clipped]", "全機、搭乗急げ。これは演習ではない。繰り返す、演習ではない。", "All machines, board immediately. This is not a drill. I say again, this is not a drill."),
    "st_al_c6_lift": ("C6", "[nervous] [fast]", "うちの機体、ちゃんと動くよね。お願いだから、今日だけは機嫌よくしててよ。", "Come on, please start. Just today, be good for me today."),
    "st_al_c8_hands": ("C8", "[nervous] [quiet]", "あの……手が、震えてて……スイッチが、うまく押せません。", "Um... my hands are shaking. I can't... I can't get hold of the switches."),
    "st_al_c7_hands": ("C7", "[warm] [calm]", "時雨、ゆっくり息して。順番にやれば、ちゃんとできるから。", "Breathe, Shigure. One switch at a time. You know them all better than any of us."),
    "st_al_03_loud": ("03", "[tense] [forced cheer]", "ほら、シミュレーターと同じだって。同じ、だよね？", "It's the same as the simulator. It's the same, right?"),
    "st_al_02_same": ("02", "[deadpan] [quiet]", "シミュレーターには、弾薬の匂いはなかったけどね。", "The simulator didn't smell of ammunition."),
    "st_al_ku_form": ("KU", "[shouting] [furious] [out of breath]", "全機、続け！ 遅れるな！", "All machines, on me! Don't fall behind!"),
    "st_al_cp_doors": ("CP", "[stern] [clipped]", "ハンガー扉、開放。滑走路は全機に開放する。", "Hangar doors opening. The runway's yours."),
    "st_al_ku_launch": ("KU", '[shouting] [furious] [out of breath]', '発進！ 高度を保って北へ！ 遅れるな！', "Launching! North, and hold your height! Don't fall behind!"),
    # north
    "st_al_01_breathe": ("01", "[focused] [firm]", "みんな、訓練通りでいいからね。新入り、私の横から離れないで。", "Just do what we've trained, everybody. New kid, stay right beside me."),
    "st_al_c5_ele": ("C5", "[elegant] [firm]", "第二分隊、大尉の後ろへ。小枯さん、騒がないで。", "Second element, behind the Captain. Kogarashi, do be quiet."),
    "st_al_c6_notexcited": ("C6", "[quiet] [nervous]", "……何も言ってないよ。", "...I didn't say anything."),
    "st_al_cp_hotaru": ("CP", "[stern] [clipped]", "タカ、司令部。蛍小隊は上山補給廠を保持中。到着予定を伝えてある。", "Taka, CP. Hotaru Flight is still holding the Kamiyama depot. They've been told you're coming."),
    "st_al_ku_hotaru": ("KU", "[shouting] [tense] [strained]", "立花、持ちこたえろ！ すぐ行く！", "Hold on, Tachibana! We're coming!"),
    "st_al_03_know": ("03", "[quiet]", "立花中尉の小隊って、ついこの前まで候補生だったんでしょ。", "Tachibana's cadets were in training until a few weeks ago, weren't they."),
    "st_al_02_know": ("02", "[deadpan] [quiet]", "私たちも、一時間前まではそうだった。", "So were we, an hour ago."),
    # pack one
    "st_al_cp_contact1": ("CP", "[urgent] [clipped]", "タカ、前方に旅団規模未満のBETA群。進路上だ。", "Taka, BETA ahead, on your route. Not a large group, but they're right across it."),
    "st_al_ku_p1": ("KU", '[screaming] [furious] [commanding]', '突破するぞ！ 止まるな、固まるな！ 撃て、撃て！', "We're going through them! Don't stop, don't bunch up! Fire, fire!"),
    "st_al_03_real": ("03", "[panicked] [shouting]", "うそ、ほんとにいる！", "No way, they're actually real!"),
    "st_al_c8_real": ("C8", "[panicked] [quiet]", "あ、当たらない、当たらないです……！", "I can't hit them, I can't hit them...!"),
    "st_al_c7_real": ("C7", "[firm] [calm]", "時雨、私の後ろ！ 一緒に撃とう！", "Shigure, get behind me! We'll shoot together!"),
    "st_al_01_real": ("01", "[urgent] [focused]", "足を止めないで！ 新入り、左から来てる！", "Keep moving! New kid, they're coming on your left!"),
    "st_al_c6_real": ("C6", "[screaming] [loud]", "このっ、このっ、来るな、来るなってば！", "Get away! Get away from me, get AWAY!"),
    "st_al_ku_p1done": ("KU", '[shouting] [furious] [out of breath]', 'そこまで！ 深追いするな！ 隊形に戻れ、まだ先は長いぞ！', "That's enough, don't chase them! Back in formation, we've a long way to go!"),
    "st_al_c5_count": ("C5", "[tight] [breathless]", "第二分隊、全機無事です。……全機、無事ですわ。", "Second element, all accounted for. ...All of us. All accounted for."),
    # the ask that nobody can answer
    "st_al_01_court": ("01", "[shocked] [quiet]", "今の、立花中尉……？ 脱走って……", "Was that Lieutenant Tachibana? Desertion...?"),
    "st_al_ku_court": ("KU", '[tense] [angry] [strained]', '聞かなかったことにしろ！ 前を見ろ！', "You didn't hear that! Eyes front!"),
    # pack two
    "st_al_cp_contact2": ("CP", "[urgent] [clipped]", "タカ、石田方面の谷口からさらに一群。数が多い。", "Taka, another group coming out of the Ishida valley. More of them this time."),
    "st_al_ku_p2": ("KU", "[shouting] [furious] [out of breath]", "もう一度だ！ 第二分隊、右だ！", "Same again! Second element, go right!"),
    "st_al_c5_p2": ("C5", "[elegant] [tight]", "承知しました。皆さん、私に続いて！", "Understood. Everyone, with me!"),
    "st_al_02_p2": ("02", "[focused] [flat]", "デストロイヤー級、左前方。正面に立たないで。", "Destroyer-class, front left. Do not stand in front of it."),
    "st_al_03_p2": ("03", "[fierce] [fast]", "分かってるって！ あれの後ろだけは、シミュレーターと同じ！", "I know! That part really is the same as the simulator!"),
    "st_al_ku_p2done": ("KU", '[shouting] [furious] [out of breath]', '抜けた！ 上昇、北へ！ 尾根を越えて最短で行くぞ！', "We're through! Climb, go north! We take the short way over the ridge!"),
    # the lasers open up
    "st_al_ku_deck": ("KU", '[screaming] [frantic] [commanding]', 'レーザー照射！ 全機、降りろ！ 降りろおおっ！', "Laser irradiation! All machines, get down! GET DOWN!"),
    "st_al_ku_chaff": ("KU", "[screaming] [furious] [commanding]", "チャフ展開！ 全機、雲の陰へ！", "Chaff out! Everyone, behind the cloud!"),
    "st_al_c7_beams": ("C7", "[terrified] [shouting]", "見て、光が逸れてる！", "Look, the beams are going wide!"),
    "st_al_02_arm": ("02", "[screaming] [agonizing] [terrified]", "いやああっ！ 腕がああっ！", "NO! MY ARM!"),
    "st_al_03_tsuki": ("03", "[screaming] [panicked]", "月影！ 月影ーっ！", "Tsukikage! TSUKIKAGE!"),
    "st_al_ku_fly": ("KU", "[shouting] [furious] [commanding]", "月影、飛べるか！ 返事をしろ！", "Tsukikage, can you fly? Answer me!"),
    "st_al_02_fly": ("02", "[voice shaking] [out of breath]", "……飛べます。左腕、なくなりましたけど。", "...I can fly. My left arm's gone, but I can fly."),
    "st_al_01_tsuki": ("01", "[quiet] [worried]", "月影、大丈夫？", "Tsukikage, are you all right?"),
    "st_al_02_right": ("02", "[deadpan] [tired] [quiet]", "しばらくは右手で撃つことになるね。", "I'll be shooting right-handed for a while."),
    "st_al_c6_chaff": ("C6", "[shouting] [fast]", "チャフ、チャフ、チャフ！", "Chaff, chaff, chaff!"),
    "st_al_c7_shigure": ("C7", "[shouting] [urgent]", "時雨、チャフ！ 早く！", "Shigure, your chaff! Now!"),
    "st_al_c8_chaff": ("C8", "[panicked] [shouting]", "は、はいっ！", "Y-yes!"),
    "st_al_c8_deck": ("C8", "[panicked] [loud]", "警報が、警報が鳴ってます！ 止まらない！", "It's the warning, the warning won't stop!"),
    "st_al_03_deck": ("03", "[panicked] [fast]", "レーザーはいないって言ったじゃん！", "They said there weren't any Laser-class!"),
    "st_al_ku_noe": ("KU", '[screaming] [furious] [commanding]', 'もっと低く！ 上がれば死ぬぞ！', "Lower! Climb and you die!"),
    "st_al_01_hotaru": ("01", "[crying] [frightened]", "大尉！ 立花中尉の声が、切れました！", "Captain! Lieutenant Tachibana's voice just cut out!"),
    "st_al_ku_order": ("KU", '[shouting] [furious] [out of breath]', '分かっている！ あのレーザー級を潰すぞ！ 蛍が帰れる道は、それしかない！', "I know! We kill those Laser-class! It's the only way Hotaru comes home!"),
    "st_al_cp_where": ("CP", "[stern] [urgent]", "タカ、レーザー級の群れは前方三キロ、第二の谷の出口。周囲に護衛が多数。", "Taka, the Laser-class are three kilometres ahead, at the mouth of the side valley. They're heavily screened."),
    # the hunt
    "st_al_ku_hunt": ("KU", '[screaming] [furious] [commanding]', 'レーザー級だけを狙え！ 雑魚に構うな！ 抜けて、撃て！', "Laser-class only! Ignore the rest! Go through them and shoot!"),
    "st_al_02_eye": ("02", "[urgent] [fast]", "来るよ、隠れて！", "It's charging. Get behind something!"),
    "st_al_c5_screen": ("C5", "[strained] [firm]", "壁が厚すぎますわ！ 第二分隊、左から押します！", "The screen's too thick here! Second element, pushing from the left!"),
    "st_al_c6_screen": ("C6", "[fierce] [loud]", "こいつら全部、斬ってやる！", "I'll cut every last one of you!"),
    "st_al_03_first": ("03", "[breathless] [fierce]", "一匹やった！ あの目玉、一匹やったよ！", "Got one! One of the eyes, I got one!"),
    "st_al_01_keep": ("01", "[urgent] [focused]", "まだいる！ 新入り、見えたら撃って！", "There are more! New kid, if you can see one, shoot it!"),
    "st_al_ku_half": ("KU", '[shouting] [furious] [out of breath]', '半分やった！ 手を緩めるな！', "That's half! Don't let up!"),
    "st_al_ku_nag": ("KU", '[shouting] [furious] [out of breath]', 'レーザー級を探せ！ 空を開けられるのは我々だけだ！', "Find the Laser-class! Nobody else is going to open this sky!"),
    # too late
    "st_al_cp_clear": ("CP", "[tired] [clipped]", "タカ、レーザー照射の停止を確認。よくやった。", "Taka, CP. Irradiation has stopped in your sector. Well done."),
    "st_al_ku_clear": ("KU", '[shouting] [furious] [out of breath]', '蛍小隊に伝えろ！ 空は開いた、今すぐ向かう！', "Tell Hotaru the sky's open! We're on our way to them now!"),
    "st_al_cp_gone": ("CP", "[tired] [quiet]", "……大尉。上山補給廠は失陥しました。蛍小隊は補給廠を放棄して南へ。呼びかけに応答がありません。", "...Captain. The Kamiyama depot is gone. Hotaru Flight pulled out to the south, and they aren't answering us any more."),
    "st_al_01_gone": ("01", "[quiet] [shaken]", "そんな……すぐそこまで、来てたのに……", "But... we were almost there..."),
    "st_al_hq_order": ("HQ", "[stern] [flat]", "全部隊に達する。南田に新たな防衛線を構築する。全機、ただちに後退せよ。", "All units. A new line is being formed at Minamida. All machines, fall back at once."),
    "st_al_ku_hq": ("KU", '[furious] [through gritted teeth]', '……タカ、了解。', "...Taka, understood."),
    "st_al_ku_turn": ("KU", '[furious] [through gritted teeth]', '全機、反転しろ！ 帰るぞ！', "All machines, turn around! We're going home!"),
    "st_al_c6_turn": ("C6", "[quiet] [shaken]", "でも、蛍の人たちは……？", "But what about Hotaru...?"),
    "st_al_ku_noone": ("KU", '[angry] [strained] [voice tight]', '機体が無事なら、南へ飛んでいる！ もう、私たちにできることはない！', "If they still have machines, they're flying south! There's nothing more we can do for them!"),
    # home
    "st_al_cp_static": ("CP", "[tense] [quiet]", "タカ、司令部。西の沢の方角から、途切れた通信を受信。呼び返しているが、応答なし。", "Taka, CP. We just caught a broken transmission from out west, up the Nishi-sawa. We're calling back, and nothing's answering."),
    "st_al_01_static": ("01", "[urgent] [pleading]", "大尉、あっちなら、ここから数キロです！ 今なら——", "Captain, that's only a few kilometres from here! If we go now—"),
    "st_al_hq_no": ("HQ", "[stern] [flat]", "否定。タカは南田へ。これは命令だ。", "Negative. Taka goes to Minamida. That is an order."),
    "st_al_ku_no": ("KU", '[furious] [through gritted teeth]', '……聞いたな！ 隊形を保て！', "...You heard! Hold your formation!"),
    "st_al_c8_prayer": ("C8", "[quiet] [crying]", "……すみません。すみません……", "...I'm sorry. I'm sorry..."),
    "st_al_cp_line": ("CP", "[tired] [clipped]", "タカ、南田の防衛線を確認した。そのまま線の内側へ。", "Taka, the Minamida line has you. Come on in behind it."),
    "st_al_ku_count": ("KU", '[exhausted] [out of breath] [voice shaking]', '全員、生きているな……それでいい。今日は、それだけでいい。', "All of you are alive... That's enough. Today, that's enough."),
}

BRIEF = [
    ("al_b1", "[grim] [firm] [serious]", "地図を見ろ。北部山地の地震観測網が、今日の午後から異常な振動を捉えていた。その振動が奥山線の背後に現れ、線は突破された。", "Eyes on the map. Since this afternoon, the seismic stations have been tracking abnormal contact in the northern mountains. It has come up behind the Okuyama line, and the line has been breached."),
    ("al_b2", "[grim] [firm] [serious]", "この基地の全小隊が集められ、北へ送られている。それには今、お前たちも含まれる。お前たちを後ろに置いておく余裕は、もうない。", "Every wing on this base is being assembled and sent north, and as of now that includes you. There's no one left to keep you back for."),
    ("al_b3", "[grim] [quiet]", "蛍小隊は開始時に哨戒に出ていて、上山補給廠に孤立している。立花中尉と、お前たちより少し先に卒業しただけの候補生七名だ。救援が向かうと伝えてある。それが我々だ。", "Hotaru Flight was out on patrol when it began, and now it's alone at the Kamiyama depot: Lieutenant Tachibana and seven cadets who graduated only just ahead of you. They've been told that relief is coming. That's us."),
    ("al_b4", "[firm] [serious]", "進路は谷の東側を北上。途中のBETA群は突破する。レーザー級の報告はないが、それは何の保証にもならん。私が地表へと言ったら、その瞬間に降りろ。", "We go north up the east side of the valley and straight through whatever we meet. No Laser-class have been reported, which guarantees nothing. The moment I say the deck, you get on the deck."),
    ("al_b5", "[firm] [serious]", "二個分隊で行く。篝、月影、隼、それと新入りは私と。白鷺、残りを率いて私の後ろにつけ。私の言う通りにしろ。以上だ。機体へ。", "Two elements. Kagari, Tsukikage, Hayabusa and our new pilot are with me. Shirasagi, take the others and stay on my tail. Do exactly as I say. That's all. To your machines."),
]


READ = {"全機": "ぜんき", "小枯": "こがらし", "上山": "かみやま", "立花": "たちばな", "中尉": "ちゅうい", "補給廠": "ほきゅうしょう", "蛍": "ほたる", "篝": "かがり", "月影": "つきかげ", "隼": "はやぶさ",
        "白鷺": "しらさぎ", "時雨": "しぐれ", "石田": "いしだ", "南田": "みなみだ", "西の沢": "にしのさわ", "奥山線": "おくやません", "分隊": "ぶんたい", "小隊": "しょうたい", "大尉": "たいい", "新入り": "しんいり", "尾根": "おね", "谷口": "たにぐち", "上がれば": "あがれば"}


def kana(ja):  # (the takes' misread names: the reading goes to the voice, the kanji stay in the subtitle)
    for a, b in READ.items():
        ja = ja.replace(a, b)
    return ja


# Kurenai's voice reads laid-back whatever the tags say (the Developer 2026-11-09): every sentence tagged, and the take played
# faster with its pauses squeezed (lines.mjs pace, max_gap), as the army's are.
KU_PUSH = {"form", "launch", "hotaru", "p1", "p1done", "p2", "p2done", "deck", "noe", "order", "hunt", "clear", "chaff", "fly"}
KU_QUIET = {"hq", "no", "noone", "count"}


def line_of(k, v):
    out = {"speaker": v[0], "tags": v[1], "ja": v[2], "say": kana(v[2]), "en": v[3]}
    name = k.replace("st_al_ku_", "") if k.startswith("st_al_ku_") else ""
    if name in KU_PUSH or k == "st_al_02_arm":
        out["say"] = re.sub(r"(?<=[！？])\s*(?=\S)", " [shouting] ", out["say"])
        out["pace"] = 1.22
        out["max_gap"] = 0.06
    elif name in KU_QUIET:
        out["pace"] = 1.1
        out["max_gap"] = 0.12
    return out


def say(t, *ids):
    return [[t, "say", i] for i in ids]


MUS1 = "res://audio/music/running_out_of_time_1.mp3"
MUS2 = "res://audio/music/running_out_of_time_2.mp3"
MUSB = "res://audio/lounge_music/NDIV-Battle3.mp3"

BEATS = [
    {"id": "hangar", "objective": "BOARD YOUR TSF", "key": "", "waypoint": "pad", "pilot": "wait", "lead": {"mode": "hold", "to": "pad"},
     "cues": [[0.0, "safeties", "safe", "quiet"], [0.0, "music", "res://audio/lounge_music/NDIV-briefingroom1.mp3", 0.0, 0.0, 142.5, -2.0, 3.0]] + say(0.3, "st_al_cp_board", "st_al_c6_lift", "st_al_c8_hands", "st_al_c7_hands", "st_al_03_loud", "st_al_02_same"),
     "until": {"boarded": 0.3}, "next": "moveout"},
    {"id": "moveout", "objective": "STAND BY - HANGAR DOORS OPENING", "key": "WAIT FOR CAPT. KURENAI", "waypoint": "pad", "pilot": "wait", "lead": {"mode": "hold", "to": "pad"},
     "cues": [[0.0, "hangar", "doors"], [0.2, "say", "st_al_cp_doors"], [0.4, "say", "st_al_ku_form"], ["after:st_al_ku_form+0.3", "hangar", "moveout"]], "until": {"cues": 0.3}, "next": "fallin"},
    {"id": "fallin", "objective": "FOLLOW THE COLUMN OUT - FALL IN ON THE PAD", "key": "W: WALK   MOUSE: TURN", "waypoint": "pad", "pilot": "file", "lead": {"mode": "hold", "to": "pad"},
     "until": {"near": 25.0, "t": 60.0}, "next": "pad"},
    {"id": "pad", "objective": "STAND BY ON THE PAD", "key": "WAIT FOR CAPT. KURENAI", "waypoint": "runway_n", "pilot": "wait", "start": "pad", "start_heading": "runway_n", "lead": {"mode": "hold", "to": "pad"},
     "cues": [[0.0, "weapons", "free", "quiet"], [0.0, "safeties", "armed", "quiet"], [0.5, "say", "st_al_ku_launch"], ["+0.3", "park", False]], "until": {"cues": 0.4}, "next": "launch"},
    {"id": "launch", "objective": "TAKE OFF - FORM ON KURENAI", "key": "CTRL: NOE FLIGHT", "waypoint": "lead", "pilot": "follow", "lead": {"mode": "route", "to": "o2", "via": ["o1"], "speed": 95.0, "agl": 60.0}, "until": {"airborne": True}, "next": "north1"},
    {"id": "north1", "objective": "NORTH - RELIEVE HOTARU FLIGHT", "key": "FOLLOW KURENAI", "waypoint": "p1_app", "pilot": "follow", "start": "pad", "start_heading": "o1",
     "lead": {"mode": "route", "to": "p1_app", "via": ["o1", "o2", "o3"], "speed": 150.0, "accel": 30.0, "agl": 70.0},
     "cues": [[0.0, "music", MUS1, 0.0, 0.0, 162.5, -5.0, 3.0]] + say(5.0, "st_al_01_breathe", "st_al_c5_ele", "st_al_c6_notexcited") + [["+3.0", "say", "st_al_cp_hotaru"], ["+0.2", "say", "st_al_ku_hotaru"], ["+2.0", "say", "st_al_03_know"], ["+0.1", "say", "st_al_02_know"]],
     "until": {"arrive": 300.0}, "next": "pack1"},
    {"id": "pack1", "objective": "BREAK THROUGH", "key": "KEEP MOVING - STAY WITH THE WING", "waypoint": "mass:pack1", "pilot": "fight", "start": "p1_app", "start_heading": "p1", "awake": ["pack1"],
     "lead": {"mode": "ring", "to": "p1", "speed": 70.0, "standoff": 260.0},
     "cues": [[0.0, "wake", "pack1"], [0.0, "music", MUSB, 0.0, 0.0, 171.4, 0.0, 1.5], [0.0, "urgent", "st_al_cp_contact1"], [0.3, "say", "st_al_ku_p1"]] + say(6.0, "st_al_03_real") + say(13.0, "st_al_c8_real", "st_al_c7_real") + say(22.0, "st_al_01_real") + say(32.0, "st_al_c6_real"),
     "until": {"cleared": ["pack1", 0.4], "t": 85.0}, "next": "north2"},
    {"id": "north2", "objective": "NORTH - DON'T STOP", "key": "FOLLOW KURENAI", "waypoint": "p2_app", "pilot": "follow", "start": "p1", "start_heading": "o5",
     "lead": {"mode": "route", "to": "p2_app", "via": ["o5"], "speed": 150.0, "accel": 30.0, "agl": 70.0},
     "cues": [[0.0, "say", "st_al_ku_p1done"], [0.0, "say", "st_al_c5_count"], ["+1.5", "say", "st_hq_court"], ["+0.0", "say", "st_s1_cut"], ["+0.6", "cut", "S1"], ["+0.8", "say", "st_al_01_court"], ["+0.2", "say", "st_al_ku_court"]],
     "until": {"arrive": 300.0}, "next": "pack2"},
    {"id": "pack2", "objective": "BREAK THROUGH", "key": "HIT THEM ON THE MOVE - WATCH THE DESTROYER-CLASS", "waypoint": "mass:pack2", "pilot": "fight", "start": "p2_app", "start_heading": "p2", "awake": ["pack2"],
     "lead": {"mode": "ring", "to": "p2", "speed": 70.0, "standoff": 260.0},
     "cues": [[0.0, "wake", "pack2"], [0.0, "urgent", "st_al_cp_contact2"], [0.3, "say", "st_al_ku_p2"], [0.3, "say", "st_al_c5_p2"]] + say(12.0, "st_al_02_p2", "st_al_03_p2"),
     "until": {"cleared": ["pack2", 0.4], "t": 95.0}, "next": "rise"},
    {"id": "rise", "objective": "CLIMB - OVER THE RIDGE", "key": "FOLLOW KURENAI", "waypoint": "lead", "pilot": "follow", "start": "p2", "start_heading": "e1",
     "lead": {"mode": "route", "to": "e1", "speed": 95.0, "accel": 22.0, "agl": 300.0},
     "cues": [[0.0, "music_out", 3.0, False], [0.0, "say", "st_al_ku_p2done"]], "until": {"t": 9.0}, "next": "lasers"},
    {"id": "lasers", "objective": "LASER IRRADIATION - DESCEND", "key": "C: DIVE  -  GET UNDER THE CEILING", "waypoint": "lead", "pilot": "dive", "start": "p2", "start_heading": "e1",
     "lead": {"mode": "route", "to": "e2", "via": ["e1"], "speed": 120.0, "accel": 22.0, "agl": 90.0},
     "cues": [[0.0, "alt", "all", 90.0], [0.0, "wake", "lasers"], [0.0, "charge_scale", 3.0], [0.0, "laser_hold", "st_s1_heading", 0.85, 2.6], [0.0, "urgent", "st_s1_heading"], [6.2, "cut", "S1"], [6.3, "music", MUS2, 2.78, 23.427, 115.735, 0.0, 0.0],
              [6.4, "laser_tell", 2.7], [6.5, "urgent", "st_al_ku_deck"], [6.5, "lasers_known"], [6.5, "advisory", 50.0, "LASER CEILING 50 m (CP)"], [7.4, "over", "st_al_c8_deck"],
              [8.7, "chaff", "KU"], [8.7, "over", "st_al_ku_chaff"], [9.3, "laser_salvo", 6, 0.3, "KU"], [9.9, "chaff", "C6"], [9.9, "over", "st_al_c6_chaff"], [10.2, "over", "st_al_c7_beams"], 
              [11.0, "laser_wing", "02", "l_arm"], [11.0, "zoom_show", "02", 4.0, 6.0], [11.4, "over", "st_al_02_arm"], [11.7, "chaff", "02"], [11.9, "over", "st_al_c7_shigure"], [12.6, "chaff", "C8"], [12.6, "over", "st_al_c8_chaff"], [12.7, "alt", "all", -1.0], [12.7, "lead", {"mode": "route", "to": "e2", "via": ["e1"], "speed": 165.0, "accel": 30.0, "agl": 8.0}], [12.8, "say", "st_al_03_tsuki"], ["+0.1", "say", "st_al_ku_fly"], ["+0.2", "say", "st_al_02_fly"], ["+0.5", "say", "st_al_03_deck"], ["+0.2", "say", "st_al_ku_noe"]],
     "until": {"cues": 0.5, "t": 34.0}, "next": "ridge"},
    {"id": "ridge", "objective": "UNDER THE RIDGE - STAY ON THE DECK", "key": "FOLLOW KURENAI: UNDER 50 m", "waypoint": "lead", "pilot": "follow", "start": "e1", "start_heading": "e2",
     "lead": {"mode": "route", "to": "e3", "via": ["e2"], "speed": 165.0, "accel": 30.0, "agl": 8.0},
     "cues": [[0.0, "say", "st_cp_ceiling"], ["+0.5", "say", "st_al_01_hotaru"], ["+0.1", "say", "st_al_ku_order"], ["+1.0", "say", "st_al_cp_where"]],
     "until": {"arrive": 350.0}, "next": "hunt"},
    {"id": "hunt", "objective": "KILL THE LASER-CLASS", "key": "IGNORE THE SCREEN - LASER-CLASS ONLY", "waypoint": "lasers:lasers", "pilot": "fight", "start": "e3", "start_heading": "lz_group", "awake": ["lasers", "screen"],
     "lead": {"mode": "ring", "to": "lz_group", "speed": 75.0, "standoff": 280.0},
     "cues": [[0.0, "wake", "screen"], [0.0, "charge_scale", 1.6], [0.0, "urgent", "st_al_ku_hunt"]] + say(8.0, "st_al_02_eye") + say(20.0, "st_al_c5_screen") + say(30.0, "st_al_c6_screen") + say(42.0, "st_al_03_first") + say(55.0, "st_al_01_keep") + say(75.0, "st_al_ku_half") + say(110.0, "st_al_ku_nag"),
     "until": {"lasers_dead": "lasers", "t": 300.0}, "next": "open"},
    {"id": "open", "objective": "THE SKY IS OPEN", "key": "", "waypoint": "lead", "pilot": "follow", "start": "lz_group", "start_heading": "h1",
     "lead": {"mode": "route", "to": "h2", "via": ["h1"], "speed": 110.0, "agl": 30.0},
     "cues": [[0.0, "mark", "A"], [0.0, "advisory", 0.0], [0.0, "music_out", 5.0, False], [0.5, "say", "st_al_cp_clear"], ["+0.3", "say", "st_al_ku_clear"], ["+2.2", "say", "st_al_cp_gone"], ["+1.8", "say", "st_al_01_gone"], ["+2.4", "say", "st_al_hq_order"], ["+1.4", "say", "st_al_ku_hq"], ["+2.0", "say", "st_al_ku_turn"], ["+1.0", "say", "st_al_c6_turn"], ["+0.5", "say", "st_al_ku_noone"]],
     "until": {"cues": 0.5, "arrive": 250.0}, "next": "home1"},
    {"id": "home1", "objective": "FALL BACK TO THE MINAMIDA LINE", "key": "FOLLOW KURENAI", "waypoint": "lead", "pilot": "follow", "start": "h2", "start_heading": "h3",
     "lead": {"mode": "route", "to": "h6", "via": ["h3", "h4", "h5"], "speed": 150.0, "accel": 24.0, "agl": 14.0},
     "cues": [[0.0, "music", "res://audio/lounge_music/NDIV-lobby3.mp3", 0.0, 0.0, 193.0, -8.0, 6.0], [10.0, "say", "st_al_01_tsuki"], ["+0.6", "say", "st_al_02_right"]], "until": {"arrive": 350.0}, "next": "home2"},
    {"id": "home2", "objective": "FALL BACK TO THE MINAMIDA LINE", "key": "FOLLOW KURENAI", "waypoint": "lead", "pilot": "follow", "start": "h6", "start_heading": "h7",
     "lead": {"mode": "route", "to": "line", "via": ["h7", "h8", "h9"], "speed": 130.0, "accel": 24.0, "agl": 14.0},
     "cues": [[6.0, "say", "st_al_cp_static"], ["+0.5", "say", "st_al_01_static"], ["+0.3", "say", "st_al_hq_no"], ["+1.8", "say", "st_al_ku_no"], ["+4.0", "say", "st_al_c8_prayer"], ["+6.0", "say", "st_al_cp_line"], ["+1.6", "say", "st_al_ku_count"]],
     "until": {"arrive": 380.0}, "next": "end"},
    {"id": "end", "objective": "", "key": "", "waypoint": "lead", "pilot": "follow", "start": "h9", "start_heading": "line", "lead": {"mode": "route", "to": "line", "speed": 60.0, "agl": 20.0},
     "cues": [["+2.0", "music_out", 8.0, False], ["+3.0", "end_marked", 6.0]]},
]

CADET_SKILL = {"drift": 1.0, "steer": 1.0, "damp": 1.0, "fidget": 0.6}
FLIGHT = [
    {"slot": 11, "cs": "KU", "label": "KU", "name": "CAPT. KURENAI", "park": [-140.0, 0.0], "offset": [0.0, 0.0, 0.0], "flank": [0.0, 0.0, -40.0], "livery": 4, "tough": True, "class": "ACE", "skill": {"drift": 0.5, "steer": 1.2, "damp": 1.2, "fidget": 0.3, "flank": 0.0}},
    {"slot": 1, "cs": "01", "label": "01", "name": "KAGARI", "park": [-105.0, 0.0], "offset": [-80.0, 0.0, 70.0], "flank": [-70.0, 0.0, 0.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 2, "cs": "02", "label": "02", "name": "TSUKIKAGE", "park": [-70.0, 0.0], "offset": [80.0, 0.0, 70.0], "flank": [70.0, 0.0, 0.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 3, "cs": "03", "label": "03", "name": "HAYABUSA", "park": [-35.0, 0.0], "offset": [160.0, 0.0, 140.0], "flank": [0.0, 0.0, 70.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 5, "cs": "C5", "label": "05", "name": "SHIRASAGI", "park": [35.0, 0.0], "offset": [0.0, 0.0, 240.0], "flank": [0.0, 0.0, 130.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 6, "cs": "C6", "label": "06", "name": "KOGARASHI", "park": [70.0, 0.0], "offset": [-90.0, 0.0, 300.0], "flank": [-120.0, 0.0, 120.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 7, "cs": "C7", "label": "07", "name": "IBUKI", "park": [105.0, 0.0], "offset": [90.0, 0.0, 300.0], "flank": [120.0, 0.0, 120.0], "tough": True, "skill": CADET_SKILL},
    {"slot": 8, "cs": "C8", "label": "08", "name": "SHIGURE", "park": [140.0, 0.0], "offset": [0.0, 0.0, 360.0], "flank": [0.0, 0.0, 190.0], "tough": True, "skill": CADET_SKILL},
]

t2 = json.load(open("data/missions/tutorial_02.json", encoding="utf-8"))
s2 = json.load(open("data/missions/story_02.json", encoding="utf-8"))
hang = json.loads(json.dumps(t2["story"]["hangar"]))
hang["_doc"] = "Tutorial 2's hangar start (scripts/hangar_base.gd): the eight cadets in the bays, Kurenai already out on the apron at the head of the line."
hang["column"] = ["01", "02", "03", "ME", "C5", "C6", "C7", "C8"]
hang["boarding"] = {"01": -1.0, "02": 0.8, "C5": 2.0, "03": 3.4, "C7": 4.6, "C6": 6.0, "C8": 7.2}
hang["walk_in"] = {"C7": 4.0, "C6": 9.0, "C8": 12.0}
hang.pop("hardstands", None)
hang.pop("return", None)

story = {
    "_doc": "THE ALARM: written by tools/intro/gen_alarm.py. FIREFLIES' day from Kurenai's class, straight after the new intro's klaxon. Hotaru's own lines (st_hq_court, st_s1_cut, st_s1_heading, st_cp_ceiling) heard over the net, the same Laser-class group that shoots Tachibana down.",
    "title": "THE ALARM", "debrief_title": "THE ALARM", "debrief_sub": "TOO LATE   間に合わず", "player_label": "04", "zoom_who": "KURENAI",
    "start": "pad", "start_heading": "runway_n", "player_spot": [0.0, 0.0], "hangar": hang, "lasers_secret": True,
    "follow": s2["story"]["follow"], "death_debrief": s2["story"]["death_debrief"], "success_endings": ["A"],
    "points": POINTS, "groups": GROUPS, "radio_extra": ["HQ", "S1"], "radio_command": s2["story"]["radio_command"], "alias": s2["story"]["alias"],
    "beta_speed": 1.15, "cp_casualty_reports": False, "radio_tail": 0.4, "flight": FLIGHT, "beats": BEATS,
    "plan_labels": {"p1_app": "BETA GROUP", "p2_app": "BETA GROUP", "e3": "LASER-CLASS", "line": "MINAMIDA LINE", "h6": "MINAMIDA LINE", "e2": "EAST RIDGE"},
}

route = [POINTS[k] for k in ("o1", "o2", "o3", "p1_app", "p1", "o5", "p2_app", "p2", "e1", "e2", "e3")]
BRIEFING = [
    {"line": "al_b1", "title": "ABNORMAL SEISMIC CONTACT", "cam": {"fit": [[-6400, -14950], [4000, -14800], "pad"], "pad": 1800},
     "do": [{"t": "mark", "at": "base", "kind": "base", "label": "KITAYAMA FORWARD AIRFIELD", "keep": True},
            {"t": "advance", "from": [5200, -15900], "to": [1500, -9400], "col": "red"}, {"t": "advance", "from": [-10600, -15900], "to": [-7600, -8200], "col": "red"},
            {"t": "note", "at": [-1500, -15100], "text": "OKUYAMA LINE: BREACHED", "col": "red"}]},
    {"line": "al_b2", "title": "ALL WINGS TO THE NORTH", "cam": {"fit": ["pad", "story:p2"], "pad": 1600},
     "do": [{"t": "ally", "at": "pad", "label": "KURENAI'S WING  x9", "kind": "flight", "ly": -18, "delay": 0.8, "keep": True}]},
    {"line": "al_b3", "title": "HOTARU FLIGHT", "cam": {"fit": ["story:depot", "story:e3"], "pad": 1500},
     "do": [{"t": "objective", "at": "story:depot", "r": 500.0, "label": "KAMIYAMA DEPOT: HOTARU FLIGHT", "keep": True}]},
    {"line": "al_b4", "title": "ROUTE", "chip": 1, "cam": {"fit": ["pad", "story:e3"], "pad": 1500}, "params": ["ROUTE", "LASER CLASS"],
     "do": [{"t": "route", "id": "north", "pts": ["pad"] + route, "label": "ROUTE", "flight": 9, "keep": True}]},
    {"line": "al_b5", "title": "TWO ELEMENTS", "chip": 0, "cam": {"fit": ["pad", "story:o1"], "pad": 1200}, "params": ["FLIGHT", "ORDERS"], "do": []},
]

M = {
    "id": "story_alarm", "name": "THE ALARM", "board_art": "res://assets/board/story_02.png", "name_ja": "警報", "difficulty": "B", "difficulty_name": "STORY", "simulation": False,
    "story_mission": True, "order": 3, "category": "story", "zone": "kitayama", "start": "pad", "embark": True, "embark_at": 3.4, "weather": "overcast", "player_wing": "TAKA", "weapons_auto": False,
    "briefer": {"name": "CAPT. KURENAI"},
    "description": "The klaxon's gone and the class are pilots as of this minute. Abnormal seismic contact has broken the Okuyama line, every wing is going north, and Hotaru Flight is alone at the Kamiyama depot. Follow Captain Kurenai up the valley and get to them.",
    "steps": ["BOARD", "NORTH", "THE DEPOT"],
    "slides": [{"step": -1, "title": "THE ALARM", "show": "overview", "lines": ["al_b1", "al_b2", "al_b3"]}, {"step": 1, "title": "ROUTE", "show": "params", "lines": ["al_b4", "al_b5"]}],
    "briefing": BRIEFING,
    "params": [["FLIGHT", "Capt. Kurenai, Kagari (01), Tsukikage (02), Hayabusa (03), you (04). Second element: Shirasagi, Kogarashi, Ibuki, Shigure"],
               ["ROUTE", "Airfield > east side of the valley > the Kamiyama depot"],
               ["LASER CLASS", "None reported in the valley"],
               ["ORDERS", "Relieve Hotaru Flight. Break through anything on the way. Do as Capt. Kurenai says"]],
    "formations": FORM, "story": story,
}


def write(p, d, indent):
    fd, t = tempfile.mkstemp(dir=os.path.dirname(p), suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=indent)
        f.write("\n")
    os.replace(t, p)


write("data/missions/story_alarm.json", M, 1)
p = "data/radio_lines_story02.json"
raw = open(p, encoding="utf-8", newline="").read()  # (one line per entry, as the file's own format: only ours change)
nl = "\r\n" if "\r\n" in raw else "\n"
rows = [l for l in raw.split(nl) if not l.startswith('  "st_al_')]
end = rows.index(" }")
rows[end - 1] = rows[end - 1].rstrip(",") + ","
new = ['  %s: %s,' % (json.dumps(k), json.dumps(line_of(k, v), ensure_ascii=False)) for k, v in LINES.items()]
new[-1] = new[-1].rstrip(",")
rows[end:end] = new
fd, t = tempfile.mkstemp(dir="data", suffix=".tmp")
with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
    f.write(nl.join(rows))
os.replace(t, p)
p = "data/briefing_lines.json"
b = json.load(open(p, encoding="utf-8"))
b["lines"] = [l for l in b["lines"] if not str(l["id"]).startswith("al_b")]
# v4 reads the real Japanese (not "say"): readings it gets wrong, as kana (隼 came out はやと, 2026-12-12)
V4_SAY = {"al_b5": [("隼", "ハヤブサ")]}
for i, tags, ja, en in BRIEF:
    b["lines"].append({"id": i, "tags": tags, "ja": ja, "say": kana(ja), "en": en})
    if i in V4_SAY:
        b["lines"][-1]["v4_say"] = ja
        for _a, _b in V4_SAY[i]:
            b["lines"][-1]["v4_say"] = b["lines"][-1]["v4_say"].replace(_a, _b)
write(p, b, 2)
print("formations", len(FORM), "BETA", sum(f["count"] for f in FORM), "lines", len(LINES))
