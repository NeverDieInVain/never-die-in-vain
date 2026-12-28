# The intro (scripts/intro.gd): source of data/intro/*.json. Run from anywhere: python tools/intro/<this>.py
# The intro's talks, scenes 6-8 and the quiz.
import json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
os.chdir(r"C:\Claude Code\Fourth Project")
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "talks_lib.py"), encoding="utf-8").read())

# ---------------------------------------------------------------- 6. first class
write("class_intro", [
    ("*", "The classroom. Seven faces turn as you come in; four of them you haven't met."),
    ("yashiro", "Ah, our transfer. Sit anywhere there's a chair. Back left, next to Hayabusa, is the only one left, so that's anywhere.",
     "ああ、転属の子ね。空いてる席にどうぞ。といっても、残ってるのは後ろの左、はやぶさの隣だけだけど。"),
    ("yashiro", "I'm Lieutenant Yashiro. I teach tactics, I run intelligence, and I mark your passing-out exercise. Before we start, let's have the other flight say hello. Shirasagi?",
     "屋代です。戦術を教えて、情報を担当して、あなたたちの卒業演習の採点もします。始める前に、もう一つの小隊から自己紹介を。白鷺さん？"),
    ("shirasagi", "Shirasagi, from Kyoto. I lead the second flight. I've heard a great deal about Tsuiki's training. I'm sure you'll show us all how it's done.",
     "京都から参りました、白鷺と申します。第二小隊の隊長を務めております。築城の訓練のお噂はかねがね。きっと私たちにお手本を見せてくださるのでしょうね。"),
    ("hayabusa", "(whispering) She means 'good luck, loser.' That's how Kyoto people say it.", "（小声で）『せいぜい頑張れば？』って意味だよ。京都の人はああ言うの。"),
    ("kogarashi", "Kogarashi! Muroran, Hokkaido! I'm the one who actually knows how the machines work, so if yours makes a funny noise, come and find me before you go to the crew. They'll just hit it.",
     "こがらし！　北海道の室蘭！　機械のこと本当に分かってるのは私だけだから、機体が変な音出したら整備班より先に私のとこ来て。あいつら叩くだけだから。"),
    ("ibuki", "I'm Ibuki. From a farm in Iwate. It's nice to meet you. If you get hungry at night, I always have rice crackers. Always.",
     "いぶきです。岩手の農家から来ました。よろしくね。夜にお腹が空いたら言って。おせんべい、いつも持ってるから。いつも。"),
    ("shigure", "Sh-Shigure. Sendai. Um. I'm... I came top in the written exams. That's all. Sorry. Hello.",
     "し、時雨です。仙台です。えっと……筆記試験は、一番でした。それだけです。すみません。よろしくお願いします。"),
    ("yashiro", "Thank you. Now. Revision. You all passed the theory, so this should be easy. I'll ask, you answer. Our new arrival first, since everyone else has had two weeks of me.",
     "ありがとう。では、復習です。理論はみんな合格しているから、簡単なはず。私が聞いて、あなたたちが答える。まずは新しい子から。ほかのみんなは二週間、私に付き合ってきたからね。"),
])

QUIZ = {
    "_doc": "Yashiro's review questions (scripts/intro.gd _quiz): each 'ask' line(s), the choices (one ok), her reply to a right answer and the dressing-down for a wrong one. Just for fun: wrong answers are never a game over. vo ids in_quiz_*.",
    "speakers": {},
    "questions": [
        {"ask": [("yashiro", "A Laser-class group is reported in your sector. What is the first thing you do?", "担当区域でレーザー級の群れが報告されました。最初にやることは？")],
         "options": [("Climb, to get a better look at them.", "上昇して、よく見えるようにする。", False),
                     ("Drop to NOE and keep below the ridge line.", "NOEに降りて、稜線より下に隠れる。", True),
                     ("Fire chaff and hold your altitude.", "チャフを撒いて、高度を維持する。", False)],
         "right": [("yashiro", "Correct. Height is death. They see you, they shoot you, and they don't miss.", "正解。高度は死です。見られたら撃たれる。そして彼らは外さない。")],
         "wrong": [("yashiro", "No. Height is death. If a Laser-class can see you, it has already killed you; it just hasn't finished yet. Down, low, behind the ground. Every time.",
                    "違います。高度は死です。レーザー級に見られた時点で、あなたはもう死んでいる。まだ終わっていないだけ。低く、地面の陰に。毎回です。"),
                   ("yashiro", "Write that one in your notebook twice.", "それはノートに二回書いておきなさい。")]},
        {"ask": [("yashiro", "Why do we avoid hovering in a fight?", "戦闘中、ホバリングを避けるのはなぜ？")],
         "options": [("It burns propellant fast, and you're a target that isn't moving.", "推進剤を大量に食うし、止まった的になるから。", True),
                     ("It overheats the rifles.", "ライフルが過熱するから。", False),
                     ("It's against regulations.", "規則で禁止されているから。", False)],
         "right": [("yashiro", "Good. Jump, land, move. Hover only when you have to, and never for long.", "よろしい。跳んで、降りて、動く。ホバリングは必要なときだけ、短く。")],
         "wrong": [("yashiro", "No. Hovering eats your propellant, and a machine hanging still in the air is the easiest target there is. The rifles don't care either way.",
                    "違います。ホバリングは推進剤を食いつぶすし、宙に止まっている機体はいちばん簡単な的です。ライフルは関係ありません。")]},
        {"ask": [("yashiro", "A Tank-class has latched onto your machine's leg. What now?", "戦車級が機体の脚に取り付きました。どうする？")],
         "options": [("Keep flying. It'll fall off on its own.", "そのまま飛ぶ。そのうち落ちる。", False),
                     ("Get it off now: a hard manoeuvre to throw it, or the knife.", "すぐに剥がす。急機動で振り落とすか、ナイフで。", True),
                     ("Eject before it reaches the cockpit.", "コックピットに届く前に脱出する。", False)],
         "right": [("yashiro", "Yes. Right away. One becomes three, three become a pile, and a pile becomes a funeral.", "そう、すぐに。一匹は三匹になり、三匹は山になり、山は葬式になる。")],
         "wrong": [("yashiro", "No. They don't fall off. They chew. One becomes three, three become a pile, and a pile becomes a funeral. You throw it off, or you cut it off, now.",
                    "違います。落ちません。噛むんです。一匹は三匹に、三匹は山に、山は葬式になる。振り落とすか、切り落とすか。今すぐに。"),
                   ("shigure", "(very quietly) ...Pile becomes a funeral.", "（すごく小さな声で）……山は、葬式になる。")]},
        {"ask": [("yashiro", "A Destroyer-class is charging you head on. Where do you shoot it?", "突撃級が正面から突っ込んできます。どこを撃つ？")],
         "options": [("Straight into the front plate, before it reaches you.", "届く前に、正面の装甲に撃ち込む。", False),
                     ("Get out of its way, then hit the soft back and legs from the side or behind.", "進路から外れて、横か後ろから柔らかい背中と脚を撃つ。", True),
                     ("Its eyes.", "目を撃つ。", False)],
         "right": [("yashiro", "Exactly. Its front is a wall. Step aside like a matador and shoot it in the back as it goes by.", "その通り。正面は壁です。闘牛士みたいに横に避けて、通り過ぎる背中を撃つ。")],
         "wrong": [("yashiro", "No. The front of a Destroyer-class will stop almost anything you can carry. You step aside, and you shoot its back as it goes by.",
                    "違います。突撃級の正面は、あなたが持てるほとんどの弾を止めます。横に避けて、通り過ぎる背中を撃つの。"),
                   ("kogarashi", "(whispering) Eyes! Ha!", "（小声で）目！　はは！"),
                   ("yashiro", "Kogarashi, you said 'the horns' last week.", "こがらしさん、先週あなたは『角』って答えたわよ。")]},
        {"ask": [("yashiro", "Your flight lead calls 'weapons hold'. What does that mean?", "小隊長が『ウェポンズ・ホールド』と言いました。意味は？")],
         "options": [("Don't fire until the lead frees weapons.", "隊長が射撃を許可するまで撃たない。", True),
                     ("Hold your rifle tight; contact is coming.", "ライフルをしっかり持て、接敵が近い。", False),
                     ("Fire at Laser-class only.", "レーザー級だけを撃て。", False)],
         "right": [("yashiro", "Right. Hold means hold. Your lead can see things you can't.", "正解。ホールドはホールド。隊長にはあなたに見えないものが見えている。")],
         "wrong": [("yashiro", "No. It means you do not fire until your lead frees weapons. Your lead can see things you can't, and one nervous trigger can bring a whole wave down on a flight.",
                    "違います。隊長が許可するまで撃たないこと。隊長にはあなたに見えないものが見えているし、一発の焦った引き金が、群れ全部を小隊に呼び寄せることもある。")]},
        {"ask": [("yashiro", "Last one. What does NOE stand for?", "最後。NOEは何の略？")],
         "options": [("No Operational Engagement.", "ノー・オペレーショナル・エンゲージメント。", False),
                     ("Night Observation Equipment.", "ナイト・オブザベーション・イクイップメント。", False),
                     ("Nap of the earth: flying as low as the ground will let you.", "ナップ・オブ・ジ・アース。地面すれすれの低空飛行。", True)],
         "right": [("yashiro", "Nap of the earth. Good. You'll spend most of your life down there.", "ナップ・オブ・ジ・アース。よろしい。あなたは人生のほとんどをそこで過ごすことになるわ。")],
         "wrong": [("yashiro", "Nap of the earth. Flying as low as the ground lets you. You'll spend most of your flying life down there, so I would like you to at least know its name.",
                    "ナップ・オブ・ジ・アース。地面が許す限りの低空飛行。あなたは飛行時間のほとんどをそこで過ごすのだから、名前くらいは覚えておいてほしいわね。")]},
    ],
    "close": [("yashiro", "That's enough for today.", "今日はここまで。")],
}


def q_lines(name, lines, n):
    return build(name, lines, n)


qn = [0]
quiz = {"_doc": QUIZ["_doc"], "speakers": {}, "questions": [], "close": []}
for q in QUIZ["questions"]:
    quiz["questions"].append({"ask": q_lines("quiz", q["ask"], qn),
                              "options": [{"en": o[0], "ja": o[1], "ok": o[2]} for o in q["options"]],
                              "right": q_lines("quiz", q["right"], qn), "wrong": q_lines("quiz", q["wrong"], qn)})
quiz["close"] = q_lines("quiz", QUIZ["close"], qn)
json.dump(quiz, open(OUT + "/class_quiz.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)

write("class_end_good", [
    ("yashiro", "Very good. Tsuiki did its job. Shigure, it looks like you have some competition.", "とてもよくできました。築城はちゃんと仕事をしたみたいね。時雨さん、ライバルができたわよ。"),
    ("shigure", "...I-I'll study harder.", "……も、もっと勉強します。"),
    ("yashiro", "Everyone else: what you know in this room is worth nothing if it isn't still there when you're scared. Boring pilots come home. Be boring tomorrow. Dismissed.",
     "ほかのみんなも。この部屋で知っていることは、怖いときにも残っていなければ意味がない。退屈なパイロットほど帰ってくる。明日は退屈でいなさい。解散。"),
])
write("class_end_mid", [
    ("yashiro", "Not bad, not good. You know enough to fly and not quite enough to come home. That gap is what kills cadets.", "悪くはないけど、よくもない。飛ぶには足りても、帰ってくるにはまだ足りない。その差が訓練生を殺すの。"),
    ("yashiro", "Read your notes tonight. All of you. Boring pilots come home. Dismissed.", "今夜はノートを読み返しなさい。全員よ。退屈なパイロットほど帰ってくる。解散。"),
])
write("class_end_poor", [
    ("yashiro", "Hm.", "……ふむ。"),
    ("yashiro", "I'm not going to shout at you. You've had a long day and a long bus ride. But I want you to understand me: you study, or you don't pass out. And if you don't pass out, you don't fly with them.",
     "怒鳴ったりはしません。長い一日で、長いバスだったものね。でも、これだけは分かって。勉強しなさい。でなければ卒業できない。卒業できなければ、この子たちと一緒には飛べない。"),
    ("yashiro", "Shigure, you'll lend our transfer your notes tonight.", "時雨さん、今夜あなたのノートを転属の子に貸してあげて。"),
    ("shigure", "Y-yes, ma'am! They're colour-coded!", "は、はい！　色分けしてあります！"),
    ("yashiro", "Boring pilots come home. Dismissed.", "退屈なパイロットほど帰ってくる。解散。"),
])

# ---------------------------------------------------------------- 7. the evening
write("evening_open", [
    ("*", "Dinner was curry. Hayabusa put hers on the rice. Now the lobby is warm and loud, the windows dark, and the class has spread out across it."),
    ("ibuki", "Hey! New one! Come and sit down, you've been walking around all day. Do you want a rice cracker? I have rice crackers.",
     "おーい、新人さん！　座りなよ、一日中歩きっぱなしでしょ。おせんべい食べる？　あるよ、おせんべい。"),
])
write("chat_hayabusa", [
    ("hayabusa", "Cards! You play cards? Kogarashi cheats, so you'll be on my side.", "トランプ！　できる？　こがらしはズルするから、あんたは私の味方ね。"),
    ("kogarashi", "I do not cheat! I count. Counting is a skill. Mechanics count things. Bolts. Cards. Your money.",
     "ズルしてない！　数えてるだけ！　数えるのは技術なの。整備士はなんでも数えるんだよ。ボルトとか、カードとか、あんたのお金とか。"),
    ("hayabusa", "See? She admits it.", "ほら、認めた。"),
    ("kogarashi", "By the way, your trainer's left knee actuator has been sticking. I told the crew. They hit it with a wrench and said it was fine. If it clunks on landing, that's the knee, not you.",
     "そうだ、あんたの訓練機、左膝のアクチュエーターが引っかかってる。整備班に言ったら、レンチで叩いて『大丈夫』だって。着地でガコンっていったら、それは膝のせい。あんたのせいじゃないから。"),
    ("?", [
        ("Thanks. I'll keep it in mind.", "ありがとう。覚えておく。", [
            ("kogarashi", "See, this one's polite. I like this one. You can stay.", "ほら、この子は礼儀正しい。気に入った。いていいよ。")]),
        ("So it does pull to the left.", "じゃあ、やっぱり左に流れるんだ。", [
            ("hayabusa", "Don't you start!", "あんたまで言わないで！"),
            ("kogarashi", "Ha! Tsukikage was right!", "はは！　つきかげの言う通りじゃん！")]),
    ]),
])
write("chat_ibuki", [
    ("ibuki", "Here. Soy sauce ones. My grandma sends a box every month. She thinks the army doesn't feed us.", "はい、醤油味。おばあちゃんが毎月一箱送ってくれるの。軍隊はご飯を食べさせてくれないと思ってるんだ。"),
    ("ibuki", "Are you nervous? About the exercise? I am. It's only paint, but I keep dreaming that I'm the first one out.",
     "緊張してる？　演習。私はしてる。ペンキだけなのにね、自分が最初にやられる夢ばっかり見るの。"),
    ("?", [
        ("A bit.", "少し。", [
            ("ibuki", "Good. Then it's not just me. We'll be nervous together, and then it'll be over, and then we'll eat.", "よかった。私だけじゃないんだ。一緒に緊張して、終わったら、ご飯食べよう。")]),
        ("Not really.", "そうでもない。", [
            ("ibuki", "Wow. Okay. Then I'll stand behind you. Big sister's orders.", "すごい。じゃあ、私はあなたの後ろに立とうっと。お姉さん命令です。")]),
    ]),
])
write("chat_shigure", [
    ("*", "Shigure is curled in the corner of the sofa behind a tower of notebooks."),
    ("shigure", "Oh! Um. Hello. I'm just... revising. Laser-class engagement envelopes. It's fine. You don't have to talk to me. People usually don't.",
     "あっ！　えっと、こんばんは。ちょっと、復習を……レーザー級の交戦範囲の。大丈夫です。話しかけなくていいですよ。みんな、だいたいそうなので。"),
    ("?", [
        ("Can I look at your notes?", "ノート、見せてもらってもいい？", [
            ("shigure", "R-really? Yes! Here. Red is for things that kill you, blue is for things that kill you slower, and green is for regulations.",
             "ほ、本当ですか？　どうぞ！　赤は死ぬこと、青はゆっくり死ぬこと、緑は規則です。"),
            ("shigure", "...Most of it is red.", "……ほとんど赤です。")]),
        ("You came top. That's impressive.", "筆記一番なんでしょ。すごいね。", [
            ("shigure", "It's only paper. In the simulator, when the alarms start, I... freeze. Everything I know goes white. Please don't tell anyone. Everyone knows. But please don't tell them.",
             "紙の上だけです。シミュレーターで警報が鳴ると、私……固まっちゃうんです。知ってること全部、真っ白になって。誰にも言わないでください。みんな知ってますけど。でも、言わないでください。")]),
    ]),
])
write("chat_kagari", [
    ("shirasagi", "...a pincer from the east side of the village is obvious, Kagari. Obvious is not the same as wrong.", "……村の東側からの挟撃が見え見えだと言うのですか、かがりさん。見え見えと間違いは、同じではありませんわ。"),
    ("kagari", "And I'm saying obvious is what gets your number two painted while you're admiring your own plan.", "見え見えだから、自分の作戦に見とれてる間に二番機が塗られるのよ。"),
    ("shirasagi", "Ah. Our transfer. Kagari and I were just discussing how my flight is going to win tomorrow.", "あら、転属の方。ちょうど、明日わたくしの小隊がどう勝つか、かがりさんとお話ししていたところですの。"),
    ("kagari", "She's been discussing it for two weeks.", "二週間ずっとその話よ。"),
    ("shirasagi", "And I shall go on discussing it until it's true. Good night, both of you. Do get some sleep. I would hate to win against tired people.",
     "そして本当になるまで話し続けますわ。おやすみなさい、お二人とも。よく眠ってくださいね。疲れた方々に勝っても、つまりませんもの。"),
    ("*", "She goes. Kagari watches her leave and, despite herself, smiles."),
    ("kagari", "She's the best formation flyer in the class, and she knows it. Don't let her get in your head. Fly your own fight and stay near me.", "クラスで一番の編隊飛行の腕。本人も分かってる。のまれないで。自分の戦いをして、私のそばにいて。"),
])
write("chat_tsukikage", [
    ("*", "Tsukikage is feeding coins into the Peepmaster, slowly, one at a time, glaring at it."),
    ("tsukikage", "It's eaten three. If it eats the fourth, I'm going to let Hayabusa kick it, and I'm going to watch.", "三枚飲まれた。四枚目も飲んだら、はやぶさに蹴らせる。そして私はそれを見てる。"),
    ("*", "The machine thinks about it, then drops a can of Croaka-Cola. Then a second one."),
    ("tsukikage", "...Huh. Here. Don't tell her. She'll think it works.", "……へえ。はい、あげる。あの子には言わないで。効くと思われるから。"),
    ("tsukikage", "Hotaru Flight should be back from their first patrol tomorrow night, after our exercise. Lieutenant Tachibana promised everyone curry if none of them got lost. Hayabusa's been planning to crash it.",
     "蛍小隊、明日の夜、私たちの演習のあとには初哨戒から戻るはず。立花中尉、誰も迷子にならなかったらカレーをおごるって約束したんだって。はやぶさは乱入する気満々よ。"),
])
write("evening_bed", [
    ("*", "The base goes quiet in stages: the last door, the last laugh in the corridor, a truck crossing the apron, and then just the wind on the window."),
    ("*", "The photo from the beach is propped against the terminal. Somewhere a long way north, Hotaru Flight are sleeping in their machines."),
    ("*", "Tomorrow, you pass out."),
])

# ---------------------------------------------------------------- 8. the briefing
write("briefing_kagari", [
    ("*", "The morning of the exercise. The class in hardsuits, the screen on, and Kagari at the front with a pointer. Captain Kurenai leans against the wall with her arms folded."),
    ("kurenai", "Kagari has the briefing. It's her plan as well as her flight, so if you don't like it, take it up with her afterwards. Go ahead.",
     "ブリーフィングはかがりが行う。作戦も小隊も彼女のものよ。気に入らなければ、あとで本人に言いなさい。始めて。"),
    ("kagari", "Thank you, ma'am. The passing-out exercise is a four-against-four bout at Minamida, the village two kilometres north of the base. It's been evacuated, and the training command uses it as an urban range.",
     "ありがとうございます。卒業演習は、基地の北二キロにある南田村での四対四の模擬戦です。住民は避難済みで、教育隊が市街地訓練場として使っています。"),
    ("kagari", "Flight one: me, Tsukikage, Hayabusa, and our transfer. Flight two: Shirasagi, Kogarashi, Ibuki and Shigure. We start at the south end of the village; they start at the north.",
     "第一小隊は、私、つきかげ、はやぶさ、そして転属の子。第二小隊は、白鷺、こがらし、いぶき、時雨。私たちは村の南端から、向こうは北端から始めます。"),
    ("kagari", "Marker rounds only, from the rifles. The shoulder guns stay locked. Four paint hits on a machine and it's out: it stops firing, walks to the edge of the range and stands down. The last flight with anyone standing wins.",
     "使うのはライフルの模擬弾だけ。肩の砲はロックされたまま。一機に四発当たったら撃墜判定。射撃をやめて、訓練場の端まで歩いて待機。最後まで誰かが残っていた小隊の勝ち。"),
    ("kagari", "Lieutenant Yashiro runs range control and keeps the score. The captain will be watching from the hill.", "屋代中尉が訓練場の管制と採点を担当します。大尉は丘の上から見ています。"),
    ("kurenai", "And so will I be marking. Win or lose, I want to see a flight that fights together. A flight of four heroes is just four targets.", "私も採点するわよ。勝っても負けても、一緒に戦う小隊が見たい。英雄が四人いても、それは的が四つあるだけ。"),
    ("kagari", "Our plan: we go up the main street in two pairs, one each side, and we keep each other in sight. Shirasagi will try to come round the east side, because she always does. We let her, and we're waiting.",
     "作戦。私たちは二機ずつに分かれて大通りの両側を進む。互いに見える距離を保って。白鷺は東側から回り込んでくる。いつもそうだから。回り込ませて、待ち伏せる。"),
    ("hayabusa", "And if she doesn't come round the east side?", "東側から来なかったら？"),
    ("kagari", "Then we improvise, and you'll enjoy that more anyway.", "そのときは臨機応変に。あなたはそっちのほうが楽しいでしょ。"),
    ("kurenai", "One more thing. Try not to flatten the houses. The training command sends me the bill, and I send it to whoever knocked them down.",
     "もうひとつ。家をなるべく踏み潰さないこと。教育隊は請求書を私に回してくる。私はそれを、壊した本人に回す。"),
    ("kagari", "That's all. Mount up. Hangar in ten minutes.", "以上です。搭乗準備。十分後に格納庫で。"),
])
print("ok scenes 6-8")
