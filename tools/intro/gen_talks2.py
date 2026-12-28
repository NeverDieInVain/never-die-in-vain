# THE NEW INTRO'S TALKS (docs/story/intro_v2_design.md; scripts/iso_intro.gd): writes data/intro/i2_*.json and the quiz
# (StoryDialogue's format; voices: node tools/voice/intro_vo.mjs --only i2_<talk>, the lines' "ja" recorded, audio/intro/<vo>.ogg).
# python tools/intro/gen_talks2.py
import json, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
n = {}


# names TTS misreads, spoken as kana (the "say" reading; the displayed ja keeps the kanji)
READ = {"シミュレーター": "しみゅれーたー", "各組": "かくくみ", "盾": "たて", "午後": "ごご", "角": "かど", "命令": "めいれい", "隣": "となり", "新入り": "しんいり", "努力": "どりょく", "大尉、": "たいい、", "隼": "はやぶさ", "小枯": "こがらし", "篝": "かがり", "白鷺": "しらさぎ", "紅大尉": "くれない大尉", "屋代": "やしろ", "伊吹": "いぶき", "時雨": "しぐれ", "月影": "つきかげ", "机": "つくえ", "大尉": "たいい", "訓練生": "くんれんせい", "もう一回": "もういっかい"}


def L(talk, who, en, ja):
    n[talk] = n.get(talk, 0) + 1
    d = {"who": who, "en": en, "ja": ja, "vo": "%s_%02d" % (talk, n[talk])}
    say = ja
    for k, v in READ.items():
        say = say.replace(k, v)
    if say != ja:
        d["say"] = say
    return d


def S(text):
    return {"stage": text}


def dict(d=None, **kw):  # (a line with extra fields: its slide)
    d = {} if d is None else d
    d.update(kw)
    return d


T = {}
t = "i2_kurenai"
T[t] = [
    L(t, "kurenai", "So you're the transfer. Let me see your papers. You can relax; I don't bite.", "君が転属してきた訓練生か。書類を見せてくれ。そう固くなるな、噛みつきはしない。"),
    S("She reads them the way she'd read a map, quickly and all the way to the edges."),
    L(t, "kurenai", "Your training scores are decent. The written work... your last instructor marked that rather generously.", "訓練成績は悪くない。筆記は……前の教官がずいぶん甘くつけてくれたようだな。"),
    L(t, "kurenai", "I'm Captain Kurenai. You'll finish your training here with the other seven cadets. If you all meet my standards, you'll graduate as pilots.", "紅大尉だ。残りの課程は、ほかの七人と一緒にここで受けてもらう。全員が私の基準を満たせば、衛士として卒業だ。"),
    L(t, "kurenai", "You know why we're short of time. The BETA aren't waiting for anyone to finish their homework, and every machine on the continent needs someone in it.", "時間がない理由は分かっているな。BETAは君たちの宿題が終わるのを待ってくれない。大陸では一機でも多くの機体に、一人でも多くの衛士が要るんだ。"),
    L(t, "kurenai", "It's late, and you've been travelling all day. Lessons can wait until morning. Ibuki! Find them a room before they fall asleep right here.", "もう遅いし、一日中移動してきたんだろう。授業は明日の朝からでいい。伊吹！ ここで寝られる前に、部屋へ案内してやってくれ。"),
    L(t, "ibuki", "Yes, Captain! Hello! I'm Ibuki. Come on, it's this way. Have you eaten? You look as if you haven't eaten.", "はい、大尉！ こんにちは、伊吹です。こっちこっち。ごはんは食べた？ 食べてない顔してるよ。"),
]
t = "i2_ibuki"
T[t] = [
    L(t, "ibuki", "Here we are, all the cadets are along this hall. Pick any room nobody's claimed. They're all exactly as small as each other.", "着いたよ。訓練生の部屋はこの廊下に全部あるの。空いてる部屋ならどこでもいいよ。どこも同じくらい狭いから。"),
    L(t, "ibuki", "Just sign in at the desk and it's yours. Sleep well, because Lieutenant Yashiro's first class is early, and she always notices.", "机で手続きすれば、そこがあなたの部屋。ゆっくり寝てね。屋代中尉の授業は朝早いし、あの人、居眠りは絶対に見逃さないから。"),
]
t = "i2_sleep"
T[t] = [
    S("The bed is thin and the blanket smells of machine oil. You mean to unpack first. You really do."),
]
t = "i2_nap"
T[t] = [
    S("Warm air. A voice going on, kindly, a long way off. Somebody is laughing, and you have a nasty feeling that it's about you."),
    L(t, "yashiro", "...and that is why the first landing changed everything. Good morning. I'm so glad you could join us.", "……というわけで、最初の着陸ユニットがすべてを変えたんです。おはようございます。来てくれて本当に嬉しいわ。"),
    L(t, "kogarashi", "Ahaha! Look at the desk! It's left a line right across their face!", "あはははっ！ 見て見て、ほっぺたに机の跡がついてる！"),
    L(t, "hayabusa", "Oh, don't wake them, Lieutenant, they were having such a lovely time. I think they were dreaming about passing this course.", "あーあ、起こしちゃダメですよ中尉。せっかくいい夢見てたのに。きっとこの課程に合格する夢ですよ。"),
    L(t, "shirasagi", "How refreshing. Most people wait until the second day before they stop trying.", "新鮮ですわね。普通は二日目くらいまでは努力するふりをなさるものですけれど。"),
    L(t, "tsukikage", "You've got drool on your sleeve. No, the other one.", "袖、よだれついてる。そっちじゃない、反対。"),
    L(t, "kagari", "That's enough, everyone. And you, sit up straight. We all get marked down together in this class, so you'd better not make a habit of it.", "みんな、そのくらいにして。あなたも背筋を伸ばして。このクラスは連帯責任なんだから、癖にしないでよね。"),
    L(t, "shigure", "It's... um... Kashgar. In case she asks you. That's all.", "あの……カシュガルです。もし聞かれたら……それだけです。"),
    L(t, "yashiro", "Thank you, Shigure, that was very helpful, and very audible. Since our new cadet has clearly done all this already, let's see what they remember. Stand up, please.", "ありがとう時雨さん、とても親切で、とてもよく聞こえました。新しい訓練生はもう全部ご存知のようだから、覚えていることを聞かせてもらいましょう。立ってください。"),
]
t = "i2_class_end"
T[t] = [
    L(t, "yashiro", "All right, sit down. Now I know where we need to begin. I'll lend you my notes; I think you'll need them.", "はい、座っていいですよ。どこから始めればいいかは分かりました。私のノートを貸しますね。たぶん必要でしょうから。"),
    L(t, "yashiro", "That's all for this morning. Captain Kurenai has you in the simulators later, so stretch your legs and don't wander too far. You'll hear the call when she wants you.", "午前の授業はここまで。このあと紅大尉のシミュレーター訓練がありますから、少し体を伸ばしてきなさい。遠くへ行かないでね。呼び出しがあったら集合です。"),
    L(t, "hayabusa", "Simulators! Oh, you picked a good day to turn up. Come and find me before then, I'll tell you who to be scared of. It's me.", "シミュレーター！ いい日に来たじゃん。始まる前に声かけてよ、誰に気をつければいいか教えてあげる。あたしだけど。"),
]
t = "i2_pa"
T[t] = [
    S("The PA crackles along the corridors."),
    L(t, "kurenai", "All cadets, report to the briefing room now. Whoever arrives last cleans the simulator pods.", "訓練生は全員、今すぐブリーフィングルームへ来い。最後に来た者には、シミュレーターポッドを掃除してもらう。"),
]
t = "i2_brief"
T[t] = [
    L(t, "kurenai", "Sit down, all of you. Today you're going to fight each other, and I'm looking forward to it more than I should.", "全員座れ。今日は君たち同士で戦ってもらう。正直、私は少し楽しみにしている。"),
    L(t, "kurenai", "Four against four in a mock city, over two rounds. You win by destroying or disabling every machine on the other team. The simulator makes the call, and nobody gets hurt, whatever Kogarashi may have told you.", "模擬市街で四対四、二本勝負だ。相手チームの機体をすべて撃破するか、行動不能にすれば勝ち。判定はシミュレーターが下す。小枯が何を言ったか知らんが、怪我はしない。"),
    L(t, "kurenai", "You already know the controls, so I won't teach them again. Keep low when you fly, use the streets for cover, and don't stand out in the open admiring the view.", "操縦方法はもう分かっているはずだ。そこは繰り返さない。飛ぶなら低く、通りを遮蔽に使え。開けた場所で景色に見とれているなよ。"),
    L(t, "kurenai", "Now listen, because cadets always forget this. A TSF is hard to damage at range. Rounds lose force quickly, and from a few hundred metres away they'll usually bounce off. Shooting from farther out will only tell the enemy where you are.", "ここはよく聞け。訓練生は決まって忘れる。戦術機は遠距離からでは、なかなか損傷を与えられない。弾はすぐに威力を失って、数百メートルも離れれば大抵は弾かれる。遠くから撃っても、自分の位置を教えるだけだ。"),
    L(t, "kurenai", "Up close, they'll do the job. Each team has two machines with a shield and a machine gun, one with the long Support gun, which takes both hands and still bites from far off, and one with a sword. A sword weighs more than a truck, and one solid hit finishes any machine. Some of you will swap equipment for the second round.", "近づけば効く。各チームは、盾と機関銃の機体が二機、両手で扱う長砲身の支援火器が一機、それに長刀が一機だ。支援火器なら遠くからでも通る。長刀はトラックより重く、まともに当たればどんな機体も終わりだ。第二戦では装備を替えてもらう者もいる。"),
    L(t, "kurenai", "Kagari's team will face Shirasagi's. The losing team cleans the pods afterward. Get to the hangar.", "篝のチームと白鷺のチームで戦ってもらう。負けたチームは、あとでポッドを掃除しろ。格納庫へ移動。"),
    L(t, "shirasagi", "Do try to keep up, Kagari. I'd hate for it to look easy.", "ついていらしてね、篝さん。あまり簡単に勝っては見栄えが悪いですもの。"),
    L(t, "kagari", "You say that every time, and then you lose. Come on, everyone.", "毎回そう言って、結局負けてるじゃない。みんな、行くよ。"),
]
pods_common = [
    L("i2_pods", "kurenai", "That's enough. Out of the pods, all of you, and stop arguing about who cut whom.", "そこまで。全員ポッドから出ろ。誰が誰を斬ったかで揉めるな。"),
]
T["i2_pods_win"] = pods_common + [
    L("i2_pods_win", "hayabusa", "Did you see that? Everyone saw that, right? Please tell me someone recorded it!", "見た？ 今の、みんな見たよね？ 誰か録画してるよね！"),
    L("i2_pods_win", "kogarashi", "The simulator's broken! My machine would never fall over like that! The cleaning cloths can wait, I want a rematch!", "シミュレーターが壊れてるんだって！ あたしの機体があんな転び方するわけない！ 掃除はあと、もう一回！"),
]
T["i2_pods_lose"] = pods_common + [
    L("i2_pods_lose", "kogarashi", "Hah! We won, we won! You lot can start with pod three, somebody was sick in it last week!", "やったー！ 勝った勝った！ そっちは三番ポッドから掃除してね、先週誰か吐いてたから！"),
    L("i2_pods_lose", "tsukikage", "We lost to Kogarashi. I'd rather that didn't go in my record.", "小枯に負けた。人事記録には残さないでほしい。"),
]
T["i2_pods_draw"] = pods_common + [
    L("i2_pods_draw", "ibuki", "One each! So nobody has to clean anything, right? Right, Captain? And then we can eat?", "一勝一敗！ じゃあ誰も掃除しなくていいよね？ ね、大尉？ それでごはんにしていい？"),
    L("i2_pods_draw", "tsukikage", "Everyone cleans, Ibuki. That's what happens when we draw here.", "全員で掃除だよ、伊吹。ここでは引き分けるとそうなる。"),
]
t = "i2_pods_end"
T[t] = [
    L(t, "kurenai", "Quiet. That was a mess, and you were all enjoying yourselves far too much. Still, it's the best work I've seen from a class in quite a while.", "静かに。ひどく雑だったし、君たちは楽しみすぎだ。だが、ここしばらく見たクラスの中では一番よかった。"),
]


def Q(ask, ask_ja, opts, ok, right, wrong, i):
    return {"ask": [{"who": "yashiro", "en": ask, "ja": ask_ja, "vo": "i2_quiz_a%d" % i}],
            "options": [{"en": o[0], "ja": o[1], "ok": j == ok} for j, o in enumerate(opts)],
            "right": [{"who": right[0], "en": right[1], "ja": right[2], "vo": "i2_quiz_r%d" % i}],
            "wrong": [{"who": wrong[0], "en": wrong[1], "ja": wrong[2], "vo": "i2_quiz_w%d" % i}]}


quiz = {
    "_doc": "Yashiro's questions in the new intro (scripts/iso_intro.gd): for the laugh, wrong answers are never a game over; the score only picks the closing line. tools/intro/gen_talks2.py.",
    "speakers": {},
    "questions": [
        Q("Where on Earth did the first BETA landing unit come down?", "BETAの着陸ユニットが、地球で最初に落ちた場所は？",
          [("Kashgar, in China.", "中国のカシュガル。"), ("Athabasca, in Canada.", "カナダのアサバスカ。"), ("On the Moon?", "月……ですか？")], 0,
          ("yashiro", "Kashgar, in 1973. Correct, although I think you had some help from the front row.", "カシュガル、1973年。正解です。前の席から少し助けがあったようだけれど。"),
          ("yashiro", "No, that was Kashgar, in 1973. Shigure did tell you, and so did half the room.", "いいえ、カシュガル、1973年です。時雨さんが教えてくれたでしょう？ 教室の半分にも聞こえていましたよ。"), 1),
        Q("In what year did humanity first fight the BETA on the Moon?", "人類が月面で初めてBETAと戦ったのは、何年ですか？",
          [("1958", "1958年"), ("1967", "1967年"), ("1973", "1973年")], 1,
          ("yashiro", "1967. Very good, the Lunar War. You see, it's all still in there somewhere.", "1967年、月面戦争。よくできました。ちゃんと頭の中に入っているじゃない。"),
          ("kogarashi", "It's 1967! Even I know that one, and I only read the bits with engines in!", "1967年だよ！ エンジンのとこしか読まないあたしでも知ってるのに！"), 2),
        Q("What does TSF stand for?", "TSFは何の略？",
          [("Tactical Surface Fighter.", "戦術歩行戦闘機（Tactical Surface Fighter）。"), ("Tactical Strike Frame.", "戦術打撃フレーム（Tactical Strike Frame）。"), ("Terrain Skimming Fighter.", "地形滑走戦闘機（Terrain Skimming Fighter）。")], 0,
          ("yashiro", "Yes, and I'm relieved, given what you'll be climbing into this afternoon.", "そうです。今日の午後に乗り込むものの名前ですからね、ほっとしました。"),
          ("tsukikage", "You're climbing into one this afternoon. It would help to know what it's called.", "今日の午後、それに乗るんだよ。名前くらい覚えておいたほうがいい。"), 3),
        Q("Which class is the reason we don't fly high?", "私たちが高く飛ばない理由は、どの級のせい？",
          [("Destroyer-class.", "突撃級。"), ("Fort-class.", "要塞級。"), ("Laser-class.", "光線級。")], 2,
          ("yashiro", "Laser-class. Keep hold of that one, because it's the answer that keeps you alive.", "光線級。これだけは絶対に忘れないで。あなたの命を守る答えですから。"),
          ("yashiro", "No. It's the Laser-class, and of everything I'll ever ask you, please remember that one.", "いいえ、光線級です。私が聞くことの中で、これだけは本当に覚えておいてください。"), 4),
    ],
}


# ---------------------------------------------------------------- 2026-11-07: the review's round (the Developer: "fixes and do options 3 4 5 6", an evening, then the alarm)

def C(*opts):  # a reply of yours: [(what you say, [lines])]
    return {"choice": [{"en": en, "then": then} for en, then in opts]}


r = "i2_kurenai_r"
T["i2_kurenai"].insert(3, C(
    ("I'll work on it, Captain.", [L(r, "kurenai", "Good answer. We'll see whether it's a true one.", "いい返事だ。本当かどうかは、これから見せてもらう。")]),
    ("The questions were badly written.", [L(r, "kurenai", "Were they? Do tell Lieutenant Yashiro that in the morning. I'd like to be there to watch.", "ほう？ 朝になったら屋代中尉にそう言ってみるといい。ぜひ見物させてもらおう。")]),
    ("(Say nothing.)", [L(r, "kurenai", "You know when to keep quiet. That's more than most of them ever learn.", "黙るべき時を知っているな。それができない者のほうが多い。")]),
))
r = "i2_nap_r"
T["i2_nap"].insert(6, C(
    ("I was resting my eyes.", [L(r, "kogarashi", "With your mouth open?", "口を開けたまま？")]),
    ("Did I miss anything good?", [L(r, "shirasagi", "Only the entire morning. I doubt you'd have noticed it.", "午前中まるごと、ですわ。起きていても、お気づきにならなかったでしょうけれど。")]),
    ("(Wipe the other sleeve.)", [L(r, "ibuki", "It's all right, it happens to everybody. Well, it hasn't yet, but it could.", "大丈夫、誰にでもあることだよ。まあ、まだ誰もやってないけど、これからあるかも。")]),
))

t = "i2_class_good"
T[t] = [L(t, "yashiro", "All right, sit down. That much, and half asleep. I'm not sure whether to be impressed or to worry about the ones who stayed awake.", "はい、座っていいですよ。半分寝ていて、それだけ答えられるなんて。感心するべきか、起きていた人たちを心配するべきか、迷いますね。")]
t = "i2_class_mid"
T[t] = [L(t, "yashiro", "All right, sit down. Half right, which is about how much of you was awake. I'll call that fair.", "はい、座っていいですよ。正解は半分。起きていたのも半分くらいでしたから、それで公平ということにしましょう。")]

t = "i2_walk"
T[t] = [
    L(t, "ibuki", "Everyone ends up in the lobby sooner or later. The rec room's just off it, with the cards, the jukebox and a sofa that's mostly springs.", "みんな、結局はこのロビーに集まるんだよ。休憩室はすぐそこ。カードにジュークボックスに、ほとんどバネだけのソファがあるの。"),
    L(t, "ibuki", "The mission board's in the ready room, on the way to the hangar. There's nothing on it for cadets yet, and that suits me fine.", "作戦ボードは待機室にあるよ、格納庫に行く途中ね。訓練生の分はまだ何も出てないけど、私はそれで全然いいかな。"),
    L(t, "ibuki", "If you hear someone shouting about jump units in the middle of the night, that's Kogarashi. You stop noticing after a while.", "夜中に跳躍ユニットの話を叫んでる声がしたら、それは小枯だから。そのうち気にならなくなるよ。"),
]

t = "i2_free_kagari"
T[t] = [
    L(t, "kagari", "So you're what they've sent me. I lead this flight, which means your mistakes land on my desk. If something's going wrong, tell me before it becomes everybody's problem.", "あなたが来てくれた新入りね。この小隊は私が率いてるから、あなたのミスは私の机に回ってくるの。何か困ったら、みんなの問題になる前に私に言って。"),
    L(t, "kagari", "Here's something for free this afternoon. Everyone watches the street in front of them, and everyone gets shot from the corners. Check your corners.", "午後のために、これはタダで教えてあげる。みんな正面の通りばかり見て、角から撃たれるの。角を確認して。"),
    C(("Understood.", [L(t + "_r", "kagari", "Good. That already puts you ahead of Hayabusa.", "よろしい。それだけでもう隼より上だよ。")]),
      ("Do they really listen to you?", [L(t + "_r", "kagari", "They do when it counts. Ask me again after the simulator.", "肝心な時はね。シミュレーターのあとで、もう一度聞いてみて。")])),
]
t = "i2_free_tsukikage"
T[t] = [
    L(t, "tsukikage", "You're still here. That's more than the last one managed.", "まだいたんだ。前の人より長く持ってるね。"),
    C(("What happened to the last one?", [L(t + "_r", "tsukikage", "He asked too many questions. No, he got transferred. You should see your face.", "質問が多すぎたの。……冗談、転属しただけ。今の顔、見せてあげたいな。")]),
      ("Nice to meet you too.", [L(t + "_r", "tsukikage", "Is it? We'll see.", "そう？ まあ、そのうち分かるよ。")])),
    L(t, "tsukikage", "Keep your shield up when you close with someone. Or don't. Either way, I'll make a note of it.", "距離を詰める時は盾を上げておいて。上げなくてもいいけど。どっちにしても、ちゃんと記録しておくね。"),
]
t = "i2_free_hayabusa"
T[t] = [
    L(t, "hayabusa", "You came! Good, because I promised to tell you who to be scared of. Kogarashi's loud, Shirasagi's mean, and Shigure's quiet until she isn't. But mostly, it's me.", "来たね！ よし、誰を怖がるべきか教える約束だったもんね。小枯はうるさい、白鷺は意地悪、時雨は静かだけど油断できない。でも一番怖いのは、私。"),
    L(t, "hayabusa", "And this one's real, so listen. Kogarashi always comes round the east side. Always. Don't tell her I told you, it's the only edge I've got.", "で、これは本当の話だから聞いて。小枯は絶対に東から回ってくる。絶対。私が言ったって内緒ね、これしか切り札ないんだから。"),
    C(("Why are you telling me?", [L(t + "_r", "hayabusa", "Because you're on my team, and I hate cleaning pods.", "同じチームだし、私、ポッド掃除が大嫌いだから。")]),
      ("You're not that scary.", [L(t + "_r", "hayabusa", "Oh, I like you. That's going to make this so much funnier.", "へえ、気に入った。これでもっと面白くなるね。")])),
]
t = "i2_free_shirasagi"
T[t] = [L(t, "shirasagi", "My family has served for six generations. I mention it only because people ask. They don't, as a rule, but I mention it.", "我が家は六代にわたって軍にお仕えしております。皆さまがお尋ねになるので申し上げるだけですわ。普段は、どなたもお尋ねになりませんけれど。")]
t = "i2_free_kogarashi"
T[t] = [L(t, "kogarashi", "Have you looked at the jump units on these trainers? Somebody's been treating them like furniture! It's criminal!", "この練習機の跳躍ユニット、見た？ 誰かが家具みたいに扱ってるんだよ！ これはもう犯罪だよ！")]
t = "i2_free_ibuki"
T[t] = [L(t, "ibuki", "The canteen does a rice ball on Thursdays that's nearly a real rice ball. I'll save you one if you remind me. If you don't, I'll have eaten it.", "食堂ね、木曜日だけ、ほとんど本物のおにぎりが出るの。言ってくれたら取っておくよ。言ってくれなかったら、私が食べちゃってるから。")]
t = "i2_free_shigure"
T[t] = [L(t, "shigure", "I... I can lend you my notes, if the lieutenant's are too neat. Mine have got diagrams in them.", "あの……中尉のノートがきれいすぎるなら、私のを貸します。私のは、図が入ってるので。")]
t = "i2_free_yashiro"
T[t] = [L(t, "yashiro", "You did wake up in the end, and that's what counts. Try to manage it a little earlier tomorrow.", "最後には起きましたから、それでよしとしましょう。明日は、もう少し早めにお願いしますね。")]

t = "i2_brief"
T[t] = [
    dict(L(t, "kurenai", "Settle down, all of you. Today you're going to fight each other, and I'm looking forward to it more than I should.", "全員、静かに。今日はお前たち同士で戦ってもらう。正直、少し楽しみにしている。")),
    dict(L(t, "kurenai", "Four against four in a mock city, over two rounds. Kagari's team faces Shirasagi's. The last side with a machine standing wins, and the losers clean the pods.", "模擬市街地で四対四、二回戦だ。篝の組と白鷺の組で当たれ。機体が最後まで残った側の勝ち。負けた側はポッドの掃除だ。"), slide="teams"),
    L(t, "kogarashi", "Captain, is it true the pods can break your neck?", "大尉、ポッドで首の骨が折れるって本当ですか？"),
    L(t, "kurenai", "No, Kogarashi. That's only what you've been telling everyone.", "いいや、小枯。お前がみんなに言いふらしているだけだ。"),
    dict(L(t, "kurenai", "Now listen, because cadets always forget this. Past a few hundred metres, a machine gun's rounds just bounce off. Shooting from out there only tells them where you are. Get close, and use the streets to do it.", "よく聞け、訓練生は必ずこれを忘れる。数百メートルも離れれば、機関砲の弾は弾かれるだけだ。遠くから撃っても居場所を教えるだけ。近づけ。そのために通りを使え。"), slide="range"),
    L(t, "hayabusa", "So we just run at them. I knew it.", "つまり突っ込めってことですね。やっぱり。"),
    L(t, "kurenai", "Hayabusa runs at everything. Please don't learn from her.", "隼は何にでも突っ込む。見習わないように。"),
    dict(L(t, "kurenai", "Each team has two shields with machine guns, one long Support gun that still bites from far off, and one sword. One good cut finishes any machine. Now get to the hangar.", "各組、盾と機関砲が二機、遠くからでも効く長銃が一機、長刀が一機だ。長刀はまともに一太刀入れば、どの機体も終わる。以上、格納庫へ行け。"), slide="fits"),
    L(t, "shirasagi", "Do try to keep up, Kagari. I'd hate for it to look easy.", "ちゃんとついていらしてね、篝さん。楽勝に見えてしまっては困りますもの。"),
    L(t, "kagari", "You say that every time, and then you lose. Come on, everyone.", "毎回そう言って、毎回負けてるよね。行くよ、みんな。"),
]
T[t][0]["vo"] = "i2_brief_01"
t = "i2_brief_last"
T[t] = [L(t, "kurenai", "Last through the door, cadet. I did warn you. The pods are yours tonight, whatever the score.", "最後に来たのはお前だな、訓練生。言ったはずだ。今夜のポッド掃除はお前だ、勝っても負けてもな。")]
t = "i2_brief_shigure"
T[t] = [L(t, "kurenai", "Shigure, you were last. The pods are yours tonight, whatever the score.", "時雨、お前が最後だ。今夜のポッド掃除はお前だ、勝っても負けてもな。"),
        L(t, "shigure", "Yes, Captain. Sorry. I was... sorry.", "はい、大尉。すみません。あの……すみません。")]

t = "i2_evening"
T[t] = [
    L(t, "ibuki", "There you are! Sit down, I saved you half a rice ball. Well, I saved you some of half a rice ball.", "いたいた！ 座って、おにぎり半分取っておいたよ。まあ、半分のうちの、ちょっとだけど。"),
    L(t, "hayabusa", "Did you see the look on Kogarashi's face when the round ended? I want that painted on the wall.", "試合が終わった時の小枯の顔、見た？ あれ、壁に描いて飾りたいんだけど。"),
    L(t, "kogarashi", "That simulator pulls to the left! I've told them and told them! Nobody ever listens to me about the wiring!", "あのシミュレーター、左に流れるんだって！ 何度も言ってるのに！ 配線の話、誰も聞いてくれないんだから！"),
    L(t, "kagari", "You did all right today, for someone who slept through the morning.", "今日はよくやったよ。午前中ずっと寝てた人にしてはね。"),
    C(("Thanks. So did you.", [L(t + "_r", "kagari", "I know. But thank you.", "知ってる。でも、ありがとう。")]),
      ("Next time I'll carry the lot of you.", [L(t + "_r", "tsukikage", "I'll make a note of that one.", "それ、ちゃんと記録しておくね。")]),
      ("(Eat the rice ball.)", [L(t + "_r", "ibuki", "See? Some people understand what matters.", "ほらね。大事なことが分かってる人もいるんだよ。")])),
    L(t, "shigure", "It's... nice, isn't it? Like this. I hope it stays like this for a while.", "なんだか……いいですね、こういうの。しばらく、このままだといいな。"),
    L(t, "ibuki", "It will. Now, who's finishing this?", "大丈夫だよ。さて、これ誰が食べる？"),
]
T["i2_evening_end"] = T["i2_evening"][-2:]  # (after the photo: the talk's quiet end)
T["i2_evening"] = T["i2_evening"][:-2]
t = "i2_pods_cut"  # (cut short, the Developer 2026-11-09: something's coming, and the player, fresh from FIREFLIES, knows what)
T[t] = [
    L(t, "kurenai", "I have some news for you, as it happens. Very soon now, you'll all be\u2014", "君たちに知らせがある。間もなく、君たちは\u2014\u2014"),
    S("A signals officer comes through the hangar at a run and hands the Captain a slip of paper. She reads it twice."),
    L(t, "kurenai", "That's all for today. Dismissed.", "今日はここまでだ。解散。"),
    L(t, "kogarashi", "Captain? What about the pods?", "大尉？ ポッドの掃除は？"),
    L(t, "kurenai", "Leave them.", "放っておけ。"),
    S("She's already walking. Nobody has ever heard her say that about the pods."),
]
t = "i2_tremor"  # (nobody says BETA)
T[t] = [
    L(t, "tsukikage", "I went past the ops room earlier. They're picking up tremors in the mountains to the north.", "さっき作戦室の前を通ったんだけど、北の山地で振動を観測してるって。"),
    L(t, "shirasagi", "A faulty sensor, I'm sure. Nothing gets over those mountains.", "計器の故障でしょう。あの山を越えられるものなんて、ありませんわ。"),
    L(t, "hayabusa", "They sent a whole regiment north this afternoon, though.", "そう言うけど、今日の午後に連隊がまるごと北へ行ったじゃん。"),
    L(t, "kagari", "That's nothing to do with us yet. Eat your rice ball.", "まだ私たちには関係ないよ。おにぎり食べな。"),
]
t = "i2_photo"
T[t] = [
    L(t, "kogarashi", "Wait, nobody move! I got the old camera working! Everyone squeeze in, quick, it's on a timer!", "待って、みんな動かないで！ あの古いカメラ、直したの！ 早く集まって、タイマー動いてるから！"),
    L(t, "tsukikage", "Is it going to catch fire again?", "また火を噴くの？"),
    L(t, "kogarashi", "Probably not!", "たぶん噴かない！"),
    L(t, "hayabusa", "New kid, get in the middle, before she changes her mind.", "ほら新人、真ん中に入って。小枯の気が変わらないうちに。"),
]
T["i2_bed"] = [S("Somewhere down the hall, someone is still laughing. You mean to get up and tell them to keep it down. You really do.")]
T["i2_clean"] = [S("It takes an hour. Somebody really was sick in pod three.")]
T["i2_wake"] = [S("You have your suit half on before you're properly awake.")]

t = "i2_alarm"
T[t] = [
    L(t, "kurenai", "Quiet, and listen, because I'll only say this once. The BETA have come over the mountains, where nobody thought they could, and the line is in trouble.", "静かに聞け、一度しか言わない。BETAが山を越えてきた。誰も来られないと思っていた場所だ。前線が危ない。"),
    L(t, "kogarashi", "Captain... this is the simulator, isn't it? It's another exercise?", "大尉……これ、シミュレーターですよね？ また演習なんですよね？"),
    L(t, "kurenai", "No.", "違う。"),
    S("Nobody laughs. Hayabusa doesn't even look at her."),
    L(t, "kurenai", "As of this minute, you're pilots. There's no ceremony, and I'm sorry about that. You've earned it anyway.", "たった今から、お前たちは衛士だ。式はない。すまないと思っている。だが、お前たちはそれだけのものを勝ち取った。"),
    L(t, "kurenai", "Take a seat. You'll hear this the same way every other pilot has, and you'll hear it once.", "座れ。他の衛士と同じ説明を、一度だけする。"),
]

# what you say aloud, in your own voice (the Developer 2026-11-07: "the player has 4 voice options so use those"; intro_vo.mjs records <vo>_<voice> for all four)
ME_JA = {"I'll work on it, Captain.": "努力します、大尉。", "The questions were badly written.": "問題の出来が悪かったんです。",
         "I was resting my eyes.": "目を休めてただけです。", "Did I miss anything good?": "何か面白いこと、ありました？",
         "Understood.": "了解です。", "Do they really listen to you?": "みんな、本当に言うこと聞くの？",
         "What happened to the last one?": "前の人、どうなったの？", "Nice to meet you too.": "こちらこそ、よろしく。",
         "Why are you telling me?": "なんで教えてくれるの？", "You're not that scary.": "そんなに怖くないけど。",
         "Thanks. So did you.": "ありがとう。そっちもね。", "Next time I'll carry the lot of you.": "次は全員、引っ張っていくから。"}
_me = 0
for _k, _lines in T.items():
    for _l in _lines:
        for _o in _l.get("choice", []):
            if _o["en"] in ME_JA:
                _me += 1
                _o["ja"] = ME_JA[_o["en"]]
                _say = _o["ja"]
                for _a, _b in READ.items():
                    _say = _say.replace(_a, _b)
                if _say != _o["ja"]:
                    _o["say"] = _say
                _o["vo"] = "i2_me_%02d" % _me


T["i2_alarm"][1]["tags"] = "[frightened] [quiet] [voice shaking]"  # (Kogarashi with all the noise gone out of her)
T["i2_alarm"][0]["tags"] = T["i2_alarm"][2]["tags"] = T["i2_alarm"][4]["tags"] = T["i2_alarm"][5]["tags"] = "[grim] [firm] [serious]"

for q in quiz["questions"]:  # (the default [clear] tag was read as clearing her throat)
    for l in q["ask"] + q["right"] + q["wrong"]:
        if l["who"] == "yashiro":
            l["tags"] = "[warm]"

# Kurenai's lines carry GPT's v4 delivery tag (and v4_say, a reading v4 needs), added to the written files after the
# 2026-12-12 recast (tools/voice/intro_vo.mjs reads them): kept from the file being replaced, by "vo".
for k, lines in T.items():
    try:
        with open("data/intro/%s.json" % k, encoding="utf-8") as f:
            _old = {l["vo"]: l for l in json.load(f).get("lines", []) if hasattr(l, "get") and l.get("vo")}
    except (OSError, ValueError):
        _old = {}
    for l in lines:
        if hasattr(l, "get") and l.get("vo") in _old:
            for _f in ("v4_tag", "v4_say"):
                if _f in _old[l["vo"]] and _f not in l:
                    l[_f] = _old[l["vo"]][_f]
    with open("data/intro/%s.json" % k, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"_doc": "The new intro (scripts/iso_intro.gd): %s. Written by tools/intro/gen_talks2.py." % k, "lines": lines}, f, ensure_ascii=False, indent=1)
with open("data/intro/i2_quiz.json", "w", encoding="utf-8", newline="\n") as f:
    json.dump(quiz, f, ensure_ascii=False, indent=1)
print("wrote", len(T) + 1)
