# THE NEW INTRO'S SIMULATOR BOUT (docs/story/intro_v2_design.md): writes data/missions/intro_sim_1.json and intro_sim_2.json,
# one mission a round (scripts/sim_bout.gd: the simulator resets between them, each with its own fit). Lines: see LINES below,
# written to data/radio_lines_intro2.json. python tools/intro/gen_sim.py
import json, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

AT = [3000.0, 10500.0]  # the city's centre on the simulator's bare ground (SIMCITY's probe: --simcity-probe)
A = ["01", "02", "ME", "03"]
B = ["C5", "C6", "C7", "C8"]
FLIGHT = [(1, "01", "KAGARI", "trainee"), (2, "02", "TSUKIKAGE", "trainee"), (3, "03", "HAYABUSA", "trainee"),
          (5, "C5", "SHIRASAGI", "trainee2"), (6, "C6", "KOGARASHI", "trainee2"), (7, "C7", "IBUKI", "trainee2"), (8, "C8", "SHIGURE", "trainee2")]
# Who carries what, per round. The player: a shield, then a sword and gun (the Developer 2026-11-09: the long rifle doesn't work well in the sim).
FITS = {
    1: {"01": "sim_shield", "02": "sim_long", "03": "sim_sword", "C5": "sim_long", "C6": "sim_sword", "C7": "sim_shield", "C8": "sim_shield"},
    2: {"01": "sim_shield", "02": "sim_shield", "03": "sim_sword", "C5": "sim_shield", "C6": "sim_sword", "C7": "sim_shield", "C8": "sim_long"},
}
ME_ROLE = {1: "shield", 2: "sword"}  # (each side: two shield and machine gun, one long two-handed gun, one sword: the Developer 2026-11-06)
NAMES = {"01": "KAGARI", "02": "TSUKIKAGE", "03": "HAYABUSA", "C5": "SHIRASAGI", "C6": "KOGARASHI", "C7": "IBUKI", "C8": "SHIGURE"}
SK = {"react": 1.2, "aim_turn": 1.0, "wobble": 1.5, "spread": 0.012, "lead_err": 0.012, "fire_cone": 6.0, "poor_pick": 0.1, "steer": 1.0, "damp": 0.9,
      "drift": 1.5, "fight_accel": 1.0, "order_lag": 0.8, "hesitate": 0.0, "freeze": 0.0}
LIVERIES = {"trainee": {"main": "#2f7fe8", "trim": "#10325e", "accent": "#bfe6ff", "pattern": "solid", "decals": {"l_shoulder": "insignia", "r_shoulder": "number"}},
            "trainee2": {"main": "#dd3128", "trim": "#5e1410", "accent": "#ffd6c0", "pattern": "solid", "decals": {"l_shoulder": "insignia", "r_shoulder": "number"}}}


LINES = {
    'st_sim_ku_ceil': ('KU', '[dry] [amused]', '言い忘れたが、上空にはレーザーの天井を設定してある。一番高い建物より上に出た者は、その場で撃墜扱いだ。', "One more thing. There's a simulated laser ceiling just above the tallest building. Climb through it and you're out on the spot."),
    'st_sim_ku_ready_b': ('KU', '[firm]', '時間切れだ。次の合図で始める。', "Time's up. The next word you hear from me starts it."),
    'st_sim_ku_go_b': ('KU', '[firm]', '第二戦、開始。', 'Round two. Go.'),
    'st_sim_ku_hold_b': ('KU', '[amused]', 'そこまでだ。全機、銃を下ろせ。', "That's enough. All machines, guns down."),
    'st_sim_contact_a_b': ('01', '[urgent] [focused]', '見えた！ 角を使って、足を止めないで！', "I see them! Use the corners and don't stop moving!"),
    'st_sim_contact_b_b': ('C5', '[elegant] [polite]', 'また正面からお越しですの？ 少しは学習なさいませ。', 'From the front again? Do try learning something.'),
    'st_sim_duel_03_b': ('03', '[playful] [fast]', 'もう一回やる、小枯？ 今度は手加減なしだよ！', 'Again, Kogarashi? No holding back this time!'),
    'st_sim_duel_c6_b': ('C6', '[energetic] [loud]', 'さっきのは準備運動だよ！ 覚悟しな！', 'That last one was a warm-up! Get ready!'),
    'st_sim_kill_01_b': ('01', '[excited] [firm]', '新入り、いいよ！ 本当に初めてなの？', "That's it, new kid! Is this really your first time?"),
    'st_sim_kill_03_b': ('03', '[playful] [fast]', 'ちょっと、あたしの分も残しといてよ！', 'Hey, leave some for me!'),
    'st_sim_meout_02_b': ('02', '[deadpan] [dry]', '新人が落ちた。惜しかったね、たぶん。', "New kid's down. That was close, probably."),
    'st_sim_meout_c7_b': ('C7', '[warm] [cheerful]', '新入りさん、お疲れさま！ 晩ごはん、大盛りにしてもらおうね！', "Good effort, new kid! We'll get you a big helping at dinner!"),
    'st_sim_out_01_b': ('01', '[frustrated] [loud]', 'くそっ、ここまで！ みんな、あとは頼んだ！', "Damn it, that's me! It's all on you now!"),
    'st_sim_out_02_b': ('02', '[deadpan] [dry]', 'ここまでか。眠かったから、ちょうどいいかな。', "That's me finished. I was getting sleepy anyway."),
    'st_sim_out_03_b': ('03', '[outraged] [fast]', 'ちょっと待って、まだ動けるって！ 動けるのに！', 'Hang on, I can still move! I can still move!'),
    'st_sim_out_c5_b': ('C5', '[elegant] [polite]', 'まあ、面倒ですこと。修理代はどなたに請求しようかしら。', 'How tiresome. I wonder who I should send the repair bill to.'),
    'st_sim_out_c6_b': ('C6', '[outraged] [loud]', 'うそでしょ！ 絶対ズルしてる！ 誰かズルしてるって！', "No way! Someone's cheating! Somebody is definitely cheating!"),
    'st_sim_out_c7_b': ('C7', '[warm] [cheerful]', 'やられちゃったー！ お腹はぺこぺこなのにー！', "Got me! And I'm still so hungry!"),
    'st_sim_out_c8_b': ('C8', '[nervous] [quiet]', 'す、すみません、ここまでです……', "S-sorry, that's as far as I got."),
    'st_sim_ku_r1': ('KU', '[dry] [amused]', 'スタートラインで一分やる。作戦を相談しろ。回線は両チーム共通だ、全部相手に聞こえるぞ。せいぜい楽しめ。', 'You have a minute on the start line to talk it over. Both teams share this channel, so the other side will hear every word. Try to enjoy that.'),
    'st_sim_ku_r2': ('KU', '[dry] [amused]', '第二戦。装備を替えた者もいるな。もう一分やる。今度は頭を使ってみろ。', 'Round two, and some of you have swapped. You have another minute. See if you can use your heads this time.'),
    'st_sim_ku_ready': ('KU', '[firm]', '時間だ。私の合図で火器を解放する。', "That's your minute. Weapons go live on my word."),
    'st_sim_01_p1': ('01', '[focused] [firm]', 'よし、聞いて。盾を前にして、全員で真ん中の通りを進むよ。通りから出ないで。当たる距離に入るまで弾を無駄にしないこと。', "All right, listen. We go up the middle together with our shields in front. Stay in the streets, and don't waste rounds until you're close enough to hurt someone."),
    'st_sim_01_p2': ('01', '[focused] [firm]', '隼は長刀で東から回って、後ろを取って。月影は長銃で後ろから援護。', "Hayabusa, take your sword round the east side and come at them from behind. Tsukikage, stay back with the long gun and cover us."),
    'st_sim_03_p1': ('03', '[playful] [fast]', 'ひとりで、長刀で、東から回り込み？ やっと分かってくれる人がいた！', 'Round the east side, on my own, with a sword? Finally, somebody here understands me.'),
    'st_sim_02_p1': ('02', '[deadpan] [dry]', '援護はする。真っ二つにされたら、ちゃんと記録しておくね。', "I'll be covering you. If you get cut in half, I'll be sure to make a note of it."),
    'st_sim_c5_p1': ('C5', '[elegant] [polite]', 'ご丁寧に全部教えてくださって、篝さん。小枯さん、東はあなたにお任せしますわ。顔ではなく長刀で迎えてくださいね。', 'How thoughtful of you to announce all that, Kagari. Kogarashi, the east side is yours. Do try to meet her with your sword and not your face.'),
    'st_sim_c6_p1': ('C6', '[energetic] [loud]', 'やった、東側！ 隼、そこ動かないでよ、今行くから！', "Yes! The east side! Hayabusa, stay right where you are, I'm coming to get you!"),
    'st_sim_c7_p1': ('C7', '[warm] [cheerful]', '小枯、先に転んだら、晩ごはんもらうからね。', "Kogarashi, if you fall over first, I'm having your dinner."),
    'st_sim_c8_p1': ('C8', '[nervous] [quiet]', 'あの……向こうにも聞かれたなら、作戦、変えたほうが……すみません。ただ思っただけです。', "Um... now that they've heard us as well, should somebody change the plan? Sorry. Sorry, it was only a thought."),
    'st_sim_01_ask1': ('01', '[focused] [firm]', '新入り、ここのポッドは初めてでしょ。だから選ばせてあげる。私の隣につくか、隼と東から回るか。早く決めて。', "New kid, it's your first time in our pods, so it's your pick. Stay at my shoulder, or go round the east side with Hayabusa. Make up your mind quickly."),
    'st_sim_01_mid1': ('01', '[focused] [firm]', 'よし。離れないで、私と同じ目標を撃って。たぶん大丈夫。', "Good. Stay close, shoot what I shoot, and you'll do fine. Probably."),
    'st_sim_03_east1': ('03', '[playful] [fast]', 'え、私と来るの？ ついてきてよ、それと少しは私にも残しといて！', "Oh, you're coming with me? Try to keep up, and leave some for me!"),
    'st_sim_c6_east1': ('C6', '[energetic] [loud]', '二人も来るの？ 最高！ 斬る相手が増えた！', "Two of you? Perfect! More to cut!"),
    'st_sim_01_q1': ('01', '[focused] [firm]', '作戦は同じ、ただしもっと固まって。月影は私と前へ。新入りは長刀と銃だから、寄られたら斬っていいよ。私か隼、どっちを援護するか決めて。', "Same plan, but stay closer together. Tsukikage, up front with me. New kid, you've got a sword and a gun now, so if they get close, cut them. Cover me or cover Hayabusa, it's your call."),
    'st_sim_01_mid2': ('01', '[focused] [firm]', 'よし。私の後ろにいて、背中は任せたよ。', "Good. Stay behind me, and keep them off my back."),
    'st_sim_03_east2': ('03', '[playful] [fast]', 'やった、分かってるね！ 東の角、見ててよ！', "Ha! Finally, someone with taste. Watch the corners on the east side for me!"),
    'st_sim_me_mid1': ('ME', '[focused]', '了解、隣につく。', "At your shoulder. Got it."),
    'st_sim_me_east1': ('ME', '[eager]', '隼と東へ行く。', "I'll go east with Hayabusa."),
    'st_sim_me_mid2': ('ME', '[focused]', '篝、背中は任せて。', "I've got your back, Kagari."),
    'st_sim_me_east2': ('ME', '[excited] [energetic]', '隼、東側は援護する。', "Hayabusa, I'll cover you on the east side."),
    'st_sim_cb_01': ('01', '[focused] [firm]', '新入り、角を忘れないで。', "New kid, remember the corners."),
    'st_sim_cb_02': ('02', '[deadpan] [dry]', '近づく時は盾を上げて、新人。記録はまだ取ってるから。', "Shield up when you close, new kid. I'm still making that note."),
    'st_sim_cb_03': ('03', '[playful] [fast]', '新入り、さっき言ったこと覚えてるよね。本人には内緒だよ！', "Remember what I told you, new kid. Not a word to you-know-who!"),
    'st_sim_cb_c6': ('C6', '[energetic] [loud]', 'ちょっと、今の何？ あたしのこと？ 何て言ったの？', "Hey, what was that? Is that about me? What did she tell you?"),
    'st_sim_03_q1': ('03', '[playful] [fast]', 'また東ね。小枯が曲がり角を覚えたか見てやろっと。', "The east side again, then. Let's see if Kogarashi has learned what a corner is."),
    'st_sim_c5_q1': ('C5', '[elegant] [polite]', '時雨さん、長銃はあなたに。落ち着いて。標的に謝るのはおやめなさいね。', 'Shigure, you have the long gun. Take your time, and do try not to apologize to the target.'),
    'st_sim_c8_q1': ('C8', '[nervous] [quiet]', 'やってみます。すみません。あ、はい。', "I'll try. Sorry. I mean, yes."),
    'st_sim_contact_a': ('01', '[urgent] [focused]', '前方に敵！ 盾を上げて、止まらないで！', 'Contact ahead! Shields up, and keep moving!'),
    'st_sim_contact_b': ('C5', '[elegant] [polite]', 'いらっしゃいましたわ。予告どおり、時間ぴったりですこと。', "There they are. Right on time, and exactly where they said they'd be."),
    'st_sim_duel_03': ('03', '[playful] [fast]', '見つけた、小枯！ 顔も持ってきた？', 'Found you, Kogarashi! Did you bring your face?'),
    'st_sim_duel_c6': ('C6', '[energetic] [loud]', '長刀なら持ってきたよ、今から叩き込んでやる！', "I brought my sword, and I'm about to bring it down on you!"),
    'st_sim_kill_01': ('01', '[excited] [firm]', 'やるじゃない、新入り！ その調子！', 'Nice work, new kid! Keep it up!'),
    'st_sim_kill_03': ('03', '[playful] [fast]', 'おっ、新人のくせにやるじゃん！ さっき言ったこと、取り消すよ！', 'Hey, the new kid bites! I take back what I said!'),
    'st_sim_meout_02': ('02', '[deadpan] [dry]', '新人がやられたよ。ちゃんと記録しておくね。', "The new kid's been hit. I'll be sure to make a note of it."),
    'st_sim_meout_c7': ('C7', '[warm] [cheerful]', 'ごめんね新入りさん！ 悪気はないの！ おにぎり半分いる？', 'Oh, sorry, new kid! Nothing personal! Do you want half a rice ball?'),
    'st_sim_out_01': ('01', '[frustrated] [loud]', 'やられた！ 私抜きで負けたら許さないから！', "I'm out! Don't you dare lose this without me!"),
    'st_sim_out_02': ('02', '[deadpan] [dry]', 'やられた。誰か記録しといて。', "I'm out. Somebody make a note of it."),
    'st_sim_out_03': ('03', '[outraged] [fast]', 'えっ、嘘！ 今のなし！ 判定おかしいって！', "What? No! That didn't count! I want that looked at!"),
    'st_sim_out_c5': ('C5', '[elegant] [polite]', 'あら。なんて見苦しい。このことは他言無用ですわ。', 'Oh. How very undignified. We shall not speak of this.'),
    'st_sim_out_c6': ('C6', '[outraged] [loud]', '壊れてる！ シミュレーター壊れてるって！ あたしの機体がこんな倒れ方するわけない！', "It's broken! The simulator's broken! My machine would never fall over like that!"),
    'st_sim_out_c7': ('C7', '[warm] [cheerful]', 'あー、あたしは終わり！ みんな、晩ごはんの席取っといて！', "Oh, that's me done! Save me a seat at dinner, everyone!"),
    'st_sim_out_c8': ('C8', '[nervous] [quiet]', 'やられました……みんな、本当にすみません……', "I'm out. I'm so sorry, everyone. I'm sorry."),
    'st_sim_won_01': ('01', '[focused] [firm]', 'まず一勝。調子に乗らないで、まだ終わってないよ。', "That's one to us. Don't let it go to your heads, it isn't over."),
    'st_sim_won_c5': ('C5', '[elegant] [polite]', '礼儀として譲って差し上げただけですわ、篝さん。次はありません。', 'We were merely being polite, Kagari. That ends now.'),
    'st_sim_lost_c5': ('C5', '[elegant] [polite]', 'ありがとう、篝さん。もう少しで勝負になるところでしたわ。', 'Thank you, Kagari. That was very nearly a contest.'),
    'st_sim_lost_03': ('03', '[playful] [fast]', '今のはわざと勝たせたの。みんな見てたよね？ わざとだよね？', 'We let them have that one. Everyone saw us let them have that one, right?'),
    'st_sim_tie_ku': ('KU', '[dry] [amused]', '引き分けだ。誰も何も勝ち取っていない。もう一度。', 'A draw. Nobody has earned anything. Go again.'),
    "st_sim_ku_go": ("KU", "[firm]", "シミュレーター起動。始めろ。", "Simulator live. Begin."),
    "st_sim_ku_hold": ("KU", "[amused]", "そこまで。全機、停止。", "That's the round. All machines, hold."),
    "st_sim_03_r1": ("03", "[playful] [fast]", "よーし、白鷺の顔に一発お見舞いしてやろっと！", "Right, I'm going to put one straight between Shirasagi's eyes!"),
    "st_sim_c5_r1": ("C5", "[elegant] [polite]", "はやぶささん、全部聞こえていますよ。回線が開いているのはご存じ？", "We can hear you, Hayabusa. You do realize this is an open channel?"),
    "st_sim_01_r1": ("01", "[focused] [firm]", "長距離で撃っても弾が跳ねるだけだよ！ 通りを使って距離を詰めて！", "You're only bouncing rounds off them from out here! Use the streets and get in close!"),
    "st_sim_c6_r1": ("C6", "[energetic] [loud]", "突撃ーっ！ 作戦なら、今やってるこれだよ！", "Charge! The plan? This is the plan!"),
    "st_sim_c8_r1": ("C8", "[nervous] [quiet]", "すみません、すみません、撃ちます、すみません！", "Sorry, sorry, I'm firing now, sorry!"),
    "st_sim_02_r2": ("02", "[deadpan] [dry]", "盾か。重いね。誰か斬りかかってきたら、その人のせいってことで。", "A shield, then. It's heavy. If someone runs into it, that's their own fault."),
    "st_sim_c7_r2": ("C7", "[warm] [cheerful]", "負けたチームのおごりって話、まだ有効だよね？ お腹すいた！", "The losers are still buying dinner, aren't they? I'm starving!"),
    "st_sim_c6_r2": ("C6", "[energetic] [loud]", "長刀は誰にも渡さないよ！ 全部まとめて真っ二つにしてやる！", "Nobody's getting this sword off me! I'm cutting the whole lot of you in half!"),
    "st_sim_03_r2": ("03", "[playful] [fast]", "小枯、それ毎回言ってるよね。で、毎回転んでる。", "You say that every time, Kogarashi, and every time you fall over."),
}


def reading(ja):  # names TTS misreads, spoken as kana ("say"; the displayed ja keeps the kanji)
    for k, v in {"新入り": "しんいり", "隣": "となり", "白鷺": "しらさぎ", "小枯": "こがらし", "篝": "かがり", "隼": "はやぶさ", "月影": "つきかげ", "時雨": "しぐれ"}.items():
        ja = ja.replace(k, v)
    return ja


def mission(rnd):
    other = rnd + 1
    b = "" if rnd == 1 else "_b"  # (round two's own words: nothing said twice, the Developer 2026-11-09)
    if rnd == 1:
        talk = ["st_sim_ku_r1", "st_sim_ku_ceil", "st_sim_01_p1", "st_sim_01_p2", "st_sim_03_p1", "st_sim_02_p1", "st_sim_c5_p1", "st_sim_c6_p1", "st_sim_c7_p1", "st_sim_c8_p1", "st_sim_01_ask1"]
        after = ["st_sim_03_r1", "st_sim_c5_r1"]
    else:
        talk = ["st_sim_ku_r2", "st_sim_02_r2", "st_sim_03_q1", "st_sim_c6_r2", "st_sim_03_r2", "st_sim_c5_q1", "st_sim_c8_q1", "st_sim_c7_r2", "st_sim_01_q1"]
        after = []
    # (the planning minute: you can walk, raise the shield and test your gun; Kagari asks, the cue waits on your answer: SimBout.asking)
    standby = [[0.0, "simbout", "setup"], [5.5, "say", talk[0]]] + [["+0.5", "say", t] for t in talk[1:]] + [["+0.2", "simbout", "ask"], ["+0.3", "simbout", "callbacks"]] + [["+0.5", "say", t] for t in after] + [["+1.0", "say", "st_sim_ku_ready" + b], ["+1.5", "say", "st_sim_ku_go" + b], ["+0.2", "simbout", "go"]]
    beats = [
        {"id": "standby", "pilot": "wait", "cues": standby, "until": {"cues": 0.2}, "next": "fight"},
        {"id": "fight", "pilot": "fight", "until": {"sim_over": True}, "next": "result",
         "cues": [[25.0, "say", "st_sim_01_r1"], [45.0, "say", "st_sim_c8_r1"]] if rnd == 1 else []},
        {"id": "result", "pilot": "wait", "cues": [[1.0, "say", "st_sim_ku_hold"], [11.0, "simbout", "next", "intro_sim_%d" % other]] if rnd == 1 else [[1.0, "say", "st_sim_ku_hold_b"], [6.0, "simbout", "home"]]},
    ]
    return {
        "id": "intro_sim_%d" % rnd, "name": "SIMULATOR: ROUND %d" % rnd, "name_ja": "シミュレーター演習", "difficulty": "E", "difficulty_name": "THE INTRO", "simulation": True,
        "order": 2, "category": "story", "intro": True, "story_mission": True, "solo": True, "embark": "boot", "weather": "clear",
        "description": "The new intro's simulator bout (scripts/sim_bout.gd), off the board. Written by tools/intro/gen_sim.py.",
        "steps": [], "slides": [], "briefing": [], "params": [["SIMULATOR", "4 v 4 in a mock city"]], "formations": [],
        "story": {
            "title": "SIMULATOR", "flight_name": "CADETS", "debrief_title": "THE SIMULATOR", "debrief_sub": "シミュレーター演習", "player_label": "04",
            "start": "start", "start_heading": "north", "player_spot": [0.0, 0.0], "queue_expire": 120.0, "cp_casualty_reports": False,
            "points": {"start": [AT[0], AT[1] + 600.0], "north": [AT[0], AT[1] - 2000.0], "base": [AT[0], AT[1]]},
            "liveries": LIVERIES,
            "flight": [{"slot": sl, "cs": cs, "label": cs, "name": nm, "park": [0.0, 0.0], "offset": [0.0, 0.0, 0.0], "flank": [0.0, 0.0, -40.0], "livery": lv,
                        "loadout": FITS[rnd][cs], "tough": True, "skill": dict(SK)} for sl, cs, nm, lv in FLIGHT],
            "beats": beats,
            "sim_bout": {"at": AT, "round": rnd, "duration": 240.0, "me_role": ME_ROLE[rnd], "names": NAMES,
                         "teams": {"A": {"name": "FLIGHT 1", "colour": "#4aa8ff", "edge": 1, "members": A, "cols": [4, 5, 7, 8]},
                                   "B": {"name": "FLIGHT 2", "colour": "#ff4a3c", "edge": -1, "members": B, "cols": [4, 5, 7, 8]}}},
        },
    }


for r in (1, 2):
    with open("data/missions/intro_sim_%d.json" % r, "w", encoding="utf-8", newline="\n") as f:
        json.dump(mission(r), f, ensure_ascii=False, indent=1)
with open("data/radio_lines_intro2.json", "w", encoding="utf-8", newline=chr(10)) as f:
    json.dump({"_doc": "The new intro's simulator bout: radio lines, as data/radio_lines.json 'lines'. Ids st_sim_*, written by tools/intro/gen_sim.py. Voices: node tools/voice/lines.mjs --prefix st_sim_.",
               "lines": {k: dict({"speaker": v[0], "tags": v[1], "ja": v[2], "en": v[3]}, **({"say": reading(v[2])} if reading(v[2]) != v[2] else {})) for k, v in LINES.items()}}, f, ensure_ascii=False, indent=1)
print("wrote the two rounds")
