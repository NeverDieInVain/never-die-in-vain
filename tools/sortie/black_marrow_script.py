# -*- coding: utf-8 -*-
"""BLACK MARROW's words: the briefing, the radio and the pilots' own lines, one place (tools/sortie/gen_black_marrow.py writes
them into the game's data). (id, speaker, tag, Japanese, English[, reading])"""

BRIEF = [  # Col. Kuze, over the map
 ("bm_b_open", "HQ", "[cold] [measured]", "目標はこのハイヴだ。我々はブラック・マロウと呼んでいる。外から叩いて落ちたハイヴは一つもない。だから今回は、中に入る。", "Your target is this Hive. We call it Black Marrow. Nobody has ever brought one down from the outside, so this time we're going in."),
 ("bm_b_drop", "HQ", "[measured]", "お前たちは軌道から降下し、クレーターの南の縁に降りる。周辺の光線級は砲撃で黙らせたが、いずれ次が上がってくる。地上に長居はするな。", "You'll drop from orbit and come down on the south rim of the crater. The shelling has silenced the Laser-class around it, but more will come up sooner or later, so don't linger on the surface."),
 ("bm_b_halberd", "HQ", "[measured]", "国連のハルバード隊が先に降りて、北側で派手に暴れる。BETAがそちらに気を取られている間に、お前たちは地下へ入れ。", "The UN's Halberd divers go in ahead of you and make as much noise as they can to the north. While the BETA are busy with them, you get underground."),
 ("bm_b_cuts", "HQ", "[measured]", "入口は四つあり、どれを選んでも下で合流する。途中、生きた膜がトンネルを塞いでいる。開くまで撃ち込め。", "There are four ways in, and they all join up further down. You'll find living membranes closing off the tunnels. Keep shooting them until they open."),
 ("bm_b_route", "HQ", "[measured] [warning]", "一番下までは道のりで十五キロ、深さは二千メートルになる。補給は届かない。無線も途中で切れる。", "It's fifteen kilometres of tunnel to the bottom, two thousand metres down. We can't get supplies to you, and you'll lose the radio partway."),
 ("bm_b_superior", "HQ", "[cold] [firm]", "一番下に、このハイヴを動かしている上位存在がいる。長い腕で機体を掴みにくる。誰かが捕まったら、残りの者が本体を撃て。そうすれば放す。", "At the very bottom is the Superior, the thing that runs this Hive. It has long arms, and it will try to grab you. If it gets hold of someone, the rest of you shoot the body. That makes it let go."),
 ("bm_b_close", "HQ", "[firm] [quiet]", "あれを殺せば、ハイヴは止まると見ている。まだ誰も確かめていない。お前たちが最初になる。", "We believe the Hive stops when it dies. Nobody has ever confirmed that. You'll be the first."),
]

RADIO = [  # (when each plays: DROP and WORDS below)
 ("bm_cp_orbit", "CP", "[calm]", "こちらCP。全ポッドの固定を確認した。", "This is CP. Every pod shows locked."),
 ("bm_cp_release", "CP", "[calm]", "目標はクレーターの南の縁だ。頭から落ちるように感じるが、それで正常だ。", "You're going for the south rim of the crater. It'll feel like you're falling headfirst, and that's normal."),
 ("bm_cp_lasers", "CP", "[calm]", "降下経路の光線級は砲撃で黙らせてある。今のところ、撃ってくる様子はない。", "The shelling has silenced the Laser-class along your way down. There's no sign of them firing, for now."),
 ("bm_cp_entry", "CP", "[tense]", "大気圏に入るぞ。しばらく通信が乱れるが、異常ではない。そのまま降りろ。", "You're hitting the atmosphere. The radio will break up for a while, and that's normal. Just keep going down."),
 ("bm_hb_drop", "OD", "[shouting]", "ハルバード1だ！北側はもう始めてるぞ、早く降りてこい！", "Halberd One here! We already got started up north, so hurry on down!"),
 ("bm_cp_brace", "CP", "[tense]", "まもなく外殻が開く。着地に備えろ。", "Your shells are about to open. Brace for landing."),
 ("bm_cp_rim", "CP", "[calm]", "全員の着地を確認した。マーカーは一番近い入口を指している。中に入るまで足を止めるな。", "We have all of you on the ground. Your marker is on the nearest way in. Don't stop moving until you're inside."),
 ("bm_cp_burrows", "CP", "[tense]", "崖の浅い穴に気をつけろ。近づくとBETAが飛び出してくる。弾は下のために取っておけ。", "Watch those shallow holes in the cliffs. BETA will come out if you get close. Save your ammunition for down below."),
 ("bm_hb_north", "OD", "[shouting]", "ハルバード1だ！こっちは客でいっぱいだぞ！早いとこ穴に入ってくれ！", "Halberd One! We got a full house up here! Be real nice if y'all got in that hole sometime soon!"),
 ("bm_cp_inside", "CP", "[calm]", "地下に入ったな。縁に中継器を置いてある。電波が届く間は、こちらで見ている。", "I see you're underground. There's a relay up on the rim, so I'll have you for as long as the signal reaches."),
 ("bm_cp_gate", "CP", "[tense]", "前方のトンネルを膜が塞いでいる。撃てば縮むから、開くまで撃ち続けろ。天井にも注意しろ。", "There's a membrane across the tunnel ahead. It shrinks back when it's hit, so keep firing until it opens. And watch the ceiling."),
 ("bm_cp_basin", "CP", "[tense]", "そちらの映像が届いた。掘った岩をそこで砕いているのか。こんなものは記録にない。撮りながら進め。", "I've got your pictures. So that's where they crush the rock they dig. We have nothing like this on record. Keep filming as you go."),
 ("bm_cp_last", "CP", "[tense]", "信号が弱くなってきた。この先は一気に二百メートル下る。私の声が聞こえなくなっても、全員、必ず帰っ", "Your signal's getting weak. It drops two hundred metres just ahead. Even if you can't hear me any more, all of you, make sure you come ba"),
 ("bm_cp_back", "CP", "[relieved]", "聞こえるか、こちらCP。地上にいるBETAが全部止まった。やったんだな、本当に。上で待っている。", "Can you hear me? This is CP. The BETA on the surface have all stopped. You really did it. We'll be waiting for you up top."),
 ("bm_hb_win", "OD", "[shouting]", "ハルバード1だ！奴ら、急に止まりやがった！下で何をしたんだ？酒は全部、俺のおごりだ！", "Halberd One! They just quit on us, all of 'em! I don't know what y'all did down there, but the drinks are on me!"),
]

# The pilots' own words: one line a voice in each moment (HiveLines). m1 stubborn young hero, m2 dry seasoned pilot, m3 cocky
# hotshot, m4 lone wolf, m5 grizzled old hand, m6 larger than life, m7 shy rookie, m8 cold strategist, f1 tomboy ace, f2 ice
# queen, f3 bubbly rookie, f4 gentle older sister, f5 languid senior, f6 hearty big sister, f7 stern officer, f8 tsundere rookie
VOICES = ["tsf_m%d" % i for i in range(1, 9)] + ["tsf_f%d" % i for i in range(1, 9)]
PILOTS = {
"bm_rim": [  # just landed out of orbit on the bare rim
 ("[tense]", "着いた！あの裂け目から入るんだな。よし、行くぞ。", "We're down! So we go in through that cut. All right, let's go."),
 ("[calm]", "五体満足で降りられただけで上出来だ。さて、今度は穴に潜るか。", "I'm down in one piece, and I'll take that. Right then, next we climb into a hole."),
 ("[wry]", "見たか、今の着地！って、何だここ。草一本生えてねえじゃん。", "Did you see that landing? Wait, what is this place? There isn't a single blade of grass."),
 ("[calm]", "俺は先に行く。入口まで、足は止めないぞ。", "I'm going on ahead. I'm not stopping before that entrance."),
 ("[grim]", "この辺りにも、昔は村があったはずだ。今じゃ石ころしか残ってない。", "There should've been villages round here, once. Now it's just stones."),
 ("[tense]", "見ろ、あれが敵の城だ！せっかく軌道から来たんだ、一番奥まで邪魔させてもらおう！", "Look at that, the enemy's castle! We came all the way down from orbit, so let's drop in on whoever's at the very bottom!"),
 ("[nervous]", "い、生きてます。ちゃんと立ってます。入口って、あの裂け目ですよね？", "I-I'm alive. I'm standing up and everything. That cut's the way in, right?"),
 ("[calm]", "入口まで遮蔽物がほとんどない。地上にいる時間は短いほどいい。", "There's hardly any cover between here and the entrance. The less time we spend up here, the better."),
 ("[wry]", "うわ、まだ膝が笑ってる。軌道から落ちるのって、こんな感じなんだ。", "Wow, my knees are still shaking. So that's what falling out of orbit feels like."),
 ("[calm]", "優雅な到着とは言えないわね。入口は見えているわ、行きましょう。", "I wouldn't call that an elegant arrival. I can see the entrance. Let's go."),
 ("[nervous]", "着きました！さっきまで星が見えてたのに、もう地面です。早いなあ。", "We're here! I was looking at the stars a minute ago, and now it's all ground. That was quick."),
 ("[gentle]", "みんな、聞こえる？ここからは離れずに、一緒に降りましょうね。", "Can everyone hear me? Stay close from here on, and we'll go down together."),
 ("[wry]", "空から落とされるなんて、この歳にはこたえるわねえ。さあ、入口はあっちよ。", "Being dropped out of the sky is hard on a woman my age. Come along, the way in's over there."),
 ("[calm]", "ここ、見晴らしが良すぎるね。目をつけられる前に、中に入っちゃおう。", "We're way too easy to see out here. Let's get inside before something notices us."),
 ("[tense]", "着地で機体を痛めた者はいるか。いるなら、潜る前に言え。", "Did anyone's machine take damage on landing? If so, tell me before we go under."),
 ("[nervous]", "ちょっと、本当に死ぬかと思ったじゃない！もう、早く入口に行くわよ。", "Hey, I really thought I was going to die! Ugh, let's just get to the entrance."),
],
"bm_gate": [  # the first living gate has just drawn open
 ("[tense]", "気味の悪い扉だな。でも、これで先に進める。", "That is one creepy door. But at least we can get through now."),
 ("[wry]", "撃つと縮む扉か。長く飛んでるが、こんなのは初めて見る。", "A door that shrivels up when you shoot it. All my years flying, and that's a new one."),
 ("[nervous]", "うえっ、今の見たか？あの扉、痛がってなかったか？", "Ugh, did you see that? Didn't it look like that door was in pain?"),
 ("[tense]", "開いたな。これで向こうも気づいたはずだ。急ぐぞ。", "It's open. They must know we're here now. Let's hurry."),
 ("[grim]", "扉まで生きてるとはな。こいつらの考えることは、最後まで分からん。", "Even the doors are alive. I'll go to my grave not understanding these things."),
 ("[calm]", "よし、道は開いた！しんがりは私が務める、安心して通れ！", "Good, the way's open! I'll bring up the rear, so go on through!"),
 ("[nervous]", "あ、開きました。あの、これ、本当にくぐるんですか？", "Oh, it's open. Um, are we really going through that?"),
 ("[calm]", "膜が縮んだ。弾は効くようだ。次も同じやり方でいい。", "The membrane pulled back. So bullets do work on it. We can do the same with the next one."),
 ("[nervous]", "開いた！うわ、端っこがまだピクピクしてる。触りたくないなあ。", "It's open! Eww, the edges are still twitching. I really don't want to touch it."),
 ("[calm]", "悪趣味な門ね。機体を擦らないように通りなさい。", "What a tasteless gate. Try not to scrape your machines on the way through."),
 ("[nervous]", "開きました！開いたんですけど、これまだ動いてますよ？", "It opened! I mean, it did open, but it's still moving, isn't it?"),
 ("[sad]", "これも、生きているのね。あまり見ないようにして通りましょう。", "So this is alive, too. Let's go through, and try not to look at it too much."),
 ("[wry]", "あら、案外素直に開いてくれたわね。次の子もこうだといいけれど。", "Oh my, that opened up nicely. I do hope the next one's as well behaved."),
 ("[wry]", "よし、開いた！気持ち悪いけど我慢して、一気に通っちゃおう！", "There, it's open! It's gross, I know, but let's just get it over with!"),
 ("[tense]", "向こう側に何がいるか分からん。銃口を下げずに通れ。", "We don't know what's on the other side. Keep your guns up as you go through."),
 ("[nervous]", "うわ、本当に開いた。ちょっと、先に行きなさいよ。ゆ、譲ってあげるから！", "Ugh, it actually opened. Hey, you go first. I-I'm letting you go ahead, okay?!"),
],
"bm_basin": [  # the processing hall: jaws grinding quarried rock, sacs along the walls
 ("[tense]", "岩を噛み砕いてるのか。じゃあここ、工場みたいなものなのか？", "It's chewing up rock. So this place is, what, some kind of factory?"),
 ("[wry]", "掘った岩を片っ端から砕いてるのか。うちの整備より段取りがいいな。", "They crush the rock as fast as they can dig it. They're better organised than our maintenance crews."),
 ("[nervous]", "おい、あの顎には絶対近づくなよ。挟まれたら機体ごと煎餅だぞ。", "Hey, don't you go anywhere near those jaws. Get caught in there and you're a rice cracker, machine and all."),
 ("[calm]", "見物しに来たんじゃない。そのまま抜けるぞ。", "We're not here to sightsee. Keep going."),
 ("[grim]", "故郷の山も、こうやって食われたんだろうな。行くぞ、見ていて楽しいもんじゃない。", "I suppose this is how the mountains back home got eaten. Come on, there's no joy in watching it."),
 ("[tense]", "敵ながら大した仕掛けだ！だが、見とれている場合ではないな。進むぞ！", "I'll give them this, it's quite a machine! But we've no time to stand and admire it. Onward!"),
 ("[whispering]", "誰もいないのに、ずっと動いてるんですね。なんか、余計に怖いです。", "There's nobody here, and it just keeps running. That sort of makes it scarier."),
 ("[calm]", "左右で噛むタイミングが違う。抜けるなら、両方を見てからにしろ。", "The two sides bite at different times. Watch both of them before you go through."),
 ("[wry]", "うわあ、岩をバリバリ食べてる。あの音、聞いてるだけで奥歯が痛いよ。", "Whoa, it's just munching on rocks. That sound is making my teeth hurt."),
 ("[grim]", "この音、耳障りだわ。こんなものが、ずっと地面の下で動いていたなんて。", "I can't stand that noise. To think this thing has been running under the ground all along."),
 ("[nervous]", "大きな口の中にいるみたいです。食べられないうちに行きましょう。", "It's like being inside a giant mouth. Let's go before it eats us."),
 ("[sad]", "あの岩、どこから来たのかしら。誰かが住んでいた場所じゃないといいけれど。", "I wonder where all that rock came from. I hope it isn't somewhere people used to live."),
 ("[calm]", "働き者だこと。あんなに大きな岩を噛んで、よく顎が疲れないわねえ。", "What hard workers. All that rock, and those jaws never seem to get tired."),
 ("[tense]", "すごい音だねえ、お腹に響くよ。ほら、離れずについておいで。", "What a racket, I can feel it in my stomach. Come on, stay close to me."),
 ("[calm]", "動きは一定だ。よく見て、顎が開いた隙に抜けろ。", "It moves to a steady rhythm. Watch it, and go through while the jaws are open."),
 ("[nervous]", "うるさいし、気持ち悪いし、何なのよここ！早く出ましょうよ！", "It's loud, it's disgusting, what even is this place?! Can we please get out of here?"),
],
"bm_nursery": [  # a vast blue-lit gallery of hanging pods, over a thousand metres down
 ("[whispering]", "天井からぶら下がってるやつ、まさか全部、中に何かいるのか？", "Those things hanging from the ceiling. Don't tell me there's something in every one of them."),
 ("[calm]", "ぶら下がってるやつには触るなよ。何が出てくるか、俺は知りたくない。", "Don't touch anything that's hanging. I've no wish to find out what's inside."),
 ("[nervous]", "なあ、今、中で動いたよな。よし、俺は何も見てない。何も見てないぞ。", "Hey, something in there just moved. Okay, I didn't see that. I didn't see a thing."),
 ("[whispering]", "足を止めるな。起きる前に抜けるぞ。", "Don't stop. We get through before they wake up."),
 ("[grim]", "ここで増えてやがるのか。道理で、いくら殺しても減らんわけだ。", "So this is where they breed. No wonder there's never any fewer, however many we kill."),
 ("[whispering]", "静かに行くぞ。これだけの数に起きられては、さすがの私も困る。", "Quietly now. Even I'd have trouble if this many woke up."),
 ("[whispering]", "さっきから、怖くて息を止めてます。音を立てたら、落ちてきそうで。", "I've been holding my breath this whole time. I feel like they'll drop if I make a sound."),
 ("[calm]", "光が一定の間隔で脈を打っている。中身は生きていると考えた方がいい。", "The light is pulsing at regular intervals. We'd better assume whatever's inside is alive."),
 ("[nervous]", "何あれ、でっかいカエルの卵みたい。うう、鳥肌立ってきた。", "What are those, giant frog eggs? Ugh, I've got goosebumps."),
 ("[grim]", "一瞬でも綺麗だと思った自分に、腹が立つわ。", "For a second I thought it was beautiful. I'm furious with myself."),
 ("[nervous]", "わあ、光って、えっ、動いた。今、動きましたよね？", "Wow, they're glowing, and, huh? It moved. That just moved, didn't it?"),
 ("[whispering]", "こんなに、たくさん。みんな、離れないで、私の後ろについてきてね。", "There are so many of them. Stay together, everyone, and follow right behind me."),
 ("[whispering]", "しーっ。寝た子は起こさないものよ。静かについていらっしゃい。", "Shh. You never wake a sleeping child. Come along quietly."),
 ("[whispering]", "上のやつにぶつからないでね。そーっと、そーっとだよ。", "Don't bump into the ones up there, okay? Gently now, gently."),
 ("[tense]", "高度を上げるな。あれに引っかかったら、何が落ちてくるか分からんぞ。", "Don't climb. Catch on one of those and there's no telling what'll come down."),
 ("[nervous]", "ねえ、あれ、こっち見てないわよね？見てないって言いなさいよ！", "Hey, those aren't looking at us, are they? Tell me they're not looking at us!"),
],
"bm_core": [  # the bottom: the Superior in its hall, its long arms uncoiling
 ("[shouting]", "あいつがここの親玉か！ここまで来たんだ、絶対に仕留めるぞ！", "So that's the boss of this place! We've come this far, and we are taking it down!"),
 ("[tense]", "腕が二本とも来るぞ。同じ場所に止まるな！", "Here come both arms. Don't stay in one spot!"),
 ("[tense]", "でかすぎだろ！まあ、あれだけでかけりゃ、目をつぶってても当たるな！", "That's way too big! Then again, I could hit something that size with my eyes shut!"),
 ("[tense]", "腕は避けるだけでいい。本体を狙え。あれが死ねば終わりだ。", "Just dodge the arms and shoot the body. Once that's dead, it's over."),
 ("[grim]", "ずっと、こいつの面が見たかった。撃て。残ってる弾、全部くれてやれ！", "I've waited a long time to look this thing in the face. Fire. Give it every round you've got left!"),
 ("[shouting]", "待たせたな、化け物！宇宙からはるばる、お前を倒しに来たぞ！", "Sorry to keep you waiting, monster! We came all the way from space to bring you down!"),
 ("[tense]", "お、大きい。でも、撃ちます。ここまで来たんですから、撃ちます！", "I-it's huge. But I'll shoot. I came all this way, so I'm going to shoot!"),
 ("[tense]", "振る前に腕を引く。それを見て横に動け。撃つのは本体だ。", "It pulls an arm back before it swings. Watch for that and move sideways. Put your fire into the body."),
 ("[tense]", "こんなでかい図体で、ずっと底に隠れてたわけ？よし、ぶっ飛ばす！", "You're that big, and you've been hiding down here the whole time? Right, let's wreck it!"),
 ("[tense]", "ようやく会えたわね。その腕で私に触れたら、許さないわよ。", "So we finally meet. Touch me with that arm and I won't forgive you."),
 ("[tense]", "あ、あれが上位存在ですね！怖いですけど、みんなで撃てば倒せます！", "Th-that's the Superior, isn't it! It's scary, but we can beat it if we all shoot!"),
 ("[tense]", "誰かが捕まったら、すぐに本体を撃って。必ず助けるのよ。", "If anyone gets caught, shoot the body right away. We're getting them out, no matter what."),
 ("[tense]", "まあ、大きいこと。みんな固まらないで、まとめて薙ぎ払われるわよ！", "My, it's enormous. Don't bunch up, everyone, or it'll sweep us all away at once!"),
 ("[tense]", "捕まったら声を出して！私が本体を撃つから、諦めないで！", "Shout if it grabs you! I'll be shooting the body, so don't give up!"),
 ("[tense]", "散開しろ！腕を見ながら、本体を撃ち続けろ！", "Spread out! Keep your eyes on those arms, and keep firing at the body!"),
 ("[tense]", "こ、こんなのに負けるわけないでしょ！見てなさい、穴だらけにしてやる！", "A-as if I'd lose to something like this! Just watch, I'll fill it full of holes!"),
],
"bm_win": [  # it's dead; the whole Hive has gone quiet
 ("[relieved]", "止まった。俺たち、本当にハイヴを止めたのか。やった、やったぞ！", "It stopped. Did we really just stop a Hive? We did it. We did it!"),
 ("[wry]", "終わったか。で、今度は二千メートル登るんだよな。", "So that's that. And now it's two thousand metres back up, isn't it?"),
 ("[wry]", "なあ、これ夢じゃねえよな？誰か、夢じゃねえって言ってくれよ。", "Hey, this isn't a dream, is it? Somebody tell me it's not a dream."),
 ("[calm]", "静かだな。ああ、悪くない。", "It's quiet. Yeah, I don't mind that."),
 ("[calm]", "先に逝った連中にも、この静けさを聞かせてやりたかったな。", "I wish the ones who went before me could've heard how quiet it is."),
 ("[relieved]", "はっはっは！やったぞ！いや、すまん。少し、泣きそうでな。", "Ha ha ha! We did it! No, sorry, I think I might be about to cry."),
 ("[relieved]", "終わったんですか？僕、まだ生きてるんですか？", "Is it over? Am I really still alive?"),
 ("[calm]", "振動が全部止まった。正直に言うと、成功するとは思っていなかった。", "All the vibrations have stopped. To be honest, I didn't think this would work."),
 ("[relieved]", "勝った！勝ったんだよ、あたしたち！うわ、まだ手が震えてる。", "We won! We actually won! Wow, my hands are still shaking."),
 ("[calm]", "終わったのね。少しだけ、このままじっとしていてもいいかしら。", "So it's over. Would you mind if I just stayed still for a moment?"),
 ("[relieved]", "帰ったら、プリン二個食べます。今日は絶対、二個食べていい日です。", "I'm having two puddings when we get back. Today is definitely a two-pudding day."),
 ("[gentle]", "本当に、よく頑張ったわね。さあ、お日様のところへ帰りましょう。", "You did so well, you really did. Come on, let's go back up to the sunshine."),
 ("[gentle]", "やれやれ、やっと終わったわね。帰ったら、三日は起こさないでちょうだい。", "Goodness, it's finally over. When we get back, nobody wake me for three days."),
 ("[relieved]", "終わったあ！もう腕に力が入らないよ。帰ったら、温かいご飯が食べたいな。", "It's over! I've got no strength left in my arms. When we get back, I want a hot meal."),
 ("[calm]", "目標は沈黙した。見事だった。だが、基地に着くまでは気を抜くな。", "The target is silent. That was fine work. But don't relax until we're back at base."),
 ("[relieved]", "な、泣いてないわよ。でも、よかった。本当に、よかった。", "I-I'm not crying. But I'm glad. I'm really, really glad."),
],
}

# A reading or an English performance the voice needs in place of the Japanese.
SAY = {
 "bm_cp_last": "信号が弱くなってきた。この先は一気に二百メートル下る。私の声が聞こえなくなっても、全員、必ず帰ってこい。",  # (cut off in 帰って by tools/sortie/marrow_cut.py)
 "bm_hb_drop": "HALBERD ONE here! We already got STARTED up north, so HURRY on down!",
 "bm_hb_north": "HALBERD ONE! We got a FULL HOUSE up here! Be real nice if y'all got in that HOLE sometime soon!",
 "bm_hb_win": "HALBERD ONE! They just QUIT on us, ALL of 'em! I don't know what y'all did down there, but the DRINKS are on ME!",
}

# WHEN: the drop's clock (scripts/dive/insertion.gd: released at 3.2, plasma 13.6-19.7, split 31.2) ...
DROP = [[-3.4, "bm_cp_orbit"], [0.5, "bm_cp_release"], [8.3, "bm_cp_lasers"], [14.8, "bm_cp_entry"], [22.9, "bm_hb_drop"], [27.8, "bm_cp_brace"]]

# ... and from the landing on (scripts/op_tunnels.gd "words"; "*x": one of the wing's own)
WORDS = [
 {"id": "rim", "start": "spire_rim", "when": {"t": 2.5}, "say": ["bm_cp_rim", "*bm_rim"], "objective": ["GET INTO THE HIVE", "", "The nearest way in is marked"]},
 {"id": "burrows", "start": "spire_rim", "when": {"t": 26, "above": 40}, "say": ["bm_cp_burrows"]},
 {"id": "north", "start": "spire_rim", "when": {"t": 52, "above": 40}, "say": ["bm_hb_north"]},
 {"id": "inside", "start": "spire_rim", "when": {"depth": 45}, "say": ["bm_cp_inside"], "objective": ["GO DOWN TO THE SUPERIOR", "", "Shoot the living gates open"]},
 {"id": "below", "start": "spire_solo", "when": {"t": 1}, "objective": ["GO DOWN TO THE SUPERIOR", "", "Shoot the living gates open"]},
 {"id": "gate", "when": {"gate": 170}, "say": ["bm_cp_gate"]},
 {"id": "opened", "when": {"gates": 1}, "say": ["*bm_gate"]},
 {"id": "basin", "when": {"near": ["spire_basin", 240]}, "say": ["bm_cp_basin", "*bm_basin"]},
 {"id": "lost", "when": {"depth": 600}, "say": ["bm_cp_last"]},
 {"id": "nursery", "when": {"near": ["spire_nursery", 330]}, "say": ["*bm_nursery"]},
 {"id": "core", "when": {"core": 1}, "say": ["*bm_core"], "objective": ["KILL THE SUPERIOR", "", "Shoot the body. It lets go of anyone it holds"]},
 {"id": "won", "when": {"superior": 3.5}, "say": ["*bm_win"], "objective": ["THE SUPERIOR IS DEAD", ""]},
 {"id": "back", "when": {"superior": 11}, "say": ["bm_cp_back", "bm_hb_win"]},
]

# Other flights' drops, a few km off (scripts/far_drops.gd): Halberd's to the north, the rest round the crater.
FAR = [{"t": 2, "at": [-1900, -900], "n": 4}, {"t": 12, "at": [2100, -1300], "n": 4}, {"t": 24, "at": [-900, -2500], "n": 4},
 {"t": 36, "at": [3000, -400], "n": 4}, {"t": 50, "at": [-3100, -700], "n": 4}, {"t": 66, "at": [1500, -3000], "n": 4}]

RIM, SUP = [0, 1510], [0, 350]
CUTS = [[1090, 1540], [-1090, 1540], [1570, -1020], [-1570, -1020]]
# (the briefing's side panel: shown as the step that names them comes up)
PARAMS = [["FLIGHT", "Taka Flight, dropped from orbit. No other friendly TSFs in the tunnels"],
 ["PROPELLANT", "What you land with has to last 15 km. No resupply below ground"]]

BRIEFING = [
 {"line": "bm_b_open", "title": "BLACK MARROW", "cam": {"fit": [[-2600, -2600], [2600, 2600]], "pad": 700}, "params": ["FLIGHT"],
  "do": [{"t": "area", "id": "hive", "at": [0, 0], "r": 2100, "label": "HIVE: BLACK MARROW", "col": "red", "keep": True}]},
 {"line": "bm_b_drop", "title": "FROM ORBIT TO THE SOUTH RIM", "cam": {"fit": [[-1700, 0], [1700, 2400]], "pad": 500},
  "do": [{"t": "mark", "at": RIM, "kind": "lz", "label": "TAKA FLIGHT", "keep": True}]},
 {"line": "bm_b_halberd", "title": "HALBERD DRAWS THEM NORTH", "cam": {"fit": [[-2600, -3600], [2600, 1800]], "pad": 500},
  "do": [{"t": "mark", "at": [-900, -2500], "kind": "lz", "label": "UN HALBERD", "col": "cyan", "keep": True}]},
 {"line": "bm_b_cuts", "title": "FOUR WAYS IN", "cam": {"fit": [[-1900, -1400], [1900, 1900]], "pad": 500},
  "do": [{"t": "mark", "at": c, "kind": "rally", "label": "CUT %d" % (i + 1), "delay": 0.5 * i, "keep": True} for i, c in enumerate(CUTS)]},
 {"line": "bm_b_route", "title": "15 KM OF TUNNEL, 2,000 M DOWN", "params": ["PROPELLANT"], "cam": {"fit": [[-1900, -3300], [1900, 1900]], "pad": 500},
  "do": [{"t": "route", "id": "down", "pts": [CUTS[0], [0, -605], [0, -1920], [-880, -2560], [-4, -3164], [930, -2010], [-1077, -895], SUP], "col": "cyan", "dashed": True, "label": "THE WAY DOWN", "label_at": 3, "secs": 4.0, "keep": True}]},
 {"line": "bm_b_superior", "title": "THE SUPERIOR", "cam": {"fit": [[-900, -500], [900, 1200]], "pad": 500},
  "do": [{"t": "mark", "at": SUP, "kind": "x", "label": "SUPERIOR, 2,000 M DOWN", "col": "red", "keep": True}]},
 {"line": "bm_b_close", "title": "NOBODY HAS DONE THIS BEFORE", "cam": {"fit": [[-2600, -2600], [2600, 2600]], "pad": 700}},
]
