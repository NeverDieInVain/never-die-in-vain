#!/usr/bin/env python3
"""THE SEAWALL's voice script: writes data/radio_lines_seawall.json (st_sw_* radio lines). Edit and re-run.
Speakers (all existing in data/radio_lines.json): CP; 01/02/03 Taka Flight (generated-pilot stand-ins via data/pilot_pool.json map);
AO = the wall's garrison commander (Army PapaJi); FD = the batteries' gunners (Army Takamasa); EV = evacuation control.
Record per speaker as one take: node tools/voice/onetake.mjs sw_cp=st_sw_cp_* ... then onetake_stt / onetake_split --out / radioize."""
import json, os
from collections import OrderedDict
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
L = OrderedDict()
def A(i, sp, tags, ja, en, say=None):
    d = OrderedDict(speaker=sp, tags=tags, ja=ja, en=en)
    if say: d["say"] = say
    L["st_sw_" + i] = d
CP = "[crisp] [stern] [urgent]"; CPS = "[urgent] [shouting] [stern]"
WL = "[gruff] [urgent] [shouting]"; BT = "[shouting] [breathless] [urgent]"
EVT = "[desperate] [breathless] [urgent]"; PL = "[urgent] [strained] [focused]"; PLS = "[urgent] [shouting] [tense]"
# ---- CP
A("cp_launch","CP",CP,"タカ・フライト、発進を許可する。海から敵だ、防潮堤へ急げ。","Taka Flight, you're cleared to launch. The enemy is coming from the sea, so get to the wall fast.")
# (THE BOX HANGAR, 2026-12-04: the order onto the catapults' plates. NOT RECORDED: text on the radio pane only till it is.)
A("cp_moveup","CP",CP,"タカ・フライト、カタパルトへ前進。足をプレートに載せろ。","Taka Flight, move up onto the catapults. Feet on the plates.")
A("cp_landfall","CP",CPS,"CPより全機。突撃級が上陸中、浜に着いた瞬間から撃て！","CP to all units. Destroyer-class are coming ashore, so open fire the moment they reach the beach!")
A("cp_hold","CP",CP,"避難はまだ続いている。壁が一分持つごとに、バスが一台出られる。","The evacuation is still going, and every minute the wall holds gets another bus out.")
A("cp_tank","CP",CPS,"戦車級が壁を登っている！ 上の砲台に取りつかせるな！","Tank-class are climbing the wall! Don't let them reach the guns on top!")
A("cp_fort","CP",CPS,"浜に要塞級だ。壁に着けば溶かされる、着く前に仕留めろ！","Fort-class on the beach. If it reaches the wall it will melt straight through, so kill it before it does!")
A("cp_breach","CP",CPS,"防潮堤が破られた！ 要撃級が町に入る前に食い止めろ！","The wall is breached! Stop the Grapplers before they get into the town!")
A("cp_lz_drop","CP",CP,"要塞級がレーザー級を降ろした。天井が下がる、低く飛べ。","The Fort-class dropped Laser-class and the ceiling is coming down, so stay low.")
A("cp_batt_lost","CP",CP,"東の岬の砲台を失った。あの砲台の援護はもう当てにするな。","We've lost the battery on the east headland. Don't count on its cover any more.")
A("cp_hl","CP",CPS,"東の岬に重光線級！ 壁を撃ち抜かれる、全機あれに集中しろ！","Heavy Laser-class on the east headland! It will burn through the wall, so everyone focus on it!")
A("cp_rearm","CP",CP,"弾が少ないなら、壁の後ろのトラックで補給してすぐ戻れ。","If you're low on ammo, rearm at the trucks behind the wall and get straight back.")
A("cp_supply_low","CP",CP,"トラックの補給物資が底をつきかけている。これが最後の弾薬だ。","The supply trucks are almost empty, and this is the last of our ammunition.")
A("cp_silent","CP","[urgent] [strained] [shaken]","第三砲台、聞こえるか。……頼む、応答してくれ。","Battery Three, do you read? ... Please, answer me.")
A("cp_wall_lost","CP",CPS,"防潮堤が落ちた。あと一分だけ、高速道路から敵を遠ざけてくれ。","The wall has fallen. I need one more minute, so keep them off the expressway.")
A("cp_withdraw","CP","[calm] [firm] [urgent]","防潮堤は失われた。全部隊、高速道路を南へ撤退せよ。","The wall is lost. All units, withdraw south down the expressway.")
# (THE BEATS, 2026-11-04: the divert to the lift pad, back out, the surge, the breach into the city)
A("cp_divert","CP",CP,"タカ・フライト、区画はシデンが引き継ぐ。今のうちにリフトパッドで補給しろ。","Taka Flight, Shiden will cover your section. Get up to the lift pad and rearm while you still can.")
A("cp_a10","CP",CP,"全機へ、帝国陸軍第十四戦術機甲連隊のA-10が三機、市街から上がってくる。壁の中央に陣取らせる、射線を空けてやれ！","All units, three A-10s from the Army's 14th Tactical Armored Regiment are coming up through the city. They'll take the middle of the wall, so keep out of their line of fire!")
A("01_a10","01",PLS,"サンダーボルトだ！ 来てくれた……タカ全機、あの射線の前には絶対に出るな、巻き込まれたら終わりだよ！","Thunderbolts! They actually came... All Taka, do not get in front of those guns, if you get caught in that you're finished!")
A("cp_a10_back","CP",CPS,"A-10は壁から降りて突破口を押さえに回る！ 長くはもたない、穴を塞ぐまで援護しろ！","The A-10s are dropping off the wall to hold the breach! They won't last long, so cover them while they plug that hole!")
A("cp_back","CP",CPS,"タカ・フライト、シデンが損害を出している。今すぐ壁へ戻れ！","Taka Flight, Shiden is taking losses. Get back on the wall right now!")
A("cp_surge","CP",CPS,"ソナーに映る全部が、一斉に上陸してくる。壁を守り抜け！","Sonar shows everything they have coming ashore at once. Hold that wall!")
A("cp_city","CP",CPS,"奴らが潮見に入った！ タカ、市街に降りてバスに近づけるな！","They're through and into Shiomi! Taka, get down into the streets and keep them off the buses!")
A("cp_convoy","CP","[urgent] [crisp] [fast] [commanding]","補給輸送隊が出た！再装填架台を積んでいる、二分で着く！","Supply convoy is rolling! Reloading frame aboard, two minutes out!")  # (st_rs_cp_convoy's take, its last sentence cut: audio/radio/st_sw_cp_convoy.wav; the Developer 2026-11-09 "keep the road clear? wrong line")
A("gn_withdraw","GN","[stern] [cold] [authoritative]","有馬少将だ。全部隊に告ぐ。潮見は放棄する。市民の救出は、ただいまをもって打ち切る。残存部隊は高速道路を南へ撤退せよ。これは命令だ。","This is Major General Arima. To all units. Shiomi is abandoned. Rescue operations are terminated as of now. All remaining forces will withdraw south down the expressway. That is an order.")
A("gn_reply","GN","[stern] [cold] [flat]","承知している。撤退しろ。","I am aware of that. Withdraw.")
A("02_left","02","[shouting] [desperate] [voice breaking]","待ってください、まだ人がいるんです！ 見捨てるんですか！？","Wait, there are still people down there! You're just abandoning them!?")
A("02_hear","02","[shaken] [whispering] [horrified]","オープン回線に……市民の声が……誰か、止めて……","There are civilians on the open channel... somebody make it stop...")
A("03_failed","03","[hollow] [numb] [voice breaking]","守れなかった……誰一人、守れなかった……","We couldn't protect them... not one of them...", "まもれなかった……だれひとり、まもれなかった……")
A("03_bus","03","[hollow] [trembling]","あのバス……まだ中に、人が……","That bus... there were still people inside...", "あのバス……まだなかに、ひとが……")
A("01_dontlook","01","[strained] [fighting tears] [quiet]","下を見ないで。見ないで、飛んで。……お願いだから。","Don't look down. Don't look, just fly... please.", "したを見ないで。見ないで、飛んで。……お願いだから。")
A("ev_cutoff","EV","[terrified] [sobbing] [whispering]","誰か、聞こえますか……まだ、中に人が……扉が、開かな","Can anyone hear me... there are still people in here... the doors won't op—")
A("cp_rtb","CP",CP,"最後の車列が町を出た。よくやった、基地へ帰投しろ。","The last convoy is out of the town. Well done, return to the rear FARP.")
# ---- THE BATTLE TALK (the Developer's playtest 2026-11-06, #12/#13: "be nice to hear some battle reports or something from the other flight",
# "or team mate barks, chatting about how its going so far"): SeawallSite._chat_tick, by what's really happening
SDT = "[urgent] [breathless] [shouting]"; TK = "[tense] [breathless] [urgent]"
# (THE BOX HANGAR, 2026-12-04: SHIDEN goes first. NOT RECORDED: text on the radio pane only till it is.)
A("sd_launch","SD","[tense] [urgent]","シデン・フライト、発進する！ タカ、壁で会おう！","Shiden Flight, launching! See you on the wall, Taka!")
A("sd_flank","SD",SDT,"シデンよりタカへ！ 突撃級の側面に回り込んだ。奴らが壁に食いついてるうちに、背後から叩く！","Shiden to Taka! We've worked around their flank. We'll hit the Destroyer-class from behind while they're chewing on the wall!")
A("sd_kill","SD",SDT,"シデン、突撃級を一体仕留めた！ でも、次がもう壁に取りついてる！","Shiden here, one Destroyer-class down! But the next one's already on the wall!")
A("sd_tanks","SD",SDT,"こちらシデン、通路が戦車級だらけだ！ 砲台を守りながら、一体ずつ潰してる！","This is Shiden, the walkway's crawling with Tank-class! We're clearing them one by one and trying to keep the guns alive!")
A("sd_holding","SD","[tense] [breathless] [strained]","こちらシデン。こっちの区画はまだ持ちこたえてる。きついが、まだ抜かれてない。タカ、そっちはどうだ？","Shiden reporting. Our stretch is still holding. It's rough, but they haven't got through. Taka, how are things on your end?")
A("sd_loss","SD","[shaken] [strained] [urgent]","シデンよりタカへ……一機やられた。残った機体で、何としてもこの区画を持ちこたえる！","Shiden to Taka... we've lost a machine. The rest of us will hold this stretch, no matter what!")
A("sd_lasers","SD",SDT,"シデン、浜の光線級に向かう！ 上にいると焼かれるぞ、低く飛べ！","Shiden's going after the Laser-class on the sand! Stay low or you'll get burned!")
A("sd_city","SD",SDT,"シデン、市街地に入った！ 突撃級が大通り沿いの建物をなぎ倒してる。止めに行く！","Shiden's in the city! The Destroyer-class are tearing through the buildings along the main avenue. We're going in to stop them!")
A("sd_rearm","SD",TK,"シデン、弾が少ない！ 一機ずつ壁の後ろのトラックへ下がる、うちの区画を頼む！","Shiden's running low! We're dropping back to the trucks behind the wall one at a time, so cover our stretch!")
A("01_reply","01",PL,"タカ1了解。こっちはまだ生きてる。シデン、そのまま引きつけてくれ！","Taka One, copy. We're still alive over here. Shiden, keep them busy!")
A("01_people","01",PL,"もう地下だ。今はそれだけ分かればいい。自分の区画を守れ！","They're underground. That's all you need to know right now. Hold your stretch!")
A("01_steady","01",PL,"みんな、よくやってる。通路で固まるな、間隔を取れ！","You're all doing well. Don't bunch up on the walkway, keep your spacing!")
A("01_shiden","01",PL,"シデンは持ちこたえてる。シデンにできるなら、私たちにもできる！","Shiden is holding their stretch. If they can do it, so can we!")
A("02_thin","02",TK,"もうどれくらい経った？ 全然減った気がしないよ……","How long has it been? It doesn't feel like there are any fewer of them...")
A("02_ammo","02",TK,"思ったより弾の減りが早い……みんな、そっちはまだ弾ある？","I'm going through rounds way faster than I thought... does everyone else still have ammo?")
A("02_guns","02",TK,"あの砲台がなきゃ、とっくに登られてる。あれがやられたら、次は私たちだ！","Without those guns they'd have been over the top by now. If those go, we're next!")
A("02_beach","02","[shaken] [breathless] [urgent]","浜全体が動いてる……きりがないよ！","The whole beach is moving... there's no end to them!")
A("03_count","03",TK,"数えるな。目の前の次の一体だけ見ろ。","Don't count them. Just look at the next one in front of you.")
A("03_ammo","03",TK,"こっちもだ。一発も無駄にするな。","Same here. Don't waste a single round.")
A("03_sirens","03","[tense] [strained] [worried]","ここまでサイレンが聞こえる……みんな、ちゃんとシェルターまで行けたかな。","I can hear the sirens all the way up here... do you think everyone made it down to the shelters?")
A("03_felt","03",TK,"今の衝撃、感じた？ シートまで響いたぞ！","Did you feel that hit? It came right up through my seat!")
# ---- WALL commander (AO)
A("wall_ram","AO",WL,"壁に体当たりされた！ 通路全体が揺れている、何かにつかまれ！","They're ramming the wall! The whole walkway is shaking, hold on to something!")
A("wall_tank","AO",WL,"戦車級が壁面を登ってくる！ 壁に沿って撃ち下ろせ、今すぐだ！","Tank-class on the face, they're climbing! Fire down along the wall, now!")
A("wall_acid","AO",WL,"要塞級が壁に酸を吹きつけている！ コンクリートが溶けて流れてるぞ！","That Fort-class is spraying the wall with acid! The concrete is melting, I can see it running!")
A("wall_crack","AO",WL,"この区画、あちこちにひびが入った！ あと何発も持たんぞ！","Cracks are running right through this section! It won't take many more hits like that!")
A("wall_breach","AO",WL,"壁が破られた！ 三番の継ぎ目だ、奴らが入ってくる！","The wall's gone at the third joint! They're through, they're coming through!")
A("wall_burn","AO",WL,"何かが壁を焼き抜いた！ 紙みたいに穴が開いたぞ！","Something just burned a hole right through the wall! It went through like it was paper!")
A("wall_holding","AO","[gruff] [urgent] [hoarse]","通路はまだ押さえている。だが兵が足りん。浜から上がってくる奴らを、頼むから止めてくれ！","We're still holding the walkway, but I'm running out of men. Please keep them from climbing off that beach!")
A("wall_fall","AO","[gruff] [hoarse] [desperate]","もう持たない、区画が次々に崩れている！ 避難本部に急がせろ、時間がないんだ！","It's not going to hold, section after section is coming down! Tell evacuation control to hurry, we're out of time!")
A("wall_thanks","AO","[gruff] [hoarse] [urgent]","タカ・フライト、あんたたちは俺の望んだより長く時間を稼いでくれた。礼を言う。早く行け！","Taka Flight, you bought us far more time than I ever hoped for. Thank you. Now go, get out of here!")
# ---- BATTERY crews (FD)
A("bat_fire","FD",BT,"第二砲台、撃て撃て！ 全門、波打ち際を撃て！","Battery Two, fire, fire! All guns on the surf!")
A("bat_rockets","FD",BT,"ロケット砲台、斉射！ 全発射管、撃て！","Rocket battery, salvo away! All tubes, fire!")
A("bat_reload","FD",BT,"装填中、装填中だ！ 砲弾をもっと上げてくれ！","Reloading, reloading! Get more shells up here!")
A("bat_hit","FD",BT,"被弾した！ 浜から焼かれてる、やられた！","We're hit! They're burning us from the beach, we're hit!")
A("bat_out","FD",BT,"第五砲台、弾切れだ！ 砲を捨てて下がるぞ！","Battery Five is out of shells! We're leaving the guns and falling back!")
A("bat_lost","FD","[shouting] [screaming] [desperate]","第一砲台が燃えてる！ 陣地ごとやられた、誰か……！","Battery One is on fire! The whole emplacement is gone, somebody, please...!")
# ---- EVAC control (EV)
A("ev_shelter","EV","[urgent] [crisp] [strained]","避難本部より全市民へ。空襲警報です。ただちに最寄りの地下シェルターへ避難し、指示があるまで地上に出ないでください！","Evacuation control to all citizens. This is an air raid alert. Go to your nearest underground shelter right now, and stay below until you are told to come up!")
A("ev_sealed","EV","[tense] [strained] [worried]","避難本部より司令部へ。全シェルターが満員、扉を閉鎖しました。防潮壁が持つ限り、ここは安全です。","Evacuation control to command. Every shelter is full and the doors are sealed. As long as that wall holds, they're safe down there.")
A("ev_open","EV",EVT,"壁が破られました！ シェルターを開けて、全員外へ！ バスまで走って、とにかく走ってください！","The wall is breached! Open the shelters and get everyone out! Run for the buses, just run!")
A("ev_start","EV",EVT,"避難本部より全車列へ。直ちに出発し、高速道路を南へ。何があっても止まらないで！","Evacuation control to all convoys. Move out now and take the expressway south, and don't stop for anything!")
A("ev_convoy_out","EV",EVT,"第一車列が町を出ました、高速道路に乗っています！ 次の車列が乗車中です、お願いです、壁をもう少し持たせて！","The first convoy is out of town and on the expressway! The next one is loading right now, so please, keep the wall up a little longer!")
A("ev_half","EV",EVT,"町の半分が避難を終えました、半分です！ でも高速道路はバスで一杯で、みんな時間が欲しいと叫んでいます！","Half the town is out, we're past half! But the expressway is full of buses, and everyone here is begging me for more time!")
A("ev_jam","EV",EVT,"高速道路が詰まって動きません、トラックが通れない！ 誰か交差点を空けて、お願い！","The expressway is jammed solid and the trucks can't get through! Someone clear that junction, please!")
# (THE FLEET AND THE BURNING CITY, 2026-11-05: "as per the first episode of the anime"; GPT's human-speech pass)
A("cp_fleet","CP",CPS,"艦隊が浜への艦砲射撃を開始する。弾幕が止むまで、絶対に砂浜へ降りるな！","The fleet is opening fire on the beach. Stay off the sand until the barrage lifts!")
A("cp_fleet_forts","CP",CPS,"艦隊は要塞級への集中砲火に切り替える。光線級が上陸すれば砲弾を撃ち落とされる。光線級はお前たちが潰せ！","The fleet is concentrating its fire on the Fort-class. Once the Laser-class make landfall, they'll shoot down the shells. Taking out the Laser-class is your job!")
A("ev_burning","EV",EVT,"北地区の至る所で火災が発生しています！ 道路が瓦礫で塞がれて、消防隊が現場に入れません！","Fires are breaking out all across the north district! The roads are blocked by rubble, and the fire crews can't get through!")
A("ev_shells","EV",EVT,"東地区に砲弾が落ちています！ 乗り場にまだ家族連れが残っています、バスをもっと回して！","Shells are falling on the east district! There are still families waiting at the bus stop, I need more buses!")
A("ev_last","EV","[desperate] [hoarse] [urgent]","最後の車列に乗せています。あと数分だけでいいんです、バスには子どもたちがいるの！","The last convoy is loading. I only need a few more minutes, there are children on those buses!")
A("ev_city","EV","[screaming] [desperate] [sobbing]","奴らが街に、バス乗り場に来てる！ ああ、食べてる……並んでた人たちが食べられてる！","They're in the streets, they're at the bus stop! Oh God, they're eating them, they're eating the people in the queue!")
A("ev_done","EV","[hoarse] [breathless] [relieved]","全車列が出ました。バスは一台残らず、道路の上です。……ありがとう、本当にありがとう。","All convoys are away. Every last bus is on the road. ... Thank you, thank you so much.")
# ---- Taka Flight
A("01_launch","01",PL,"タカ・ワン、発進。タカ・フライト、私に続いて。このまま壁へ直行する！","Taka One, launching. Taka Flight, stay tight on me, we're going straight for the wall!")
A("01_landfall","01",PLS,"海から突撃級の群れが上がってくる！ 全機、撃ち方始め！ 浜で叩いて！","Destroyer-class coming up out of the sea! All Taka, weapons free, hit them on the beach!")
A("01_on_wall","01",PL,"タカ・ワン、通路に降りた。足もとの壁が揺れてる、みんな踏ん張って！","Taka One, I'm down on the walkway. The wall is shaking under my feet, so brace yourselves!")
A("01_fort","01",PLS,"砂浜に要塞級、真正面！ タカ・フライト、火力を集中して、壁に触れさせないで！","Fort-class on the sand, dead ahead! Taka Flight, focus your fire and don't let it touch the wall!")
A("01_lz","01",PLS,"レーザー級を降ろした、天井が下がってくる！ 伏せて、今すぐ低く！","It dropped Laser-class, the ceiling is coming down! Get low, now, down!")
A("01_hl","01",PLS,"東の岬に重光線級！ 壁が焼き切られてる、あれを落とさなきゃ！","Heavy Laser-class on the east headland! It's cutting the wall open, we have to take it down!","東の岬にじゅうこうせんきゅう！ 壁が焼き切られてる、あれを落とさなきゃ！")
A("01_fleet","01",PLS,"艦隊の砲撃だ！ 浜が一面、火の海になってる……なのに、まだ煙の中から出てくる！","That's the fleet! The whole beach is going up in flames... but they're still coming through the smoke!")
A("01_burning","01","[urgent] [shaken] [strained]","街が燃えてる……奴らが建物を崩すたびに、次々と火の手が上がってる。何があっても止まらないで、動き続けて！","The city's on fire... Every building they bring down goes up in flames. Whatever happens, don't stop, keep moving!")
A("01_divert","01",PL,"タカ・ワン、了解。シデン、少しの間だけ壁をお願い。タカ・フライト、私に続いて山へ上がる！","Taka One, copy. Shiden, the wall is yours for a few minutes. Taka Flight, follow me up the mountain!")
A("01_back","01",PLS,"タカ全機、もう一度出るよ。離れないで、今積んだ弾は一発も無駄にしないで！","All Taka, we're going back out. Stay together, and make every round you just loaded count!")
A("01_surge","01",PLS,"なんて数……浜全体が動いてる！ タカ・フライト、踏みとどまって、一歩も通さないで！","There are so many of them, the whole beach is moving! Taka Flight, hold your ground and don't give them a single step!")
A("01_city","01",PLS,"タカ・ワン、市街に降りる！ バスに向かう奴は全部倒して、食べる隙なんて与えないで！","Taka One, I'm going down into the streets! Kill anything heading for the buses, and don't give them a chance to feed!")
A("01_rearm","01",PL,"タカ・ワン、弾がほとんど空。トラックで補給する、援護して、すぐ戻る！","Taka One, I'm nearly dry. I'm dropping back to the trucks for a rearm, cover me and I'll be back in a moment!")
A("01_silent","01","[urgent] [strained] [shaken]","第三砲台、こちらタカ・ワン。応答して。……お願い、応答して。","Battery Three, this is Taka One, please answer. ... Please, answer me.")
A("01_withdraw","01","[urgent] [strained] [steady]","タカ・ワン、了解。全機、南へ撤退する。私から離れないで、誰も置いていかない。","Taka One, copy. All Taka, we're pulling out south. Stay with me, nobody gets left behind.")
A("01_grief","01","[strained] [shaken] [urgent]","できるだけのことはやった。それでも、最後まで持たせることはできなかった……。","We did everything we could. And we still couldn't hold it to the end...")
A("02_tanks","02",PLS,"壁に戦車級、三体登ってくる！ タカ・ツー、迎え撃つ！","Tank-class on the wall, three of them climbing! Taka Two, engaging!")
A("02_lasers","02","[shouting] [shocked] [urgent]","砲弾が……光線級が、艦隊の砲弾を空中で焼き落としてる！","The shells... the Laser-class are burning the fleet's shells right out of the sky!", "ほうだんが……光線級が、艦隊のほうだんを空中で焼き落としてる！")
A("02_hit","02",PLS,"被弾した、左脚をやられた！ でもまだ撃てる、壁に残る！","I'm hit, my left leg is damaged! I can still fire, I'm staying on the wall!")
A("03_breach","03",PLS,"壁が破られた、要撃級が街に入ってる！ タカ・スリー、追って降りる！","The wall's breached, Grapplers are in the streets! Taka Three, going down after them!")
A("03_ammo","03",PLS,"タカ・スリー、弾薬がもうほとんどない、補給に下がりたい！","Taka Three, I'm almost out of ammunition, I need to fall back and rearm!")
# EVACUATION CONTROL, re-directed (the Developer 2026-11-13: "the evac control lady's voice acting FUCKING SUCKS, so apathetic"):
# a civil-defence officer screaming orders over sirens while her city is eaten, not a calm announcer. Every sentence its own tag
# (one tag up front reads the rest flat: Kurenai's fix, 2026-11-09), faster, the gaps cut, full style; recorded in a voice of her
# own (THE SEAWALL's evacuation control: recorded with lines.mjs --voice "CP (Kasumi)" --salt 1 (half: 2), Gemini 8-9/10 each, levelled
# to the old takes +1 dB; not the speaker table's EV voice, the briefing officer's measured one, which REFUGEE's EV keeps). id -> [tags of each sentence].
EV_DIR = {
 "ev_shelter": ["[shouting] [urgent]", "[shouting] [alarmed]", "[shouting] [urgent] [fast]"],
 "ev_sealed": ["[urgent] [breathless]", "[urgent] [strained]", "[tense] [breathless]"],
 "ev_open": ["[screaming] [panicked]", "[shouting] [panicked] [fast]", "[screaming] [desperate]"],
 "ev_start": ["[shouting] [urgent]", "[shouting] [urgent] [fast]", "[shouting] [desperate]"],
 "ev_convoy_out": ["[shouting] [breathless] [urgent]", "[shouting] [desperate] [pleading]"],
 "ev_half": ["[shouting] [breathless]", "[shouting] [desperate] [frantic]"],
 "ev_jam": ["[shouting] [frantic]", "[screaming] [desperate] [pleading]"],
 "ev_burning": ["[shouting] [alarmed] [fast]", "[shouting] [frantic]"],
 "ev_shells": ["[shouting] [panicked]", "[shouting] [desperate] [frantic]"],
 "ev_last": ["[shouting] [hoarse] [desperate]", "[shouting] [voice cracking] [pleading]"],
 "ev_city": ["[screaming] [horrified]", "[screaming] [sobbing] [hysterical]"],
 "ev_done": ["[hoarse] [exhausted] [shaky]", "[hoarse] [breathless]", "[crying] [relieved]"],
}
import re as _re
for _i, _tags in EV_DIR.items():
    _d = L["st_sw_" + _i]
    _parts = [x.strip() for x in _re.split(r"(?<=[。！？])\s*", _d["ja"]) if x.strip()]
    _d["tags"] = _tags[0]
    _parts = [x[:-1] + "！" if x.endswith("。") and ("shout" in _tags[min(k, len(_tags) - 1)] or "scream" in _tags[min(k, len(_tags) - 1)]) else x for k, x in enumerate(_parts)]  # (shouted: no full stop)
    _d["say"] = " ".join((_tags[min(k, len(_tags) - 1)] + " " if k > 0 else "") + x for k, x in enumerate(_parts))
    _d["pace"] = 1.2
    _d["max_gap"] = 0.06
    _d["settings"] = {"style": 1.0, "use_speaker_boost": True}
KANA = [("砲台", "ほうだい"), ("一機", "いっき"), ("一体", "いったい"), ("重光線級", "じゅうこうせんきゅう"), ("光線級", "こうせんきゅう"), ("戦車級", "せんしゃきゅう"), ("要撃級", "ようげききゅう"), ("突撃級", "とつげききゅう"), ("要塞級", "ようさいきゅう"), ("全機", "ぜんき")]
for _d in L.values():  # what's voiced: the project's kana for the class names the voices misread
    _t = _d.get("say") or _d["ja"]
    for _a, _b in KANA:
        _t = _t.replace(_a, _b)
    if _t != _d["ja"]: _d["say"] = _t
# ---- ON eleven_v4 (2026-11-29, "fill any unrecorded lines with quality ElevenLabs takes"): sorties mute v3 voices
# (scripts/voice_mute.gd), so evacuation control, the wall commander, SHIDEN and the general were subtitles only. Each now
# has a designed v4 voice (Claude Actors, docs/voices.md). EV and AO also speak in REFUGEE EXTRACTION and other sorties
# (still v3 there, muted), so THE SEAWALL's two get speakers of their own: SWE (evacuation control) and SWA (the wall's
# commander), same name / portrait as EV / AO. SD and GN are THE SEAWALL's only. st_sw_ev_none: REFUGEE's st_rf_ev_none
# line (its rtb_home failure end) in SWE's voice. One v4 tag per line, GPT's pick from the scene (memory gpt-delivery-tags),
# tempered by the v4 restraint (routine barks heard often: [tense]).
A("ev_none","EV","[broken] [hoarse] [crying] [trembling]","…今のが、最後の車両でした。もう…もう、守るものは…何も…","...That was the last of the trucks. There's nothing... nothing left to hold for...")
RESPEAK = {"EV": "SWE", "AO": "SWA"}
V4 = {  # id -> (tag, loud)
 "gn_withdraw": ("[calm]", False), "gn_reply": ("[calm]", False),
 "sd_flank": ("[tense]", False), "sd_kill": ("[tense]", False), "sd_tanks": ("[tense]", False), "sd_holding": ("[tense]", False),
 "sd_loss": ("[grim]", False), "sd_lasers": ("[tense]", False), "sd_city": ("[shouting]", True), "sd_rearm": ("[tense]", False),
 "wall_ram": ("[tense]", False), "wall_tank": ("[tense]", False), "wall_acid": ("[tense]", False), "wall_crack": ("[tense]", False),
 "wall_breach": ("[shouting]", True), "wall_burn": ("[shouting]", True), "wall_holding": ("[desperate]", True),
 "wall_fall": ("[desperate]", True), "wall_thanks": ("[grim]", False),
 "ev_shelter": ("[tense]", False), "ev_sealed": ("[tense]", False), "ev_open": ("[shouting]", True), "ev_start": ("[tense]", False),
 "ev_convoy_out": ("[desperate]", True), "ev_half": ("[desperate]", True), "ev_jam": ("[desperate]", True),
 "ev_burning": ("[tense]", False), "ev_shells": ("[desperate]", True), "ev_last": ("[desperate]", True),
 "ev_city": ("[screaming]", True), "ev_done": ("[relieved]", False), "ev_cutoff": ("[whispering]", False), "ev_none": ("[crying]", False),
}
V4_SAY = {"ev_none": "…今のが、最後の車両でした。もう…もう、守るものは…何も。"}  # (a trailing … becomes ！ on v4: v4_text.mjs)
V4_SALT = {"ev_done": "2", "sd_city": "2", "sd_rearm": "2"}  # (the picked takes: salt 1 read 全車列が出ました as 並べました, and sd_rearm 区画 as 援護)
V4_KANA = [("シデン", "しでん"), ("重光線級", "じゅうこうせんきゅう"), ("光線級", "こうせんきゅう"), ("戦車級", "せんしゃきゅう"), ("突撃級", "とつげききゅう"), ("要塞級", "ようさいきゅう"), ("一機", "いっき"), ("一体", "いったい")]
for _i, (_tag, _loud) in V4.items():
    _d = L["st_sw_" + _i]
    _d["speaker"] = RESPEAK.get(_d["speaker"], _d["speaker"])
    _d["v4_tag"] = _tag
    _d["v4_loud"] = _loud
    _s = V4_SAY.get(_i, _d["ja"])
    for _a, _b in V4_KANA:
        _s = _s.replace(_a, _b)
    if _s != _d["ja"]: _d["v4_say"] = _s
    if _i in V4_SALT: _d["salt"] = V4_SALT[_i]
    for _k in ("pace", "max_gap", "settings"):  # (v3-era speed-ups and style 1.0: not on v4)
        _d.pop(_k, None)
out = OrderedDict()
out["_doc"] = ("THE SEAWALL's lines (docs/missions/seawall_design.md; written by tools/sortie/gen_seawall_lines.py: edit that and re-run it). st_sw_*: the radio. "
  "Speakers: CP; the flight 01/02/03 (Taka Flight; generated pilots' stand-ins via data/pilot_pool.json map); SWA the wall's garrison commander; FD the batteries' gun crews; "
  "SWE civil-defence evacuation control; SD SHIDEN's lead; GN Maj. Gen. Arima (SWA / SWE / SD / GN on eleven_v4 since 2026-11-29: tools/voice/lines.mjs <ids>).")
out["lines"] = L
with open(os.path.join(ROOT, "data", "radio_lines_seawall.json"), "w", encoding="utf-8", newline="") as f:
    f.write(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
print(len(L), "lines")

# ---- THE WING'S STAND-INS (the Developer 2026-11-29, yes to "give the 38 Taka Flight wing lines pool stand-ins"): a generated pilot
# in slot 01/02/03 says a st_sw_0N_* line only through data/pilot_pool.json "map" (scripts/pilot_radio.gd line_for); with none it said
# nothing. Each line is its own pool category sw_0N_<x> with ONE take, sw_0N_<x>.a, the line's own words for every voice (no gender
# split, no personality takes), recorded in every v4 pool voice's bank (tools/voice/suite.mjs --only, suite_to_pool.mjs, pilotgen.mjs
# bank). Tags: GPT's pick per line from the scene, tempered by the v4 restraint (lz / hl / tanks / hit kept [tense]); loud only for the
# breach into the city, the surge and the protest at the abandonment.
POOL_V4 = {
 "01_launch": "[calm]", "01_landfall": "[tense]", "01_on_wall": "[tense]", "01_fort": "[tense]", "01_lz": "[tense]", "01_hl": "[tense]",
 "01_fleet": "[grim]", "01_burning": "[grim]", "01_divert": "[calm]", "01_back": "[calm]", "01_surge": "[shouting]", "01_city": "[shouting]",
 "01_rearm": "[tense]", "01_silent": "[grim]", "01_withdraw": "[grim]", "01_grief": "[grim]", "01_a10": "[relieved]", "01_dontlook": "[whispering]",
 "01_reply": "[tense]", "01_people": "[tense]", "01_steady": "[calm]", "01_shiden": "[calm]",
 "02_left": "[desperate]", "02_hear": "[whispering]", "02_thin": "[tense]", "02_ammo": "[tense]", "02_guns": "[tense]", "02_beach": "[tense]",
 "02_tanks": "[tense]", "02_lasers": "[tense]", "02_hit": "[tense]",
 "03_failed": "[grim]", "03_bus": "[whispering]", "03_count": "[calm]", "03_ammo": "[calm]", "03_sirens": "[tense]", "03_felt": "[tense]", "03_breach": "[shouting]",
}
POOL_LOUD = {"01_surge", "01_city", "02_left", "03_breach"}
POOL_SAY = {"01_reply": "タカ・ワン了解。こっちはまだ生きてる。シデン、そのまま引きつけてくれ！"}  # (タカ1: said as タカ・ワン, as everywhere else)
import re
_pl = OrderedDict()
_pm = OrderedDict()
for _i, _tag in POOL_V4.items():
    _d = L["st_sw_" + _i]
    _e = OrderedDict(tags=_d["tags"], ja=_d["ja"], en=_d["en"], v4_tag=_tag, v4_loud=_i in POOL_LOUD)
    _s = POOL_SAY.get(_i, _d["ja"])
    for _a, _b in V4_KANA:
        _s = _s.replace(_a, _b)
    if _s != _d["ja"]: _e["v4_say"] = _s
    _pl["sw_%s.a" % _i] = _e
    _pm["st_sw_" + _i] = {"cat": "sw_" + _i}
# (pilot_pool.json is hand-formatted: entries inserted / replaced as text, like tools/sortie/gen_line.py)
_pp = os.path.join(ROOT, "data", "pilot_pool.json")
_raw = open(_pp, encoding="utf-8").read()
_nl = "\r\n" if "\r\n" in _raw else "\n"
_body = _raw.replace("\r\n", "\n")
for _k in _pm:
    _body = re.sub(r'\n  "%s": \{[^}]*\},' % re.escape(_k), "", _body)
for _k in _pl:
    _body = re.sub(r',\n  "%s": \{\n(?:   [^\n]*\n)*?  \}(?=,\n|\n \})' % re.escape(_k), "", _body)
_i = _body.index('\n "map": {') + len('\n "map": {')
_body = _body[:_i] + "".join('\n  "%s": %s,' % (k, json.dumps(v, ensure_ascii=False)) for k, v in _pm.items()) + _body[_i:]
_j = _body.index('\n },\n "map": {')
_body = _body[:_j] + "".join(",\n  %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False, indent=1).replace("\n", "\n  ").replace('\n   }', '\n  }')) for k, v in _pl.items()) + _body[_j:]
_chk = json.loads(_body)
assert all(k in _chk["map"] for k in _pm) and all(k in _chk["lines"] for k in _pl)
with open(_pp, "w", encoding="utf-8", newline="") as f:
    f.write(_body.replace("\n", _nl))
print(len(_pl), "pool stand-ins")
