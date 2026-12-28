# The intro (scripts/intro.gd): source of data/intro/*.json. Run from anywhere: python tools/intro/<this>.py
# The intro's talks, scenes 1-5 (data/intro/*.json). Lines: (who, en, ja) voiced; ("*", stage) a stage direction;
# ("?", [(en, ja, [then lines])]) a choice. vo ids are made here: in_<talk>_<nn>.
import json, os, re
os.chdir(r"C:\Claude Code\Fourth Project")
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "talks_lib.py"), encoding="utf-8").read())

json.dump({"_doc": "The intro's speakers (StoryDialogue.common): name plate, portrait (assets/portraits/<id>.png), accent. {sib}/{sibname}: the player's sibling.", "speakers": SPEAKERS},
          open(OUT + "/speakers.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)

# ---------------------------------------------------------------- 1. waking up
write("wake_radio", [
    ("*", "Morning light through the curtains. The alarm clock has given up. On the desk, the radio murmurs."),
    ("radio", "...The government reports that the Kyushu defensive line continues to hold. Residents of Yamaguchi Prefecture are advised to stay alert for further evacuation notices.",
     "……政府発表によりますと、九州防衛線は現在も維持されています。山口県内の住民の皆さんは、引き続き避難情報に注意してください。"),
    ("radio", "In other news, the army has announced that this year's autumn training courses will finish ahead of schedule. Cadets in their final term will be posted to frontline bases to complete their qualification.",
     "続いて、陸軍は今年度の秋季訓練課程について、修了時期を繰り上げると発表しました。最終学期の訓練生は、前線基地に配属されたうえで課程を修了する予定です。"),
    ("mum", "Are you awake? Breakfast is ready! That bus isn't going to wait for you, you know!", "起きてる？　ごはんできてるわよ！　バス、待ってくれないんだからね！"),
])
write("wake_dressed", [
    ("*", "A last look in the mirror. The bag by the door has been packed since Thursday."),
    ("mum", "I can hear you up there! Come down, the soup's going cold!", "上で動いてるの聞こえてるわよ！　降りてらっしゃい、お味噌汁が冷めちゃう！"),
])
write("look_photo", [("*", "The four of us at Shirahama. The last summer before the call-ups began.")])
write("look_model", [("*", "A model TSF, the kind every kid in the street wanted. It took three weeks to build. {sibname} has been eyeing it ever since.")])
write("look_radio", [("*", "The radio has said 'the line continues to hold' every morning for a month. Nobody in town believes it any more, but everyone listens.")])
write("look_window", [("*", "Hangar roofs, the tower, and beyond the wire a line of hills going blue in the haze. Somewhere past them is the front.")])

# ---------------------------------------------------------------- 2. the front door (after home_breakfast)
write("home_door", [
    ("*", "At the genkan. Shoes on. Mum and Dad stand on the step behind you; {sibname} is already outside, waving at the bus."),
    ("dad", "All right. Off you go. Keep your back straight when you report in.", "よし。行ってこい。着いたら、背筋を伸ばしてな。"),
    ("*", "Mum hugs you harder than she ever has. It's not something she does, which is why it lands."),
    ("mum", "Come back to us. Please. That's all I'm asking.", "……帰ってきてね。お願いだから。それだけでいいの。"),
])

# ---------------------------------------------------------------- 3. the bus
write("bus_stop", [
    ("*", "An olive-drab army bus idles at the end of the street, its windows full of young faces in the same plain clothes as you."),
    ("driver", "Cadet! You're our last pickup on this side of the river. Stow your bag and get aboard. We're already behind schedule.",
     "候補生！　川のこちら側は、お前で最後だ。荷物を積んで乗車しろ。予定が押している。"),
    ("sib", "{onee}! Don't forget the picture! A big one, with you in it!", "{onee_ja}！　写真、忘れないでね！　でっかいやつ、自分も一緒に写ってるの！"),
    ("*", "The doors fold shut. Through the glass, your family get smaller, and then the corner takes them."),
])
write("bus_ride", [
    ("*", "The town slides past: the shuttered shops, the school with sandbags at its gate, the queue outside the ration office."),
    ("driver", "First time north? Don't look so grim. Kitayama's a good posting. The food's terrible, but the officers are decent, and the BETA haven't come over the mountains in living memory.",
     "北は初めてか？　そんな顔するな。北山はいい配属先だぞ。飯はまずいが、上官はまともだし、BETAが山を越えてきたことなんて一度もない。"),
    ("?", [
        ("Have you driven many cadets up there?", "候補生は、たくさん運んだんですか？", [
            ("driver", "This month? Four busloads. They're emptying the schools in Kyushu as fast as they can. Half of you lot finished your training on a train.",
             "今月だけで四台分だ。九州の学校を片っ端から空にしてる。お前らの半分は、訓練を列車の中で終えたようなもんだ。")]),
        ("Is it true about the mountains?", "山の話、本当なんですか？", [
            ("driver", "Mostly true. They go where the ground lets them, down the valleys like water. The mountains are a wall. Nobody's ever seen them climb one. Hope it stays that way.",
             "まあ、だいたいはな。奴らは地形に沿って動く。水みたいに谷を下ってくるんだ。山は壁だよ。越えてきたのを見た奴はいない。このままだといいがな。")]),
    ]),
    ("*", "The houses thin out into paddies. On the road going the other way, south, there are trucks piled with furniture, and a family on a motorbike with a mattress tied to the back."),
])
write("bus_convoy", [
    ("*", "The bus pulls onto the verge. A convoy rumbles past the other way: long low-loaders, each carrying a shape under green tarpaulin, eighteen metres of it, one arm hanging over the side."),
    ("driver", "Look at that. Type-89s, fresh from the depot. That's what you'll be flying, if they ever let you near one.",
     "見ろよ。新品の八九式だ、補給廠から出てきたばかりだ。お前らが乗るのはあれだぞ。乗せてもらえればの話だがな。"),
    ("*", "One of the tarpaulins has worked loose at the head. For a second, a dark visor looks straight back at you."),
])
write("bus_gate", [
    ("*", "Wire, a guard tower, a sign: KITAYAMA FORWARD AIRFIELD. Beyond the gate, the long roofs of the hangars, and a TSF crossing the apron on foot, slow as a walking building."),
    ("driver", "Here we are. Report to the duty officer in the entry corridor, main building, first door on your right. And cadet? Good luck.",
     "着いたぞ。本館の入口廊下、右手の最初のドアで当直士官に申告しろ。それと、候補生。……幸運を祈る。"),
])

# ---------------------------------------------------------------- 4. reporting in
write("arrival_kurenai", [
    ("*", "The officer waiting in the corridor is younger than you expected, in a pilot's hardsuit with a captain's bars. She has been watching you since the door opened."),
    ("kurenai", "You must be the transfer from Tsuiki. You're late. That's the bus's fault, not yours, so I'll let it go. Papers.",
     "築城からの転属ね。遅刻よ。バスのせいであなたのせいじゃないから、今回は見逃してあげる。書類を。"),
    ("?", [
        ("(Salute, then hand them over.)", "（敬礼してから渡す）", [
            ("kurenai", "Good salute. Someone in Kyushu taught you properly. Let's see.", "いい敬礼ね。九州の教官はちゃんと教えたみたい。見せて。")]),
        ("(Hand them over.)", "（書類を渡す）", [
            ("kurenai", "Thank you. Next time, a salute first. You're on a frontline base now; we like the little things done right here.",
             "ありがとう。次からは先に敬礼。ここは前線基地よ。小さなことほど、ちゃんとやるの。")]),
    ]),
])
write("arrival_papers", [
    ("kurenai", "Final term, everything signed off except the passing-out exercise. Your school was evacuated three weeks before you finished. That's rotten luck.",
     "最終学期、卒業演習以外はすべて修了。修了の三週間前に学校が避難……ついてないわね。"),
    ("kurenai", "I'm Captain Kurenai. I command the TSF wing here. If you pass out, you'll be flying in it, and you'll be mine. So you'll pass out.",
     "私は紅。ここの戦術機中隊を率いている。卒業すれば、あなたはうちの中隊で飛ぶことになる。私の部下にね。だから、ちゃんと卒業しなさい。"),
    ("kurenai", "Your exercise is tomorrow morning, with the rest of this term's class. Seven others. You'll meet them in a minute.",
     "演習は明日の朝。今期の同期と一緒よ。あと七人。すぐに会えるわ。"),
    ("*", "Footsteps and voices from the lobby end of the corridor. Three cadets come round the corner, mid-argument."),
])
write("arrival_cadets", [
    ("hayabusa", "...and I'm telling you, if you put the curry on the rice instead of next to it, it's a completely different meal.",
     "……だから言ってるでしょ、カレーをご飯の横じゃなくて上にかけたら、もう別の料理なんだって。"),
    ("tsukikage", "It is not a different meal. It's the same meal, arranged by someone with no self-control.",
     "別の料理じゃない。同じ料理。自制心のない人が盛り付けただけ。"),
    ("kurenai", "Kagari. Tsukikage. Hayabusa. Over here, please.", "かがり、つきかげ、はやぶさ。ちょっと来て。"),
    ("*", "All three snap to attention, so fast it's almost comic."),
    ("kurenai", "This is the transfer from Tsuiki. They'll be passing out with you. Show them round, get them into a room, and get them to Lieutenant Yashiro's class at fourteen hundred.",
     "築城からの転属よ。あなたたちと一緒に卒業する。基地を案内して、部屋に入れて、一四〇〇の屋代中尉の授業に連れてきなさい。"),
    ("kagari", "Yes, ma'am.", "はい、大尉。"),
    ("kagari", "I'm Kagari. That's Tsukikage, and the one with opinions about curry is Hayabusa. Welcome to Kitayama. We only got here two weeks ago ourselves, so we know exactly how lost you feel.",
     "かがりよ。こっちがつきかげ、カレーにうるさいのがはやぶさ。北山へようこそ。私たちも二週間前に来たばかりだから、迷子の気持ちはよく分かるわ。"),
    ("hayabusa", "Wait, you're from Tsuiki? In Kyushu? Did you see them? The BETA? What are they like up close?",
     "待って、築城って九州の？　見たの？　BETA。近くで見るとどんな感じ？"),
    ("tsukikage", "Hayabusa.", "はやぶさ。"),
    ("hayabusa", "What? It's a normal question!", "なによ。普通の質問でしょ！"),
    ("?", [
        ("We were gone before they got close.", "近づく前に避難したから。", [
            ("hayabusa", "Oh. Right. Good. That's... good, actually. Sorry.", "あ……そっか。よかった。うん、それはよかった。ごめん。")]),
        ("I saw the fires on the horizon. That was enough.", "地平線の炎は見た。それで十分だった。", [
            ("*", "For a moment nobody says anything."),
            ("hayabusa", "...Yeah. Sorry. That was a stupid question.", "……そっか。ごめん。バカな質問だった。")]),
    ]),
])
write("arrival_go", [
    ("kurenai", "Fourteen hundred, Kagari. Not fourteen-oh-five.", "一四〇〇よ、かがり。一四〇五じゃなくて。"),
    ("kagari", "Fourteen hundred, ma'am.", "一四〇〇、了解です。"),
    ("*", "The captain goes into her office. The door closes. Hayabusa lets out a breath she seems to have been holding since the corner."),
    ("hayabusa", "She's terrifying. You'll love her. Everybody does, eventually.", "怖いでしょ。でも好きになるよ。みんな、最後にはそうなる。"),
    ("kagari", "Come on. The lobby first, then the hangar, then your room.", "行きましょう。まずロビー、それから格納庫、最後にあなたの部屋。"),
])

# ---------------------------------------------------------------- 5. the tour
write("tour_lobby", [
    ("kagari", "This is the lobby. It's the mess hall as well, so you'll eat at these tables three times a day, and most evenings everybody ends up here anyway.",
     "ここがロビー。食堂も兼ねてるから、一日三回ここで食べることになるわ。夜もだいたいみんなここに集まるの。"),
    ("hayabusa", "And this is the most important machine on the base!", "そしてこれが、基地でいちばん大事な機械！"),
    ("*", "Hayabusa pats a battered, glowing vending machine: the PEEPMASTER."),
    ("hayabusa", "Two coins for a can of Croaka-Cola. Three if you want the cold row, and you do. Kick it on the left if it eats your money. Never on the right.",
     "クローカ・コーラは二枚。冷たい段なら三枚、そっちにしなよ。お金飲まれたら左側を蹴る。右は絶対ダメ。"),
    ("tsukikage", "She's been banned from kicking it. Twice.", "この子、蹴るの禁止されてるの。二回も。"),
    ("kagari", "The board's over there: duty rosters, sorties, the post. Your name will go up on it when you pass out. The north doors are the briefing room. The west doors go to the quarters.",
     "あそこが掲示板。当番表、出撃、郵便。卒業したら、あなたの名前もあそこに貼られるわ。北の扉がブリーフィングルーム、西の扉が居住区。"),
    ("kagari", "And on the board, that's the flight that passed out last month. Lieutenant Tachibana's lot, Hotaru Flight. They're flying their first patrols up the valley this week.",
     "掲示板のそれは、先月卒業した小隊。立花中尉の教え子たち、蛍小隊よ。今週から谷の上流で初の哨戒に出てるの。"),
    ("hayabusa", "Lucky. They get real missions and we get paint.", "いいなあ。向こうは本物の任務で、こっちはペンキだもん。"),
    ("tsukikage", "Be careful what you wish for.", "願い事には気をつけなさい。"),
    ("kagari", "Hangar next. This way.", "次は格納庫。こっちよ。"),
])
write("tour_hangar", [
    ("*", "The hangar is enormous and cold and smells of hydraulic fluid. In the nearest bay, a TSF stands in its gantry, so tall you have to tip your head right back to see its face."),
    ("kagari", "Training machines. They're older than the front-line ones, but they're real. Same cockpit, same weapons, same weight. That one's yours for the exercise.",
     "訓練機よ。前線の機体より古いけど、本物。同じ操縦席、同じ武装、同じ重さ。あれが演習であなたが乗る機体。"),
    ("hayabusa", "The maintenance crew will tell you she pulls to the left. She doesn't. They just say that to every new cadet to see if you'll blame the machine.",
     "整備班が『この機体は左に流れる』って言うけど、嘘だからね。新人が機体のせいにするか試してるだけ。"),
    ("tsukikage", "She does pull to the left.", "流れるわよ、左に。"),
    ("hayabusa", "She does not!", "流れない！"),
    ("?", [
        ("It's bigger than the simulator made it look.", "シミュレーターで見たより、ずっと大きい。", [
            ("kagari", "Everyone says that. Wait until you're up in the cockpit and the ground's twenty metres down.",
             "みんなそう言うわ。操縦席に座って、地面が二十メートル下にあるのを見てごらんなさい。")]),
        ("Which bays are Hotaru Flight's?", "蛍小隊の格納庫はどれ？", [
            ("kagari", "Hangar Four, on the other side of the apron. All eight bays empty this week. It looks strange without them.",
             "反対側の第四格納庫。今週は八つとも空っぽ。いないと、なんだか変な感じ。")]),
    ]),
    ("kagari", "Right. Quarters. You've got a room and a bed, and after Tsuiki you probably want both.", "さて、居住区へ。部屋とベッドがあるわ。築城のあとなら、どっちも欲しいでしょ。"),
])
write("tour_quarters", [
    ("kagari", "The washroom's at the far end. Hot water before oh-seven-hundred and after twenty hundred; in between, it's cold, and that's character-building.",
     "洗面所は奥の突き当たり。お湯が出るのは〇七〇〇前と二〇〇〇以降だけ。その間は水。根性がつくわよ。"),
    ("hayabusa", "I'm in oh-three, right next door to you. If you hear singing, no you didn't.", "私は〇三、隣だよ。歌が聞こえても、聞こえなかったことにして。"),
    ("kagari", "Room oh-four's yours. Unpack, have a breather. Tsukikage will come and get you before class.", "〇四があなたの部屋。荷ほどきして、ひと息ついて。授業の前に、つきかげが迎えに行くから。"),
])
write("tour_room", [
    ("*", "Room 04. A bed, a desk with a chunky old terminal, a wardrobe, a window onto the base. It smells of floor polish and somebody else's cigarettes, long ago."),
])
write("tour_room_end", [
    ("*", "A knock. Tsukikage leans in the doorway."),
    ("tsukikage", "Thirteen fifty. Class is in ten minutes and Yashiro takes it personally if you're late. Put the casual kit on; nobody wears a hardsuit to a lecture.",
     "一三五〇。授業まで十分。屋代中尉は遅刻を自分への侮辱だと思うタイプよ。私服の作業着に着替えて。講義にハードスーツで来る人はいないから。"),
    ("tsukikage", "Also. Hayabusa won't say it, so I will. We're glad you're here. Eight makes two proper flights. Seven was an odd number to be.",
     "それと。はやぶさは言わないだろうから、私が言う。あなたが来てくれてよかった。八人なら二個小隊になる。七人って、半端な数だったの。"),
])
print("ok scenes 1-5")
