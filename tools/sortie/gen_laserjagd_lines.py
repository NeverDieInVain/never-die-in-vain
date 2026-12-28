import json, sys
OUT = sys.argv[1]
L = {}


# Words v3 misreads (Gemini QC 2026-10-09: 全機 "zenji", 奴ら "yura", 砲兵 "tobe", 弾 "shan", 数 "su",
# 群れ "shure", NOE "no-e"): the take reads "say", the subtitle keeps "ja".
KANA = [("AL弾", "エーエルだん"), ("田んぼ", "たんぼ"), ("全機", "ぜんき"), ("奴ら", "やつら"), ("砲兵", "ほうへい"), ("弾切れ", "たまぎれ"), ("弾が", "たまが"), ("弾は", "たまは"),
        ("数、", "かず、"), ("群れ", "むれ"), ("NOE", "エヌオーイー"), ("推進剤", "すいしんざい"), ("照射限界", "しょうしゃげんかい"),
        ("防衛線", "ぼうえいせん"), ("稜線", "りょうせん"), ("再充填", "さいじゅうてん"), ("鉄条網", "てつじょうもう"), ("榴弾", "りゅうだん"),
        ("爆撃機", "ばくげきき"), ("帰投", "きとう"), ("中村", "なかむら"), ("上山", "かみやま"), ("石田", "いしだ"), ("撤退", "てったい"),
        ("五一二高地", "ごひゃくじゅうに高地"), ("十三キロ", "じゅうさんキロ"), ("三十秒", "さんじゅうびょう"), ("十二体", "じゅうにたい"),
        ("AL弾", "エーエルだん"), ("地震計", "じしんけい"), ("前衛", "ぜんえい"), ("迂回", "うかい"), ("射撃", "しゃげき"), ("弾着", "だんちゃく"),
        ("交代", "こうたい"), ("給油", "きゅうゆ")]


def say_of(ja):
    s = ja
    for a, b in KANA:
        s = s.replace(a, b)
    return s if s != ja else None


def add(i, speaker, tags, ja, en, **kw):
    d = {"speaker": speaker, "tags": tags, "ja": ja, "en": en}
    sy = say_of(ja)
    if sy:
        d["say"] = sy
    d.update(kw)
    assert i not in L, i
    L[i] = d


CPALL = dict(to="all", self_id=True, body="gen")
TOP = dict(to="player", body="gen")
ARMY = dict(bed="gunfire")

# --- START ---
add("st_sj_cp_launch_pad", "CP", "[crisp] [stern] [urgent]", "発進を許可する。前線まで十三キロ、NOEで行け。推進剤を無駄にするな。", "You're cleared to launch. It's thirteen kilometres to the line and NOE all the way, so don't waste your propellant.", **CPALL)
add("st_sj_01_launch", "01", "[focused] [determined]", "全機、私に続け。低く、速く。レーザーの射線に入るな。", "All units, on me. Low and fast. Stay out of the lasers' line of fire.")
add("st_sj_03_long", "03", "[tense] [fast]", "十三キロも這って行くのかよ…着く前に燃料切れになるって。", "Thirteen kilometres of crawling... we'll be out of fuel before we get there.")
add("st_sj_02_fuel", "02", "[calm] [firm]", "だから歩ける所は歩く。ホバーは最後に取っておきなさい。", "So you walk where you can. Save the hover for the end.")
add("st_sj_01_quiet", "01", "[firm] [clipped]", "私語はそこまで。前線が見えてくるわよ。", "That's enough chatter. The line's coming up.")
add("st_sj_pt_loaded", "PT", "[gruff] [shouting] [fast]", "給油、弾薬、満タンだ！稜線の上は丸見えだぞ、さっさと降りろ！", "Fuelled and loaded! You're in plain sight up on that ridge, get down off it!", pace=1.15, max_gap=0.12)
add("st_sj_01_launch_post", "01", "[urgent] [focused]", "全機、私に続け。稜線を越えたらすぐに谷へ降りる。空を見せるな。", "All units, on me. Over the crest and straight down into the valley. Don't show them any sky.")
add("st_sj_02_ridge", "02", "[tense] [quiet]", "照射限界、低い…ここ、北のレーザー級から見えてる。", "The ceiling's low up here... the Laser-class up north can see this ridge.")
add("st_sj_03_view", "03", "[nervous] [fast]", "いい眺めだと思ったのに…早く降りよう、早く！", "And I thought it was a nice view... let's get down, now!")
add("st_sj_fp_full", "FP", "[gruff] [shouting] [fast]", "ホース外した、満タンだ！行け、行け！次の機体が待ってる！", "Hoses off, you're full! Go, go! There's another flight waiting!", pace=1.15, max_gap=0.12)
add("st_sj_03_short", "03", "[relieved] [fast]", "ここからなら前線まですぐだ。燃料、たっぷり残るね。", "From here it's a hop to the line. Plenty of fuel left for once.")

# --- FRONT ---
add("st_sj_ln_quiet", "LN", "[gruff] [fast] [tense]", "こちら中村防衛線。今のところ静かだ。だが地震計がずっと鳴ってる。長居はするなよ。", "This is the Nakamura Line. Quiet so far. But the seismic's been ringing all morning. Don't take long.", pace=1.15, max_gap=0.12, to="flight", body="gen", salt="fl1")
add("st_sj_01_line", "01", "[calm] [focused]", "了解。頭を低くして。塹壕の上を抜ける。", "Copy. Keep your heads down. We're going over the trenches.")
add("st_sj_ln_luck", "LN", "[gruff] [fast]", "帰りもここを通るんだろう。まだ線が残ってりゃいいがな。", "You'll be coming back this way. Here's hoping there's still a line to come back to.", pace=1.15, max_gap=0.12)
add("st_sj_03_trench", "03", "[tense] [quiet]", "あの人たち、あんな溝の中で待ってるんだ…", "They just sit in those ditches and wait for it...")
add("st_sj_ln_engaged", "LN", "[shouting over gunfire] [panicked] [fast] [out of breath]", "聞こえるか！？鉄条網まで来てる、押し込まれてる！上を通るなら少しでも撃っていけ！", "Do you read?! They're at the wire, they're pushing us back! If you're going over, put some rounds down on the way!", pace=1.15, max_gap=0.12, **ARMY, to="flight", body="gen", salt="fl3")
add("st_sj_01_over", "01", "[urgent] [shouting]", "高度を上げて、上を越える！止まるな、跳び付かれるわよ！", "Up a little, over the top of them! Don't stop, they'll jump you!")
add("st_sj_03_beg", "03", "[shouting] [angry] [desperate]", "あそこで人が死んでるのよ！？少しだけでも——！", "People are dying down there! Just for a minute—!")
add("st_sj_01_notours", "01", "[strained] [firm] [urgent]", "私たちの仕事じゃない。レーザー級が先よ。前進！", "It's not our fight. The lasers come first. Keep moving!")
add("st_sj_ln_begs", "LN", "[roaring] [furious] [fast] [over gunfire]", "見捨てるのか！？戻ってこい、戻ってこいッ！！", "You're leaving us?! Come back, COME BACK!", pace=1.15, max_gap=0.12, **ARMY, to="flight", body="gen", salt="fl2", intensity="urgent")
add("st_sj_02_behind", "02", "[quiet] [tense]", "…振り返らないで。前だけ見て。", "...Don't look back. Eyes front.")
add("st_sj_ln_contact", "LN", "[shouting over gunfire] [panicked] [fast]", "接敵！正面、接敵！来たぞ、地震計の奴らだ！全員、射撃位置につけェ！", "Contact! Contact front! Here they come, it's the seismic! Everyone to the firing step!", pace=1.15, max_gap=0.12, **ARMY)
add("st_sj_02_seismic", "02", "[alarmed] [fast]", "真下を通ってる！跳ばれる前に抜けて！", "They're right under us! Get through before they jump!")

# --- PUSH ---
add("st_sj_cp_push", "CP", "[stern] [crisp]", "前方に先行するBETA群。交戦は最小限に。突破して前進せよ。", "There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving.", **CPALL)
add("st_sj_02_contact", "02", "[urgent] [shouting]", "前方、BETA群！数、多い！", "BETA ahead! A lot of them!")
add("st_sj_01_through", "01", "[urgent] [focused] [shouting]", "止まらないで、突き抜ける！撃つのは道を開ける分だけ！", "Don't stop, we punch through! Only shoot what's in your way!")
add("st_sj_03_more", "03", "[panicked] [shouting]", "まだいるの！？どれだけいるのよ！？", "MORE of them?! How many are there?!")
add("st_sj_01_keepgoing", "01", "[urgent] [firm]", "数えなくていい！低く、前へ！", "Don't count them! Low, and forward!")
add("st_sj_02_again", "02", "[tense] [urgent]", "三つ目の群れ…正面、来る！", "Third wave... dead ahead, here it comes!")
add("st_sj_03_howmany", "03", "[shouting] [frantic]", "冗談でしょ、また！？", "You're kidding me, again?!")

# --- FIND ---
add("st_sj_cp_sat_exact", "CP", "[crisp] [urgent]", "衛星から正確な位置が来た。レーザー級、三群、合計十二体。座標を送る。", "The satellite fix is in, and it's exact: three groups, twelve Laser-class. I'm sending you the coordinates now.", **CPALL)
add("st_sj_01_marked", "01", "[focused] [firm]", "目標を表示した。全機、私に続け。", "Target's marked. All units, on me.")
add("st_sj_cp_sat_vague", "CP", "[stern] [urgent]", "衛星の解析が甘い。捜索範囲を送る。その中のどこかだ。目で探せ。", "The satellite's analysis is poor, so I'm sending you a search area. They're somewhere inside it: find them by eye.", **CPALL)
add("st_sj_03_smudge", "03", "[incredulous] [fast]", "どこかって…この谷全部じゃない！", "Somewhere?! That's the whole valley!")
add("st_sj_01_spread", "01", "[focused] [calm]", "低く飛んで、照射限界の数字を見て。急に下がった方角に、奴らがいる。", "Fly low and watch your ceiling. Where it suddenly drops, that's where they are.")
add("st_sj_02_found", "02", "[urgent] [shouting]", "見つけた！レーザー級、確認！", "Got them! Laser-class, confirmed!")
add("st_sj_cp_sat_late", "CP", "[urgent] [crisp]", "二回目の通過で正確な位置が取れた。今送る。遅くなってすまない。", "The second pass got an exact fix, and I'm sending it to you now. Sorry it's late.", **CPALL)
add("st_sj_03_now", "03", "[sarcastic] [fast]", "今さら！？…まあ、助かるけど。", "NOW they tell us?! ...Fine. Thanks.")
add("st_sj_cp_sat_none", "CP", "[grim] [stern]", "衛星はレーザー級を捕捉できなかった。位置は不明。…自力で見つけろ。", "The satellite couldn't pick up the Laser-class, so their position is unknown. ...You'll have to find them yourselves.", **CPALL)
add("st_sj_03_kidding", "03", "[shocked] [shouting]", "嘘でしょ！？目隠しでレーザー級に突っ込めってこと！？", "You're kidding me! We go in blind?!")
add("st_sj_01_sweep", "01", "[firm] [focused]", "候補地を順に回る。低く、ゆっくり。照射限界と、ビームの光を見逃すな。", "We sweep the likely sites one by one. Low and slow. Watch your ceiling, and watch for beams.")
add("st_sj_02_ceiling", "02", "[tense] [quiet]", "照射限界が下がってる…この先に何かいる。", "The ceiling's dropping... something's up ahead.")

# --- ARTILLERY ---
add("st_sj_01_noguns", "01", "[grim] [firm]", "砲兵の支援はなし。分かってたことよ。私たちだけで行く。", "No guns today. We knew that. We go in on our own.")
add("st_sj_03_noguns", "03", "[bitter] [fast]", "当たり前みたいに言わないでよ…", "Don't say it like it's normal...")
add("st_sj_cp_firemission", "CP", "[crisp] [urgent]", "射撃任務を開始する。目標、レーザー級の群れ。弾着まで三十秒。手前で待機、低く保て。", "Fire mission starting on the Laser-class wave, thirty seconds to splash. Hold short and stay low.", **CPALL)
add("st_sj_cp_firemission_al", "CP", "[crisp] [urgent]", "射撃任務を開始する。まずAL弾、続いて榴弾。弾着まで三十秒。手前で待機。", "Fire mission starting: AL rounds first, then high explosive, thirty seconds to splash. Hold short.", **CPALL)
add("st_sj_fd_shot", "FD", "[shouting] [fast] [crisp]", "射撃指揮所より、射撃開始！弾、出た！", "Fire direction: shot, over! Rounds on the way!", pace=1.1, max_gap=0.12)
add("st_sj_fd_splash", "FD", "[shouting] [fast]", "弾着、五秒前！", "Splash, five seconds!", pace=1.1, max_gap=0.12)
add("st_sj_fd_noal", "FD", "[gruff] [fast] [bitter]", "AL弾は使えん。下は県の田んぼだ、重金属は撒くなとのお達しだ。榴弾だけで行く。", "No AL rounds. That's the prefecture's paddies down there: no heavy metals. HE only.", pace=1.1, max_gap=0.12)
add("st_sj_03_noal", "03", "[angry] [fast]", "田んぼの心配して、こっちの心配はしないわけ！？", "They're worried about the rice, not us?!")
add("st_sj_03_beams", "03", "[awed] [tense]", "見て…空が光ってる。全部、撃ち落としてる…", "Look... the sky's lighting up. They're shooting every shell down...")
add("st_sj_01_gonow", "01", "[shouting] [urgent] [commanding]", "奴ら、再充填中！今よ、全機突入！", "They're recharging! NOW! All units, go, go!")
add("st_sj_cp_window", "CP", "[urgent] [crisp]", "レーザー級、再照射まで時間がある。今が窓だ。行け！", "The Laser-class are recharging. That's your window. Go!", **CPALL)

# --- KILL ---
add("st_sj_01_weapons", "01", "[shouting] [commanding] [intense]", "跳躍モード、突入！レーザー級を全部潰す！", "Jump mode, in we go! Every Laser-class dies!")
add("st_sj_cp_kill", "CP", "[stern] [urgent]", "目標、レーザー級十二体。一体も残すな。", "Twelve Laser-class. Leave none.", **CPALL)
add("st_sj_02_where", "02", "[strained] [shouting]", "群れの奥にいる！道を開けて！", "They're deep in the herd! Clear me a way!")
add("st_sj_cp_lasers_down", "CP", "[urgent] [relieved] [crisp]", "レーザー級、全滅を確認！空が開いた！", "All Laser-class confirmed down! The sky is open!", **CPALL)
add("st_sj_03_did", "03", "[breathless] [laughing]", "やった…本当にやったの…？", "We did it... we actually did it...?")

# --- EXIT ---
add("st_sj_cp_bombers", "CP", "[urgent] [crisp]", "爆撃機、進入開始。安全線の南まで後退せよ。巻き込まれるな。", "The bombers are starting their run. Fall back south of the safe line, and don't get caught in the strike.", **CPALL)
add("st_sj_01_out", "01", "[urgent] [firm]", "全機、離脱！南へ、全速！", "All units, break off! South, flat out!")
add("st_sj_cp_bombs_good", "CP", "[crisp] [calm]", "爆撃完了。目標地域の群れは消滅した。", "Bombing complete. The herds in the target area are gone.", **CPALL)
add("st_sj_03_gone", "03", "[quiet] [shaky]", "…全部、消えちゃった。", "...All of it. Just gone.")
add("st_sj_cp_holdline", "CP", "[stern] [urgent]", "爆撃機は来ない。防衛線まで後退し、交代が来るまで陣地を維持せよ。", "No bombers today. Fall back to the line and hold a position there until you're relieved.", **CPALL)
add("st_sj_01_back", "01", "[firm] [tired]", "聞いたわね。来た道を戻る。今度はあの人たちを守る番。", "You heard her. Back the way we came. This time we stand with them.")
add("st_sj_ln_here", "LN", "[shouting over gunfire] [fast] [fierce]", "戦術機が戻ってきたぞォ！撃て、撃ちまくれ！", "The TSF are back! Fire, keep firing!", pace=1.15, max_gap=0.12, **ARMY)
add("st_sj_01_hold", "01", "[shouting] [commanding]", "線の上に降りる！一体も通すな！", "Down on the line! Nothing gets through!")
add("st_sj_ln_more", "LN", "[shouting over gunfire] [panicked] [fast]", "二波目だ！右翼、右翼が持たん！", "Second wave! The right flank, it won't hold!", pace=1.15, max_gap=0.12, **ARMY)
add("st_sj_ln_relief30", "LN", "[shouting over gunfire] [fast]", "交代部隊、あと三十秒！持ちこたえろ！", "Relief's thirty seconds out! Hold on!", pace=1.15, max_gap=0.12, **ARMY)
add("st_sj_ln_relieved", "LN", "[gruff] [out of breath]", "交代が着いた…助かった。帰っていいぞ。", "Relief's here... we owe you. Go home.", pace=1.15, max_gap=0.12, to="flight", body="gen", salt="fl1")
add("st_sj_01_ok", "01", "[tired] [calm]", "…全機、生きてる？点呼。", "...Everyone still breathing? Sound off.")
add("st_sj_ln_dry", "LN", "[gruff] [bitter] [fast]", "弾切れか…分かった、下がれ。あとはこっちでやる。", "Out of rounds... fine. Get out of here. We'll handle it.", pace=1.15, max_gap=0.12)
add("st_sj_cp_compromised", "CP", "[urgent] [alarmed]", "離脱点が危険！安全線にBETA群が出現した！石田の谷へ迂回せよ！爆弾は待たないぞ！", "Extraction's compromised! BETA on the safe line! Divert east to the Ishida valley! The bombs won't wait!", **CPALL)
add("st_sj_03_kidding2", "03", "[shouting] [frantic]", "どこから湧いたのよ！？", "Where did THEY come from?!")
add("st_sj_01_east", "01", "[urgent] [commanding]", "東へ！NOE、全速！遅れたら爆弾の下よ！", "East! NOE, flat out! Fall behind and you're under the bombs!")
add("st_sj_01_made", "01", "[breathless] [relieved]", "…間に合った。全機、伏せて待機。", "...We made it. Everyone down and wait.")

# --- EXTRA: help the line ---
add("st_sj_cp_helpline", "CP", "[stern] [urgent]", "追加命令。中村防衛線が攻撃を受けている。弾が残っているなら、支援に向かえ。", "New orders. The Nakamura Line is under attack. If you've got rounds left, go and help them.", **CPALL)
add("st_sj_ln_help", "LN", "[shouting over gunfire] [desperate] [fast]", "誰でもいい、支援を！もう持たない！", "Anyone, we need support! We can't hold!", pace=1.15, max_gap=0.12, **ARMY)
add("st_sj_01_help", "01", "[determined] [firm]", "行くわよ。今度は素通りしない。", "Let's go. This time we don't fly past.")
add("st_sj_ln_thanks", "LN", "[gruff] [out of breath] [hoarse]", "…押し返した。礼を言う。次は最初から来てくれ。", "...We pushed them back. Thank you. Next time, come at the start.", pace=1.15, max_gap=0.12, to="flight", body="gen", salt="fl1")

# --- RTB ---
add("st_sj_01_rtb", "01", "[tired] [calm]", "全機、帰投する。私に続け。", "All units, we're going home. On me.")
add("st_sj_cp_rtb", "CP", "[calm] [crisp]", "了解、帰投を許可する。よくやった。", "Copy, you're cleared home. Good work.", **CPALL)
add("st_sj_02_home", "02", "[tired] [quiet]", "…帰ったら、まず寝る。", "...First thing when we're back, I'm sleeping.")
add("st_sj_03_home", "03", "[tired] [shaky] [laughing]", "生きてる…まだ生きてるよ…", "Alive... we're still alive...")
add("st_sj_cp_abort", "CP", "[grim] [urgent]", "作戦中止。全機、帰投せよ。…このレーザー級は、次の部隊に回す。", "The hunt's off. All units, RTB. ...These Laser-class are someone else's job now.", **CPALL)
add("st_sj_03_abort", "03", "[bitter] [shaky]", "ここまで来て、手ぶらで帰るの…？", "All this way, and we go home with nothing...?")

# --- SUPPLY: joker, bingo, winchester ---
add("st_sj_01_joker", "01", "[focused] [firm]", "ジョーカー燃料。もう余裕はない、ホバーは控えて。", "Joker fuel. No more margin: go easy on the hover.")
add("st_sj_cp_joker", "CP", "[crisp] [stern]", "ジョーカー燃料に達した機がある。推進剤を節約せよ。", "One of you is at joker fuel. Save your propellant.", **CPALL)
add("st_sj_01_bingo", "01", "[urgent] [firm] [shouting]", "ビンゴ燃料！これ以上は帰れなくなる。全機、撤退！", "Bingo fuel! Any more and we don't get home. All units, withdraw!")
add("st_sj_01_winchester", "01", "[urgent] [frustrated] [shouting]", "弾がない、これじゃ戦えない！無意味よ、全機撤退！", "We're out of rounds, we can't fight like this! It's pointless: all units, withdraw!")
add("st_sj_01_recall", "01", "[urgent] [firm]", "全機、撤退する！私に続け！", "All units, we're pulling out! On me!")
add("st_sj_cp_bingo", "CP", "[stern] [urgent]", "そちらの推進剤はビンゴだ。作戦を中止し、帰投せよ。", "Your flight is at bingo fuel. Abort and RTB.", **CPALL)
add("st_sj_cp_winchester", "CP", "[stern] [urgent]", "弾切れの部隊を置いておく意味はない。帰投せよ。", "There's no point keeping a flight out there with no rounds. RTB.", **CPALL)
add("st_sj_cp_ack_rtb", "CP", "[crisp] [stern]", "了解。撤退を承認する。帰投せよ。", "Copy, withdrawal approved. Come on home.", **CPALL)

# --- FOLLOW (the SL calls a lagging pilot in) ---
add("st_sj_01_form_a", "01", "[firm] [calm]", "離れすぎ。隊列に戻って。", "You're too far out. Back in formation.", **TOP)
add("st_sj_01_form_b", "01", "[urgent] [sharp]", "遅れてる！今すぐ戻りなさい！", "You're falling behind! Back in, now!", **TOP)
add("st_sj_01_form_c", "01", "[angry] [shouting]", "最後の警告よ！隊列に戻らないなら、こっちで引っ張る！", "Last warning! Get back in formation or I take your machine!", **TOP)
add("st_sj_01_slave", "01", "[cold] [firm]", "遠隔操縦に切り替える。黙って乗ってなさい。", "Switching you to remote. Sit tight and keep quiet.", **TOP)

# --- GENERIC TAKES (zones without Kitayama's place names: sortie.json generic_alias) ---
add("st_sj_ln_quiet_g", "LN", "[gruff] [fast] [tense]", "こちら防衛線。今のところ静かだ。だが地震計がずっと鳴ってる。長居はするなよ。", "This is the line. Quiet so far. But the seismic's been ringing all morning. Don't take long.", pace=1.15, max_gap=0.12, to="flight", body="gen", salt="fl1")
add("st_sj_cp_compromised_g", "CP", "[urgent] [alarmed]", "離脱点が危険！安全線にBETA群が出現した！予備の離脱点へ迂回せよ！爆弾は待たないぞ！", "Extraction's compromised! BETA on the safe line! Divert to the alternate! The bombs won't wait!", **CPALL)
add("st_sj_cp_helpline_g", "CP", "[stern] [urgent]", "追加命令。防衛線が攻撃を受けている。弾が残っているなら、支援に向かえ。", "New orders. The line is under attack. If you've got rounds left, go and help them.", **CPALL)
add("st_sj_cp_belay", "CP", "[crisp] [firm] [fast]", "全機、こちらCP。先の命令は取り消す。防衛線は持ちこたえた、押し返したそうだ。帰投せよ。", "All units, CP. Belay that order: the line's holding, they've pushed them back. Return to base.")  # (HELP THE LINE belayed: the wave gone before the flight got there; free-form, no callsign call)
add("st_sj_cp_launch_pad_g", "CP", "[crisp] [stern] [urgent]", "発進を許可する。前線まで長い距離だ、NOEで行け。推進剤を無駄にするな。", "You're cleared to launch. It's a long way to the line and NOE all the way, so don't waste your propellant.", **CPALL)
add("st_sj_03_long_g", "03", "[tense] [fast]", "こんな距離を這って行くのかよ…着く前に燃料切れになるって。", "All that way crawling on the deck... we'll be out of fuel before we get there.")
add("st_sj_01_divert_g", "01", "[urgent] [commanding]", "迂回する！NOE、全速！遅れたら爆弾の下よ！", "We divert! NOE, flat out! Fall behind and you're under the bombs!")

# --- MISSION STATUS (CP at the debrief) ---
add("st_sj_cp_grade_victory", "CP", "[calm] [crisp]", "作戦成功。損害なし。…よくやった。", "Mission complete, with no losses. ...Well done.")
add("st_sj_cp_grade_pyrrhic", "CP", "[grim] [quiet]", "目標は達成した。…だが、帰ってこなかった者がいる。", "The objective is complete. ...Not everyone came back.")
add("st_sj_cp_grade_withdrawn", "CP", "[cold] [stern]", "作戦は失敗した。撤退を確認。…次がある。", "The mission has failed, and your withdrawal is confirmed. ...There'll be another.")
add("st_sj_cp_grade_loss", "CP", "[grim] [cold]", "…全機、シグナルロスト。作戦は失敗した。", "...All signals lost. The mission has failed.")

out = {"_doc": "Modular sorties (docs/sortie_modules.md, data/sorties/): LASERJAGD's lines, written once per variant and reused across every combination (st_sj_ prefix: the story's priority and crisis rules, Radio.tier). Speakers: CP, the SL (01: Kagari's take, or a generated lead's category via data/pilot_pool.json map), 02/03 (their own or their generated pilot's), LN (the Nakamura Line's company commander), PT (Hill 512 post), FP (the FARP crew), FD (the corps artillery's fire direction). Formal calls (to / self_id) are assembled from callsign clips for any wing and slot. Record: node tools/voice/lines.mjs --prefix st_sj_ (free-form) and node tools/voice/callsigns.mjs bodies --prefix st_sj_ / clips --wing TAKA --needed st_sj_ (calls).", "lines": L}
json.dump(out, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(len(L), "lines")
