#!/usr/bin/env python3
"""REFUGEE EXTRACTION's voice script: writes data/radio_lines_refugee.json (st_rf_* radio lines and
the civilians' cv_* army-net cries), adds its speakers to data/radio_lines.json, Kuze's briefing
lines (rf_b_*) to data/briefing_lines.json, and the generated pilots' stand-ins (data/pilot_pool.json
"map") for the wing's lines. Japanese first (what's said), English the subtitle. Re-run after edits;
existing entries are replaced in place, nothing else is touched.

  python tools/sortie/gen_refugee_lines.py

Record: node tools/voice/lines.mjs --prefix st_rf_ (STABILITY=0.5; screams: 0), the briefing:
node tools/voice/briefing.mjs rf_b_..., the army net: lines.mjs cv_... then tools/voice/armynet.py.
"""
import json
import os
from collections import OrderedDict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

SPEAKERS = OrderedDict([
    ("EV", {"name": "EVAC CONTROL", "voice": "D7DlNc07P3n4UHcoa4by",  # (2026-11-29: eleven_v4 in SWE's voice, Claude Actors - SEAWALL Evac Control; was Tachibana (Ayame)) "pace": 1.12, "max_gap": 0.12, "portrait": "army", "col": "#e0c070",
            "about": "REFUGEE EXTRACTION: the town's evacuation control (a municipal disaster officer, a woman in her forties running the square and the convoys off a field radio). Starts relieved and grateful, gets hoarser and more desperate as the town falls; never theatrical, a real person at the end of her strength."}),
    ("AO", {"name": "ARMOUR", "voice": "Army (PapaJi)", "pace": 1.15, "max_gap": 0.12, "portrait": "army", "col": "#c9a86a",
            "about": "REFUGEE EXTRACTION: the armoured company commander holding the town's outskirts: deep, gruff, steady until his position is overrun."}),
    ("DR", {"name": "CONVOY", "voice": "Driver (Kansai)", "pace": 1.15, "max_gap": 0.12, "portrait": "army", "col": "#e0c070",
            "about": "REFUGEE EXTRACTION: a convoy's lead driver (a bus driver in his fifties, Kansai speech): brave, salty, terrified when they're on him."}),
    ("RC", {"name": "KUROGANE", "voice": "Army (Kanda)", "pace": 1.15, "max_gap": 0.12, "portrait": "army", "col": "#c9a86a",
            "about": "REFUGEE EXTRACTION: the relief column's commander (2nd Armoured, callsign Kurogane: tanks and IFVs sent up the road out to help, scripts/evac_pressure.gd): loud over his engines, brave, hoarse."}),
    ("CV1", {"name": "CIVILIANS", "voice": "Pilot (Seya)", "portrait": "army",
             "about": "REFUGEE EXTRACTION: a woman in the crowd, heard faint on the army net (tools/voice/armynet.py)."}),
    ("CV2", {"name": "CIVILIANS", "voice": "Kuze (Jun)", "portrait": "army",
             "about": "REFUGEE EXTRACTION: an old man in the crowd, heard faint on the army net."}),
    ("CV3", {"name": "CIVILIANS", "voice": "Army (Ted)", "portrait": "army",
             "about": "REFUGEE EXTRACTION: a man in the crowd, heard faint on the army net."}),
    ("CV4", {"name": "CIVILIANS", "voice": "Pilot (Kuon)", "portrait": "army",
             "about": "REFUGEE EXTRACTION: a girl in the crowd, heard faint on the army net."}),
])

T_CP = "[stern] [urgent]"
T_EV = "[desperate] [breathless] [urgent]"
LINES = OrderedDict()


# Kana for the words the voices misread (Gemini QC, 2026-10-10): applied to "say" (what's voiced)
# when a line doesn't spell its own reading.
READ = [("避難完了", "ひなんかんりょう"), ("全機", "ぜんき"), ("各機", "かっき"), ("外縁", "がいえん"), ("兵器", "へいき"),
        ("弾倉", "だんそう"), ("車列", "しゃれつ"), ("要撃級", "ようげききゅう"), ("岸壁", "がんぺき"), ("抜けた", "ぬけた"),
        ("汽笛", "きてき"), ("橋が", "はしが"), ("船", "ふね"), ("支援", "しえん"), ("突撃級", "とつげききゅう"), ("戦術機", "せんじゅつき")]


def L(id_, sp, ja, en, tags, say=None, **kw):
    d = {"speaker": sp, "tags": tags, "ja": ja, "en": en}
    if not say:
        s = ja
        for k, v in READ:
            s = s.replace(k, v)
        if s != ja:
            say = s
    else:
        for k, v in READ:
            say = say.replace(k, v)
    if say:
        d["say"] = say
    d.update(kw)
    LINES[id_] = d


# CP
L("st_rf_cp_launch", "CP", "発進せよ。町の避難が始まっている。住民を逃がすまで、BETAを町に入れるな。", "You're cleared to launch. The town's evacuation has begun, so keep the BETA out until the residents are clear.", "[crisp] [stern] [urgent]")
L("st_rf_cp_update", "CP", "CPより全機。避難本部と連絡がついた。第一陣のバスはもう出ている。急げ。", "CP to all units. We've got through to the town's evacuation control, and the first buses are already out. Hurry.", "[crisp] [urgent]")
L("st_rf_cp_station", "CP", "CPより全機。地震計に反応あり、来るぞ。避難を開始させる。位置につけ。", "CP to all units. We have seismic contact, so they're coming. I'm starting the evacuation: take your positions.", "[crisp] [urgent]", say="CPより全機。じしんけいに反応あり、来るぞ。避難を開始させる。位置につけ。")
L("st_rf_cp_town", "CP", "避難完了まで町を守れ。一人でも多く逃がせ。それが今日の任務だ。", "Hold the town until the evacuation's done, and get as many people out as you can. That's the job today.", "[stern] [firm]")
L("st_rf_cp_contact", "CP", "BETA群、町に接近中！迎撃せよ！", "BETA closing on the town! Engage!", "[urgent] [shouting]")
L("st_rf_cp_sea", "CP", "ソナーに反応！海中から上陸してくるぞ！町の裏だ！", "Sonar contact! They're coming out of the sea! Behind the town!", "[alarmed] [shouting] [fast]")
# (by sea, the coast: Minato's people go out ship after ship from the quay, no buses; the town's aliases put these in
# place of the road's: data/sorties/zones/coast.json evac.port.lines)
L("st_rf_cp_quay", "CP", "住民は船で出す！岸壁と、そこへ下りる道を守れ！", "They go out by ship! Hold the quay and the streets down to it!", "[shouting] [urgent] [intense]",
  say="住民は船で出す！がんぺきと、そこへ下りる道を守れ！", salt="3")
L("st_rf_cp_alone", "CP", "支援はない。陸軍も砲兵も南へ下がった。町にいるのはお前たちだけだ。", "There's no support: the army and the guns have pulled back south, so you're all that town has.", "[grim] [firm]")
L("st_rf_cp_lasers", "CP", "レーザー級だ！高台に陣取った！町の上空はもう安全じゃない、低く飛べ！", "Laser-class! They've set up on the high ground! The sky over the town isn't safe any more: stay low!", "[alarmed] [urgent] [fast]")
L("st_rf_cp_last", "CP", "最終車列だ。残り全員を乗せる。これを守り抜け！", "This is the last convoy. Everyone left gets on it. Get it out!", "[urgent] [intense]")
L("st_rf_cp_ships", "CP", "船が出るまで岸壁を守れ。出港まで二分。一歩も引くな！", "Hold the quay until the ships sail. Two minutes to casting off. Don't give an inch!", "[urgent] [intense]", say="船が出るまで岸壁を守れ。しゅっこうまで、にふん。一歩も引くな！")
L("st_rf_cp_fb_hold", "CP", "あと二分持たせろ。それで最後の車列が出る。その後は撤退だ。", "Hold for two more minutes. That'll get the last convoy out, and then you fall back.", "[urgent] [firm]", say="あと、にふん持たせろ。それで最後の車列が出る。その後は撤退だ。")
L("st_rf_cp_fallback", "CP", "時間だ。全機、防衛線まで後退せよ。町は…放棄する。", "That's time. All units, fall back to the line. The town is... abandoned.", "[grim] [heavy] [firm]")
L("st_rf_cp_rtb", "CP", "CP了解。全機、帰投せよ。…よくやった。", "CP copies. All units, RTB. ...Good work.", "[tired] [quiet]")
# (every convoy lost with people still in the town: the withdrawal, rtb_lost)
L("st_rf_cp_none", "CP", "CPより全機。車列は全滅した。…もう、そこに留まる理由はない。防衛線まで後退せよ。", "CP to all units. The convoys are gone. ...There's no reason left to stay. Fall back to the line.", "[grim] [strained] [heavy] [angry]",
  say="CPより全機。しゃれつは、ぜんめつした。…もう、そこに留まる理由はない。ぼうえいせんまで後退せよ。")
L("st_rf_cp_abort", "CP", "全機、撤退だ！これは命令だ！町には…もう構うな！", "All units, withdraw! That's an order! The town... leave it!", "[shouting] [harsh] [urgent]")
# 01
L("st_rf_01_launch", "01", "全機、私に続け。町まで低く飛ぶ。着いたら、あの人たちの盾になる。", "All units, on me. Low all the way to the town. When we get there, we're their shield.", "[focused] [determined]")
L("st_rf_01_town", "01", "見えた…あれが全部、避難民。誰一人、死なせない。", "There... all of those are refugees. Not one of them dies.", "[awed] [determined] [quiet]")
L("st_rf_01_posts", "01", "各機、町の外縁に展開！道路と広場から目を離すな！", "Spread out on the edge of town! Keep your eyes on the road and the square!", "[commanding] [urgent]")
L("st_rf_01_weapons", "01", "兵器使用自由！一匹も通すな！", "Weapons free! Not one of them gets through!", "[shouting] [fierce]")
L("st_rf_01_split", "01", "二方向から来る！二番、三番、側面を頼む！私は正面を抑える！", "They're coming from two sides! Two, Three, take the flank! I'll hold the front!", "[urgent] [commanding] [fast]")
L("st_rf_01_reload", "01", "今のうちに弾倉を替えて。次はもっと来る。", "Change your magazines while you can. More are coming.", "[tense] [low]")
L("st_rf_01_breakdown", "01", "バスが止まった！あそこに群がられたら終わりよ、急いで！", "The buses have stopped! If they swarm them, it's over! Move!", "[alarmed] [urgent] [fast]")
L("st_rf_01_detour", "01", "迂回路は畑の中、丸見えよ！車列の上に張り付いて！", "The detour's across the fields, wide open! Stay right over the convoys!", "[urgent] [commanding]")
L("st_rf_01_lasers", "01", "低く！建物を盾にして近づくの！高度を上げたら焼かれる！", "Low! Use the buildings and close in! Climb and they'll burn you!", "[urgent] [intense] [fast]")
L("st_rf_01_lasers_done", "01", "レーザー級、全滅！空が戻った！町へ戻るわよ！", "Laser-class down! The sky's ours again! Back to the town!", "[relieved] [fierce]")
L("st_rf_01_trapped", "01", "取り残された人たちがいる！あの通りを掃除するわよ、私に続いて！", "There are people cut off! We're clearing that street: on me!", "[urgent] [commanding]")
L("st_rf_01_grapplers", "01", "要撃級が町の中に！近接戦闘、腕に気をつけて！", "Grappler-class in the town! Close quarters: watch the claws!", "[alarmed] [urgent]")
L("st_rf_01_last", "01", "これが最後よ！全員乗るまで、ここを動かない！", "This is the last one! We don't move until everyone's aboard!", "[fierce] [determined] [shouting]")
L("st_rf_01_escort", "01", "車列の両脇を固めて！バスに近づくものは全部撃て！", "Cover both sides of the convoy! Anything that gets near the buses, shoot it!", "[commanding] [intense]")
L("st_rf_01_quay", "01", "岸壁を守るわよ！船には一匹も近づけさせない！", "We hold the quay! Not one of them gets near the ships!", "[fierce] [commanding]")
L("st_rf_01_rtb", "01", "全機、帰投する。…あの人たちの顔、忘れないで。", "All units, we're going home. ...Remember their faces.", "[tired] [quiet] [warm]")
L("st_rf_01_through", "01", "抜けた…！みんな、やったよ…！", "They're through...! Everyone... we did it...!", "[breathless] [emotional] [relieved]")
L("st_rf_01_lost", "01", "そんな…最後の車列が…ごめんなさい…", "No... the last convoy... I'm sorry...", "[shaken] [broken] [quiet]")
L("st_rf_01_bus", "01", "バスがやられた！これ以上やらせるな！", "They got a bus! No more!", "[furious] [shouting]")
L("st_rf_01_breaking", "01", "突破されてる！二人とも私に続いて、塞ぐわよ！", "They're breaking through! Both of you on me, we plug it!", "[urgent] [commanding] [fast]")
L("st_rf_01_pullback", "01", "後退して。…後退して…！", "Pull back. ...Pull back...!", "[bitter] [choked] [hoarse] [furious]", say="こうたいして。…こうたいして…！")
# The second element (scripts/evac.gd _element_tick, 2026-10-22): the SL sends Two and Three, Two takes it, Two brings them back.
L("st_rf_01_pair_road", "01", "二番、三番、道路へ！バスとの間に入って！", "Two, Three: the road! Get between them and the buses!", "[urgent] [commanding] [fast]")
L("st_rf_01_pair_square", "01", "二番、三番、広場へ！人のところへ行かせないで！", "Two, Three: the square! Don't let them reach the people!", "[urgent] [commanding] [fast]")
L("st_rf_01_pair_quay", "01", "二番、三番、岸壁へ！人のところへ行かせないで！", "Two, Three: the quay! Don't let them reach the people!", "[shouting] [urgent] [commanding] [fast]", say="にばん、さんばん、ふとうへ！みんなのところへ、いかせないで！")
L("st_rf_01_pair_town", "01", "二番、三番、私たちが戻るまで町を守って！", "Two, Three: hold the town till we're back!", "[urgent] [commanding]")
L("st_rf_02_on_it", "02", "了解！三番、続いて！", "On it! Three, with me!", "[urgent] [sharp] [breathless]")
L("st_rf_02_rejoin", "02", "こっちは片付いた！二番、三番、そっちに戻る！", "Clear here! Two and Three, coming back to you!", "[breathless] [urgent] [relieved]")
# 02
L("st_rf_02_transit", "02", "町まであと少し。煙が見える…もう始まってる。", "Almost at the town. I can see smoke... it's already started.", "[tense] [quiet]")
L("st_rf_02_quiet", "02", "子供がこっちに手を振ってる…", "There's a kid waving at us...", "[soft] [moved]")
L("st_rf_02_north", "02", "北から来る！", "Contact north!", "[urgent] [sharp]")
L("st_rf_02_east", "02", "東から接近！", "Coming from the east!", "[urgent] [sharp]")
L("st_rf_02_south", "02", "南側にも！回り込まれてる！", "South side too! They're getting round us!", "[alarmed] [urgent]")
L("st_rf_02_west", "02", "西から来るぞ！", "From the west!", "[urgent] [sharp]")
L("st_rf_02_charge", "02", "突撃級だ！道路に向かってる！車列が危ない！", "Destroyer-class! They're going for the road! The convoy!", "[alarmed] [shouting] [fast]")
L("st_rf_02_bridge", "02", "突撃級が橋に向かってる！止められない！", "Destroyers heading for the bridge! I can't stop them!", "[panicked] [shouting]")
L("st_rf_02_bus", "02", "バスが…！中に人が乗ってたのに…！", "The bus...! There were people on it...!", "[horrified] [breaking]")
L("st_rf_02_truck", "02", "弾薬トラックがやられた！もう補給できない、弾を節約して！", "The ammo truck's gone! No more rearming: save your rounds!", "[alarmed] [urgent]", say="だんやく、トラックがやられた！もう補給できない、弾を節約して！")
L("st_rf_02_home", "02", "…何人、助けられたんだろう。", "...How many did we save, I wonder.", "[tired] [quiet]")
L("st_rf_02_sorry", "02", "ごめんなさい…ごめんなさい…", "I'm sorry... I'm sorry...", "[crying] [quiet]")
# 03
L("st_rf_03_transit", "03", "避難民の護衛か…BETA相手に町一個守れってのかよ。", "Escorting refugees... they want us to hold a whole town against the BETA?", "[tense] [fast]")
L("st_rf_03_crowd", "03", "うわ、広場、人でいっぱいだ…あれ全部逃がすの？", "Whoa, the square's packed... we're getting all of them out?", "[nervous] [awed]")
L("st_rf_03_north", "03", "北！数が多い！", "North! There's a lot of them!", "[panicked] [shouting]")
L("st_rf_03_east", "03", "東側、来た来た来た！", "East side, here they come!", "[panicked] [fast]")
L("st_rf_03_south", "03", "南だ！後ろに回られた！", "South! They're behind us!", "[panicked] [shouting]")
L("st_rf_03_west", "03", "西からも来やがった！", "They're coming from the west too!", "[angry] [shouting]")
L("st_rf_03_sea", "03", "海から！？冗談だろ、町の真後ろじゃないか！", "From the sea!? You're kidding, that's right behind the town!", "[shocked] [shouting]")
L("st_rf_03_lull", "03", "…静かになった。こういう時が一番嫌なんだよ。", "...It's gone quiet. I hate it most when it's like this.", "[uneasy] [low]")
L("st_rf_03_pinned", "03", "頭も上げられない！レーザー級をなんとかしないと！", "I can't even get my head up! We've got to do something about those Laser-class!", "[frustrated] [urgent]")
L("st_rf_03_horn", "03", "汽笛だ…！行け、行けっ！", "The horn...! Go, go!", "[emotional] [shouting]")
L("st_rf_03_leaving", "03", "まだ町に人がいるのに…！", "There are still people in the town...!", "[anguished] [shouting]")
L("st_rf_03_abort", "03", "置いていくのかよ！まだあんなに人がいるのに！", "We're leaving them!? There's still so many of them!", "[furious] [anguished] [shouting]")
L("st_rf_03_burning", "03", "全部…全部燃えてる…！あの人たち、バスを待ってたんだぞ！くそっ…くそおおっ！", "They're all... all burning...! Those people were waiting for those buses! Damn it... DAMN IT!", "[anguished] [furious] [crying] [shouting]")
L("st_rf_03_bus", "03", "くそっ、バスが燃えてる！", "Damn it, the bus is on fire!", "[horrified] [shouting]")
# EV
L("st_rf_ev_hello", "EV", "こちら避難本部！ああ、戦術機…来てくれた！住民の避難を開始しています、どうか守ってください！", "This is evacuation control! Oh, TSFs... you came! We're evacuating the town, please, protect us!", "[relieved] [breathless] [urgent]", say="こちら避難本部！ああ、せんじゅつき…来てくれた！住民の避難を開始しています、どうか守ってください！")
L("st_rf_ev_first", "EV", "第一陣、出発します！次のバスに乗せて、急いで！", "First group leaving! Get them on the next bus, hurry!", "[urgent] [shouting]", say="だいいちじん、出発します！次のバスに乗せて、急いで！")
L("st_rf_ev_more", "EV", "まだ来るんですか！？まだ半分も逃がせてないのに！", "There's more!? We haven't got half of them out yet!", T_EV)
L("st_rf_ev_flank", "EV", "反対側からも！？そっちには誰もいないんです！", "From the other side too!? There's nobody over there!", T_EV)
L("st_rf_ev_breakdown", "EV", "車列が故障で止まってます！満員なんです、お願い、守って！", "A convoy's broken down! It's full, please, protect it!", T_EV)
L("st_rf_ev_bridge", "EV", "橋が！橋が落ちました！車列は畑の道へ回します！", "The bridge! The bridge is down! I'm sending the convoys round by the field road!", "[panicked] [shouting]")
L("st_rf_ev_trapped", "EV", "通りに人が取り残されてます！BETAに囲まれて動けない！", "There are people trapped in a street! Surrounded, they can't move!", T_EV)
L("st_rf_ev_grapplers", "EV", "大きいのが町の中に！広場に向かってる！", "Big ones in the town! Heading for the square!", "[terrified] [shouting]")
L("st_rf_ev_last", "EV", "最後の車列です！残っている人は全員、乗って！急いで！", "This is the last convoy! Everyone who's left, get on! Hurry!", "[shouting] [urgent] [hoarse]")
L("st_rf_ev_ships", "EV", "全員、岸壁へ！船に乗って！乗れるだけ乗せて！", "Everyone to the quay! Get on the ships! As many as they'll take!", "[shouting] [urgent] [hoarse]", say="全員、がんぺきへ！船に乗って！乗れるだけ乗せて！")
L("st_rf_ev_ships30", "EV", "あと三十秒で出港です！走って、走って！", "Thirty seconds to casting off! Run, run!", "[shouting] [desperate]", say="あと、さんじゅうびょうで、しゅっこうです！走って、走って！")
L("st_rf_ev_sail", "EV", "出港します！ありがとう…ありがとう！", "We're casting off! Thank you... thank you!", "[emotional] [crying] [shouting]", say="しゅっこうします！ありがとう…ありがとう！")
L("st_rf_ev_30s", "EV", "あと三十秒！最後の人たちが乗ってます！", "Thirty seconds! The last of them are boarding!", "[shouting] [desperate]", say="あと、さんじゅうびょう！最後の人たちが乗ってます！")
L("st_rf_ev_goodbye", "EV", "まだ…まだ残ってる人が…いえ。…わかりました。", "There are still... still people... no. ...I understand.", "[broken] [quiet] [trembling]")
L("st_rf_ev_none", "EV", "…今のが、最後の車両でした。もう…もう、守るものは…何も…", "...That was the last of the trucks. There's nothing... nothing left to hold for...", "[broken] [hoarse] [crying] [trembling]",
  say="…今のが、さいごの、しゃりょうでした。もう…もう、守るものは…何も…")
L("st_rf_ev_dontgo", "EV", "待って！行かないで！まだ人がいるの！お願い、戻ってきて！", "Wait! Don't go! There are still people here! Please, come back!", "[screaming] [desperate] [crying]")
L("st_rf_ev_out_a", "EV", "車列、防衛線を通過！無事です！", "Convoy's through the line! They're safe!", "[relieved] [urgent]")
L("st_rf_ev_out_b", "EV", "また一台抜けました！次、急いで！", "Another one's through! Next, hurry!", "[relieved] [fast]")
L("st_rf_ev_lost_a", "EV", "バスが…！ああ、子供たちが乗ってたのに…！", "The bus...! Oh god, there were children on it...!", "[horrified] [crying]")
L("st_rf_ev_lost_b", "EV", "車列との通信途絶…そんな…", "We've lost contact with the convoy... no...", "[shaken] [quiet]", say="車列との通信、とぜつ…そんな…")
L("st_rf_ev_north", "EV", "北側が突破されます！家の間に入り込んでる！", "The north side's breaking! They're in among the houses!", T_EV)
L("st_rf_ev_east", "EV", "東側が破られた！東の通りにBETAが！", "The east side's broken! BETA in the east streets!", T_EV)
L("st_rf_ev_south", "EV", "南側に回り込まれてます！道路が危ない！", "They're round to the south! The road's in danger!", T_EV)
L("st_rf_ev_west", "EV", "西側から入られました！西の住宅地に！", "They're in from the west! In the west houses!", T_EV)
L("st_rf_ev_square", "EV", "広場に！広場にBETAが！みんな逃げて！", "The square! BETA in the square! Everyone run!", "[screaming] [terrified]")
L("st_rf_ev_road", "EV", "道路にBETAが出た！車列の進路が塞がれる！", "BETA on the road! They're cutting off the convoys!", T_EV)
L("st_rf_ev_quay", "EV", "岸壁に！岸壁にBETAが！みんな、下がって！", "The quay! BETA on the quay! Everyone, get back!", "[screaming] [terrified]", say="ふとうに！ふとうに、BETAが！みんな、下がって！")  # (ふとう: がんぺき was heard as かんぺき, Gemini QC)
L("st_rf_ev_gangway", "EV", "タラップに近づけない！乗せられないんです！岸壁からどけて！", "We can't get to the gangways! We can't load! Get them off the quay!", "[screaming] [desperate] [urgent]", say="タラップに近づけない！乗せられないんです！がんぺきから、どけて！")
L("st_rf_ev_ship_full", "EV", "満員です、出港します！次の船が入ります、急いで！", "She's full, she's casting off! The next ship's coming in, hurry!", "[shouting] [urgent] [breathless]", say="満員です、しゅっこうします！次の船が入ります、急いで！")
L("st_rf_ev_ship_in", "EV", "次の船が着きました！岸壁へ、岸壁へ走って！", "The next ship's alongside! To the quay, run for the quay!", "[shouting] [urgent]", say="次の船が着きました！がんぺきへ、がんぺきへ走って！")
L("st_rf_ev_ship_out", "EV", "一隻、港を出ました！あの人たちは助かった！", "One's out of the harbour! Those people are safe!", "[relieved] [urgent] [breathless]", say="船が、いっせき、みなとを出ました！あの人たちは、助かった！", salt="2")
L("st_rf_ev_grapplers_quay", "EV", "大きいのが町の中に！岸壁に向かってる！", "Big ones in the town! Heading for the quay!", "[terrified] [shouting]", say="大きいのが町の中に！ふとうに向かってる！")
L("st_rf_ev_half", "EV", "半分を超えました…！半分が逃げられた！", "We're past half...! Half of them are out!", "[breathless] [relieved]")
L("st_rf_ev_bd_lost", "EV", "故障した車列が…全滅です…", "The broken-down convoy... it's gone...", "[shaken] [broken]")
L("st_rf_ev_trapped_out", "EV", "取り残された人たちが出てきた！広場に向かってます！", "The trapped people are coming out! They're heading for the square!", "[relieved] [urgent]")
L("st_rf_ev_trapped_dead", "EV", "あの通りから…応答がありません…", "That street... there's no answer...", "[shaken] [quiet]")
L("st_rf_ev_last_lost", "EV", "最後の車列が…応答して！誰か、応答して！", "The last convoy... answer me! Someone, answer!", "[screaming] [desperate]")
L("st_rf_ev_ships_out", "EV", "船は沖へ出ました…助かった…みんな、助かったんです…", "The ships are out to sea... they made it... they all made it...", "[crying] [relieved] [quiet]")
L("st_rf_ev_v_good", "EV", "ほとんどの人が逃げられました。あなたたちのおかげです。…本当に、ありがとう。", "Almost everyone got out. Because of you. ...Thank you, truly.", "[tired] [emotional] [warm]")
L("st_rf_ev_v_mixed", "EV", "半分以上は助かりました。でも…でも、たくさん死にました。", "More than half made it. But... so many died.", "[tired] [shaken]")
L("st_rf_ev_v_bad", "EV", "…ほとんど、助けられませんでした。町は…町はもうありません。", "...We hardly saved anyone. The town... the town is gone.", "[broken] [quiet]")
# DR
L("st_rf_dr_go_a", "DR", "一号車、出るぞ！しっかりつかまっとけ！", "Lead bus, moving out! Hold on tight!", "[gruff] [shouting]", say="いちごうしゃ、出るぞ！しっかりつかまっとけ！")
L("st_rf_dr_go_b", "DR", "満員や、出発するで！道、空けといてくれよ！", "We're full, we're going! Keep the road clear for us!", "[gruff] [shouting] [urgent]", say="まんいんや、しゅっぱつするで！！道、空けといてくれよ！！", salt="21")
L("st_rf_dr_go_c", "DR", "次の車列、出るぞ！護衛、頼んだぞ！", "Next convoy moving! We're counting on you!", "[shouting] [urgent]", say="次のしゃれつ、出るぞ！！護衛、頼んだぞ！！", settings={'stability': 0.0})
L("st_rf_dr_breakdown", "DR", "エンジンが止まった！くそっ、動け、動けよ！満員なんだぞ！", "The engine... it's dead! Damn it, move, move! We're full!", "[panicked] [shouting]", say="エンジンが止まった！！くそっ、動け！動けよぉっ！！満員なんだぞ！！", settings={'stability': 0.0}, salt="21")
L("st_rf_dr_moving", "DR", "かかった！動くぞ！ありがとう、戦術機！", "It's caught! We're moving! Thank you, TSF!", "[shouting] [relieved]", say="かかった！！動くぞぉっ！！ありがとう、せんじゅつき！！", settings={'stability': 0.0})
L("st_rf_dr_last", "DR", "最後の車列、出るぞ！屋根の上まで人が乗っとる、守ってくれ！", "Last convoy moving out! People are up on the roofs, protect us!", "[shouting] [desperate]")
L("st_rf_dr_through", "DR", "抜けた…抜けたぞ！防衛線や！みんな、助かったで！", "We're through... we're through! It's the line! Everyone, we made it!", "[shouting] [crying]", say="ぬけた！！ぬけたぞぉっ！！防衛線や！！みんな、助かったでぇっ！！", settings={'stability': 0.0})
L("st_rf_dr_hit_a", "DR", "うわああっ！横から来た！止まれへん、止まれへんぞ！", "Aaagh! From the side! Can't stop, can't stop!", "[screaming] [panicked]", say="[screaming] うわああああっ！！横から来た！！ [panicked] 止まれへん！止まれへんぞぉっ！！", settings={'stability': 0.0}, salt="21")
L("st_rf_dr_hit_b", "DR", "取り付かれた！窓が！子供が、子供があっ！", "They're on us! The windows! The children, the children!", "[screaming] [terrified]", say="[screaming] 取り付かれたぁっ！！窓が！！ [sobbing] 子供が、子供があああっ！！", settings={'stability': 0.0})
L("st_rf_dr_hit_c", "DR", "助けてくれ！誰か、誰かあっ！", "Help us! Someone, someone!", "[screaming] [terrified] [desperate] [hoarse] [raw chest voice]", settings={'stability': 0.0})
# AO / FD
L("st_rf_ao_hello", "AO", "こちら機甲中隊。町の外れは我々が持つ。持てる限りはな。", "Armoured company here. We'll hold the edge of town. For as long as we can.", "[gruff] [steady]", say="こちら、きこうちゅうたい。町の外れは我々が持つ。持てる限りはな。")
L("st_rf_ao_contact", "AO", "敵影多数！全車、撃て！一歩も通すな！", "Lots of them! All vehicles, fire! Not one gets through!", "[shouting] [gruff]", say="てきえい、多数！全車、撃て！一歩も通すな！")
L("st_rf_ao_heavy", "AO", "数が多すぎる！戦術機、こっちを支援してくれ！", "There's too many! TSF, we need support here!", "[shouting] [strained]", say="数が多すぎる！せんじゅつき、こっちを支援してくれ！")
L("st_rf_ao_overrun", "AO", "陣地が突破された！もう持たん！後は頼む…！", "The position's overrun! We can't hold! It's up to you now...!", "[screaming] [desperate]")
L("st_rf_ao_rearm", "AO", "弾薬はトラックだ！持てるだけ持って行け！", "The ammo's on the truck! Take all you can carry!", "[gruff] [shouting]", say="だんやくはトラックだ！持てるだけ持って行け！")
L("st_rf_fd_shot", "FD", "射撃開始、効力射！町の手前に落とす！", "Fire for effect! Dropping them short of the town!", "[energetic] [urgent]", say="射撃開始、こうりょくしゃ！町の手前に落とす！")
L("st_rf_fd_splash", "FD", "弾着、今！", "Splash, now!", "[energetic] [sharp]", say="だんちゃく、今！")
# The polish pass (2026-10-10): the ammunition truck's reminder, the last convoy's run (stop-start,
# the ambush, the open road, counting them home).
L("st_rf_cp_ammo", "CP", "CPより全機！弾薬トラックは避難路沿いだ！弾が切れる前に、横に降りて補給しろ！", "CP to all units! The ammo truck's on the road out! Before you're dry, land beside it and rearm!", "[urgent] [fast] [intense]",
  say="CPより全機！だんやくトラックは、ひなんろ沿いだ！弾が切れる前に、横に降りて補給しろ！")
L("st_rf_cp_eta", "CP", "最終車列、防衛線まであと少しだ！止めるな、走らせ続けろ！", "Last convoy, the line's close now! Don't let them stop: keep them moving!", "[urgent] [intense]")
L("st_rf_01_ammo", "01", "弾が少ない人は避難路の弾薬トラックへ！横に降りて補給して、すぐ戻って！", "Anyone low on rounds, the ammo truck's on the road out! Land beside it, rearm, and get straight back!", "[urgent] [commanding]",
  say="弾が少ない人は、ひなんろの、だんやくトラックへ！横に降りて補給して、すぐ戻って！")
L("st_rf_01_ahead", "01", "道路の前にBETA！車列が止まった、先に出て掃除するわよ！", "BETA on the road ahead! The convoy's stopped: we go ahead and clear it!", "[urgent] [commanding] [fast]")
L("st_rf_02_ambush", "02", "畑から出てきた！道路の前に回り込まれる！", "They're coming out of the fields! They're cutting across the road ahead!", "[alarmed] [shouting] [fast]")
L("st_rf_03_behind", "03", "後ろから追いつかれる！もっと速く、速く！", "They're catching up behind us! Faster, faster!", "[panicked] [shouting]")
L("st_rf_ev_halfway", "EV", "最終車列、半分まで来ました！お願い、このまま…！", "The last convoy's halfway! Please, just like this...!", "[desperate] [breathless] [urgent]",
  say="さいしゅうしゃれつ、半分まで来ました！お願い、このまま…！")
L("st_rf_ev_line", "EV", "防衛線が見えます！もう少し、もう少しです！", "I can see the line! Almost, almost there!", "[desperate] [hopeful] [shouting]", say="ぼうえいせんが見えます！もう少し、もう少しです！")
L("st_rf_ev_board", "EV", "まだ来ます！まだみんな走ってきてる！バスを守って、もう少しだけ！", "More are still coming! They are still running for it! Protect the buses, just a little longer!", "[screaming] [desperate] [breathless]", say="まだ来ます！！まだみんな、走ってきてる！！バスを守って！もう少しだけっ！！", salt="51")
L("st_rf_ev_board_20", "EV", "あと二十秒！最後の人たちが走ってくる！急いで！", "Twenty seconds! The last of them are running for it! Hurry!", "[screaming] [desperate]", say="あと、にじゅうびょうっ！！最後の人たちが、走ってくる！！急いでっ！！", salt="53")
L("st_rf_ev_lot", "EV", "駐車場に！バスの方に向かってます！", "The lot! They are going for the buses!", "[screaming] [terrified]", say="[screaming] ちゅうしゃじょうに！！バスの方に向かってますっ！！", salt="43")
L("st_rf_dr_stop", "DR", "前に何かおる！止まるぞ、止まる！", "Something on the road ahead! We're stopping, stopping!", "[panicked] [shouting]")
L("st_rf_dr_clear", "DR", "道が空いた！行くで、しっかりつかまっとけ！", "Road's clear! We're going, hold on!", "[gruff] [shouting]", salt="21")
L("st_rf_dr_through_them", "DR", "もう待てん！突っ込むで、みんな伏せとけ！", "We can't wait any more! We're going through them, everyone get down!", "[shouting] [furious]", say="もう待てん！！突っ込むでぇっ！！みんな伏せとけぇっ！！", settings={'stability': 0.0})
L("st_rf_dr_fast", "DR", "道が開けた！アクセル全開や！", "Open road! Foot to the floor!", "[gruff] [fierce] [shouting]")
L("st_rf_dr_board_10", "DR", "あと十秒で出るで！バスに寄せつけんといてくれ！", "Ten seconds and we go! Keep them off the buses!", "[shouting] [urgent]", say="あと、じゅうびょうで出るで！！バスに寄せつけんといてくれ！！")
# REFUGEE v3 (the Developer's playtest, 2026-10-23: "let up the pressure for a brief window every now and then so the
# refugees can board; a laser window, a small destroyer pack, allied mechanised units rocking up to help"):
# scripts/evac_pressure.gd says them when they happen.
L("st_rf_cp_regroup", "CP", "奴らの足が止まった、立て直してる！今だ、今のうちに乗せろ！", "They've stopped, they're regrouping! Now: get them aboard NOW!", "[shouting] [urgent] [intense]",
  say="やつらの足が止まった、立て直してる！今だ、今のうちに乗せろ！", salt="7")
L("st_rf_cp_regroup_b", "CP", "BETAの足が止まった！この隙に一人でも多く乗せろ！", "The BETA have stopped! Use it: get as many aboard as you can!", "[shouting] [urgent] [fast]")
L("st_rf_cp_again", "CP", "また来るぞ！全機、位置に戻れ！", "Here they come again! All units, back to your positions!", "[shouting] [urgent] [harsh]")
L("st_rf_cp_lz_window", "CP", "高台にレーザー級の新たな群れ！上空は焼かれるぞ、高度を上げるな！", "A new Laser-class group on the high ground! The sky's theirs: don't climb!", "[alarmed] [shouting] [fast]",
  say="高台にレーザー級の新たな群れ！！上空は焼かれるぞ、高度を上げるなっ！！", salt="5")
L("st_rf_cp_lz_ships", "CP", "レーザー級から船が丸見えだ！あいつらを黙らせろ！", "The Laser-class can see the ships! Shut them up!", "[alarmed] [shouting] [urgent]")
L("st_rf_cp_lz_gone", "CP", "レーザー級の群れ、移動を始めた…照射は止んだ。", "The Laser-class group's moving off... the beams have stopped.", "[tense] [urgent]", say="レーザー級の群れ、移動を始めた…しょうしゃは、やんだ。")
L("st_rf_cp_dd", "CP", "突撃級の小集団、町へ突進中！止めなければ町が潰されるぞ！", "A Destroyer-class pack, charging the town! Stop them or they'll flatten it!", "[alarmed] [shouting] [fast] [intense]",
  say="とつげききゅうの小集団、町へ突進中！止めなければ町が潰されるぞ！")
L("st_rf_cp_dd_dead", "CP", "突撃級、全滅を確認。よくやった、町は無事だ。", "Destroyer-class pack destroyed. Good work: the town's still standing.", "[urgent] [relieved] [firm]",
  say="とつげききゅう、全滅を確認。よくやった、町は無事だ。")
L("st_rf_cp_relief", "CP", "CPより全機！機甲部隊を一個回せた！避難路を上ってそちらへ向かっている！", "CP to all units! I've freed up an armoured unit! It's coming up the road out to you!", "[urgent] [fast] [firm]",
  say="CPより全機！きこうぶたいを一個回せた！ひなんろを上って、そちらへ向かっている！")
L("st_rf_cp_hl", "CP", "重光線級だ！岬の上から船を狙っている！最優先で潰せ！", "Heavy Laser-class! It's on the headland, targeting the ships! Kill it, top priority!", "[alarmed] [shouting] [intense] [fast]",
  say="じゅうこうせんきゅうだ！！みさきの上から、船を狙っている！！最優先で潰せっ！！", salt="2", settings={'stability': 0.3})
L("st_rf_ev_lull", "EV", "今です！走って、みんな走って！乗って、早く！", "Now! Run, everyone run! Get aboard, quick!", "[screaming] [desperate] [breathless]")
L("st_rf_ev_dd_in", "EV", "家が…家が潰されてる！町の中に突っ込んできた！", "The houses... they're crushing the houses! They've charged right into the town!", "[screaming] [terrified] [crying]")
L("st_rf_ev_ship_hit", "EV", "船が…船が撃たれた！燃えてる…沈んでいく…！", "The ship... the ship's been hit! It's burning... it's going down...!", "[screaming] [crying] [horrified]")
L("st_rf_ev_ship_burn", "EV", "船に火が！甲板にまだ人がいるのに！", "Fire on the ship! There are still people on the deck!", "[screaming] [desperate]", say="船に火が！かんぱんに、まだ人がいるのに！")
L("st_rf_rc_coming", "RC", "こちら機甲第二中隊、くろがね！避難路を上っている！二分で着く、持たせろ！", "This is 2nd Armoured, Kurogane! Coming up the road! Two minutes: hold on!", "[shouting] [gruff] [urgent]",
  say="こちら、きこうだいにちゅうたい、くろがね！ひなんろを上っている！にふんで着く、持たせろ！")
L("st_rf_rc_in", "RC", "くろがね、配置についた！こっち側は任せろ！", "Kurogane in position! We've got this side!", "[shouting] [gruff] [fierce]")
L("st_rf_rc_heavy", "RC", "数が多い！戦術機、こっちに援護を頼む！", "There's too many! TSF, we need cover over here!", "[shouting] [strained] [urgent]", say="数が多い！せんじゅつき、こっちに援護を頼む！")
L("st_rf_rc_lost", "RC", "くろがね…全滅…！すまん…後は…！", "Kurogane's... finished...! Sorry... it's yours...!", "[screaming] [desperate] [hoarse]",
  say="くろがね…全滅…！！すまん…！！後は…頼む…！！", salt="2", settings={'stability': 0.2})
L("st_rf_01_lull", "01", "止まった…今のうちよ！弾倉を替えて、人を通して！", "They've stopped... now's our chance! Change magazines, let the people through!", "[breathless] [urgent] [commanding]")
L("st_rf_01_dd", "01", "突撃級が町へ！二番、三番、私と止めるわよ！", "Destroyers going for the town! Two, Three, we stop them, with me!", "[shouting] [urgent] [commanding] [fast]",
  say="とつげききゅうが、まちへ！！にばん、さんばん、私と止めるわよっ！！", salt="5")
L("st_rf_02_relief", "02", "戦車だ！味方が来てくれた！", "Tanks! Our people are here!", "[relieved] [shouting] [breathless]")
L("st_rf_03_dd_town", "03", "家ごと潰してやがる…！中にまだ人がいたかもしれないのに！", "They're crushing whole houses...! There could've still been people in there!", "[furious] [horrified] [shouting]")
# THE NEW STRAINS (every sortie type: scripts/strain_watch.gd): the Heavy Laser-class and the Fort-class, seen and killed.
L("st_sx_cp_hl_spot", "CP", "重光線級を確認！上がるな、焼かれるぞ！地面すれすれを飛べ！", "Heavy Laser-class confirmed! Don't climb, it'll burn you! Keep right down on the deck!", "[alarmed] [shouting] [intense] [fast]",
  say="じゅうこうせんきゅうを確認！上がるな、焼かれるぞ！地面すれすれを飛べ！", salt="7")
L("st_sx_cp_hl_dead", "CP", "重光線級を撃破した！やったぞ！", "Heavy Laser-class down! You got it!", "[shouting] [relieved] [fierce] [fast]", say="じゅうこうせんきゅうを撃破した！やったぞ！", salt="7")
L("st_sx_cp_fort_spot", "CP", "要塞級だ！要塞級が出た！触手の届く距離に入るな、脚の関節を狙え！", "Fort-class! It's a Fort-class! Stay out of the stinger's reach, go for the knee joints!", "[alarmed] [shouting] [fast] [intense]",
  say="ようさいきゅうだ！ようさいきゅうが出た！しょくしゅの届く距離に入るな、脚の関節を狙え！")
L("st_sx_cp_fort_dead", "CP", "要塞級が倒れた！やったぞ、よくやった！", "The Fort-class is down! You did it, well done!", "[shouting] [relieved] [fierce] [fast]", say="ようさいきゅうが倒れた！やったぞ、よくやった！", salt="7")
L("st_sx_01_hl", "01", "重光線級…！高度を上げないで！地形に隠れて近づくの！", "A Heavy Laser-class...! Don't climb! Keep to the ground and close in!", "[alarmed] [urgent] [commanding] [fast]",
  say="じゅうこうせんきゅう…！高度を上げないで！地形に隠れて近づくの！")
L("st_sx_01_fort", "01", "要塞級…！近づきすぎないで！脚を一本ずつ落とすわよ！", "A Fort-class...! Don't get too close! We take its legs off one at a time!", "[alarmed] [urgent] [commanding]",
  say="ようさいきゅう…！！近づきすぎないで！！脚を一本ずつ落とすわよっ！！", salt="2", settings={'stability': 0.3})
# civilians (the army net: faint, cut)
L("cv_1", "CV1", "助けて！誰か！", "Help! Somebody!", "[screaming] [terrified]")
L("cv_2", "CV1", "子供が、子供がいないの！", "My child, I can't find my child!", "[screaming] [desperate]")
L("cv_3", "CV2", "早く、バスに乗れ！", "Hurry, get on the bus!", "[shouting] [strained]")
L("cv_4", "CV2", "もう歩けん…先に行け…", "I can't walk any more... go on without me...", "[exhausted] [quiet]")
L("cv_5", "CV3", "来るぞ！逃げろ、逃げろ！", "They're coming! Run, run!", "[screaming] [panicked]")
L("cv_6", "CV3", "押すな！押すなって！", "Don't push! Stop pushing!", "[shouting] [panicked]")
L("cv_7", "CV4", "お母さん！お母さんどこ！？", "Mum! Mum, where are you!?", "[crying] [screaming]")
L("cv_8", "CV4", "いやああっ！", "No...!", "[screaming]")

BRIEF = OrderedDict()


def B(id_, ja, en, tags="[cold] [curt] [stern]", say=None):
    d = {"id": id_, "speaker": "HQ", "tags": tags, "ja": ja, "en": en}
    if say:
        d["say"] = say
    BRIEF[id_] = d


B("rf_b_open", "小隊各機。避難支援だ。町が一つ、まだ空になっていない。BETAが着く前に空にする。お前たちはその時間を稼ぐ。", "Flight. An evacuation. There's a town that isn't empty yet. It will be empty before the BETA get there. You buy the time.", say="小隊各機。避難支援だ。町が一つ、まだからになっていない。BETAが着く前にからにする。お前たちはその時間を稼ぐ。")
B("rf_b_pad", "飛行場から出る。町まで遠い。推進剤は着いてからのために取っておけ。", "You go from the airfield. It's a long way to the town. Save your propellant for when you're there.")
B("rf_b_farp", "前進補給点から出る。近い。満タンで町に着ける。", "You go from the forward point. It's close. You'll reach the town with full tanks.")
B("rf_b_station", "お前たちは既に町の上空にいる。燃料は減っている。BETAはもう動き出した。", "You're already over the town. Your tanks aren't full. The BETA are already moving.")
B("rf_b_town_large", "大きな町だ。まだ千八百人が残っている。バスと陸軍のトラックが広場で積んでいる。", "A big town. Eighteen hundred people still in it. Buses and army trucks are loading in the square.", say="大きな町だ。まだ、せんはっぴゃくにんが残っている。バスと陸軍のトラックが広場で積んでいる。")
B("rf_b_town_small", "小さな町だ。残りは千人ほど。車列は広場から出る。", "A small town. About a thousand left. The convoys leave from the square.", say="小さな町だ。残りは、せんにんほど。車列は広場から出る。")
B("rf_b_town_port", "港町だ。二千四百人。道路は使えない。全員、岸壁から船で出す。一隻ずつ、だ。BETAは陸から来る。岸壁へ下りる道を守れ。", "A port. Two thousand four hundred. The road's no good. Every one of them goes out by ship from the quay, one ship at a time. The BETA come overland. Hold the streets down to the quay.", say="みなとまちだ。にせんよんひゃくにん。道路は使えない。全員、がんぺきから船で出す。いっせきずつ、だ。BETAは陸から来る。がんぺきへ下りる道を守れ。")
B("rf_b_one", "BETAは一方向から来る。波状で、そのあとは止まらない。突撃級は道路を狙う。", "The BETA come from one direction. In waves, then without stopping. The Destroyer-class will go for the road.")
B("rf_b_two", "二方向から来る。お前たちは四機だ。全部は守れん。どこを守るか、自分で決めろ。", "They come from two directions. You are four machines. You can't hold everything. Decide what you hold.")
B("rf_b_both", "町の外れに機甲中隊が一個。後方に砲兵が一個中隊。使え。", "An armoured company on the outskirts. A battery behind the line. Use them.", say="町の外れに、きこうちゅうたいが一個。後方に砲兵が一個中隊。使え。")
B("rf_b_army", "町の外れに機甲中隊が一個。砲兵はない。", "An armoured company on the outskirts. No artillery.", say="町の外れに、きこうちゅうたいが一個。砲兵はない。")
B("rf_b_guns", "地上部隊はいない。後方の砲兵が射撃任務を受ける。", "No troops on the ground. The battery behind the line will take fire missions.")
B("rf_b_none", "支援はない。陸軍は南へ下がった。町にあるのはお前たちだけだ。", "No support. The army has pulled south. All the town has is you.", say="しえんはない。陸軍は南へ下がった。町にあるのはお前たちだけだ。")
B("rf_b_last", "最後の車列が残りを全員乗せる。それを防衛線まで連れて行け。", "The last convoy takes everyone left. You take it to the line.")
B("rf_b_ships", "最後は船だ。出港まで岸壁を守れ。乗れなかった者は…乗れなかった者だ。", "At the end, the ships. Hold the quay until they sail. Whoever doesn't get aboard... doesn't.", say="最後は船だ。しゅっこうまで、がんぺきを守れ。乗れなかった者は…乗れなかった者だ。")
B("rf_b_fallback", "時間が来たら下がる。その時に町に残っている者は、残る。", "When the time comes, you fall back. Whoever is still in the town then stays.")
B("rf_b_fuel", "推進剤は一本。補給はない。ビンゴで呼び戻されたら、町を見捨てることになる。それを忘れるな。", "One tank. No resupply. If you're recalled at bingo, you leave the town to them. Don't forget that.", say="すいしんざいは一本。補給はない。ビンゴで呼び戻されたら、町を見捨てることになる。それを忘れるな。")
B("rf_b_close", "以上だ。行け。…一人でも多く、だ。", "That's all. Go. ...As many as you can.")
# The new strains (every sortie type, briefed when the roll has one: scripts/sortie_gen.gd STRAINS).
B("sx_b_heavy", "重光線級の反応が報告されている。位置は不確かだ。奴は高度を上げた機体を遠くから焼く。低く飛べ。機会があれば、潰せ。",
  "A heavy laser signature has been reported. The position isn't certain. It burns anything that climbs, from a long way off. Stay low. If you get the chance, kill it.",
  say="じゅうこうせんきゅうの反応が報告されている。位置は不確かだ。奴は高度を上げた機体を遠くから焼く。低く飛べ。機会があれば、潰せ。")
B("sx_b_heavy_ships", "重光線級の反応がある。船を狙われたら、一隻まるごと沈む。見つけ次第、最優先で潰せ。",
  "There's a heavy laser signature. If it gets a ship in its sights, the whole ship goes down. When you find it, it's your first priority.",
  say="じゅうこうせんきゅうの反応がある。船を狙われたら、いっせき、まるごと沈む。見つけ次第、最優先で潰せ。")
B("sx_b_fort", "要塞級の目撃情報がある。全長六十メートル超、近づけば触手で串刺しだ。脚の関節を狙え。戦うか避けるかは、お前たちが決めろ。",
  "There's a Fort-class sighting. Over sixty metres of it; get close and the stinger runs you through. Go for the knee joints. Whether you fight it or go round it is your call.",
  say="ようさいきゅうの目撃情報がある。全長ろくじゅうメートル超、近づけば、しょくしゅで串刺しだ。脚の関節を狙え。戦うか避けるかは、お前たちが決めろ。")

# The generated pilots' stand-ins for the wing's lines (data/pilot_pool.json "map").
MAP = {
    "st_rf_01_launch": {"cat": "intro_lead"}, "st_rf_01_town": {"cat": "in_sight"}, "st_rf_01_posts": {"cat": "sl_hold", "alt": "engage"},
    "st_rf_01_weapons": {"cat": "engage"}, "st_rf_01_split": {"cat": "onme", "alt": "engage"}, "st_rf_01_reload": {"cat": "lull"},
    "st_rf_01_breakdown": {"cat": "sl_hold", "alt": "engage"}, "st_rf_01_detour": {"cat": "proceed"}, "st_rf_01_lasers": {"cat": "warning"},
    "st_rf_01_lasers_done": {"cat": "relief"}, "st_rf_01_trapped": {"cat": "onme"}, "st_rf_01_grapplers": {"cat": "grappler"},
    "st_rf_01_last": {"cat": "sl_hold", "alt": "engage"}, "st_rf_01_escort": {"cat": "onme"}, "st_rf_01_quay": {"cat": "sl_hold", "alt": "engage"},
    "st_rf_01_rtb": {"cat": "home"}, "st_rf_01_through": {"cat": "relief"}, "st_rf_01_lost": {"cat": "loss"}, "st_rf_01_bus": {"cat": "shock"},
    "st_rf_01_breaking": {"cat": "onme"}, "st_rf_01_ahead": {"cat": "onme"}, "st_rf_01_pullback": {"cat": "sl_recall", "alt": "loss"},
    "st_rf_02_transit": {"cat": "in_sight"}, "st_rf_02_quiet": {"cat": "quiet"}, "st_rf_02_north": {"cat": "contact"}, "st_rf_02_east": {"cat": "contact"},
    "st_rf_02_south": {"cat": "contact"}, "st_rf_02_west": {"cat": "contact"}, "st_rf_02_charge": {"cat": "destroyers"}, "st_rf_02_bridge": {"cat": "destroyers"},
    "st_rf_02_bus": {"cat": "shock"}, "st_rf_02_truck": {"cat": "ammo"}, "st_rf_02_home": {"cat": "home"}, "st_rf_02_sorry": {"cat": "loss"},
    "st_rf_03_transit": {"cat": "gripe"}, "st_rf_03_crowd": {"cat": "in_sight"}, "st_rf_03_north": {"cat": "contact"}, "st_rf_03_east": {"cat": "contact"},
    "st_rf_03_south": {"cat": "contact"}, "st_rf_03_west": {"cat": "contact"}, "st_rf_03_sea": {"cat": "shock"}, "st_rf_03_lull": {"cat": "quiet"},
    "st_rf_03_pinned": {"cat": "gripe"}, "st_rf_03_horn": {"cat": "relief"}, "st_rf_03_leaving": {"cat": "protest"}, "st_rf_03_abort": {"cat": "protest"},
    "st_rf_03_bus": {"cat": "shock"}, "st_rf_03_burning": {"cat": "protest", "alt": "loss"}, "st_rf_02_ambush": {"cat": "contact"}, "st_rf_03_behind": {"cat": "warning"},
    # (the second element's lines)
    "st_rf_01_lull": {"cat": "lull"}, "st_rf_01_dd": {"cat": "onme", "alt": "engage"}, "st_rf_02_relief": {"cat": "relief"}, "st_rf_03_dd_town": {"cat": "shock"},
    "st_sx_01_hl": {"cat": "warning"}, "st_sx_01_fort": {"cat": "warning"},
    "st_rf_01_pair_road": {"cat": "engage", "alt": "sl_hold"}, "st_rf_01_pair_square": {"cat": "engage", "alt": "sl_hold"}, "st_rf_01_pair_town": {"cat": "sl_hold", "alt": "engage"}, "st_rf_01_pair_quay": {"cat": "engage", "alt": "sl_hold"}, "st_rf_02_on_it": {"cat": "n_wing", "target": "slot:3", "alt": "ack"}, "st_rf_02_rejoin": {"cat": "ack"},
}


def _load(path):
    with open(path, encoding="utf-8") as f:
        raw = f.read()
    return raw, json.loads(raw, object_pairs_hook=OrderedDict)


def _dump(path, d, nl, indent=1):
    txt = json.dumps(d, ensure_ascii=False, indent=indent) + "\n"
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(txt.replace("\n", nl))


def main():
    out = OrderedDict()
    out["_doc"] = ("REFUGEE EXTRACTION's lines (docs/sortie_modules.md; written by tools/sortie/gen_refugee_lines.py: edit that and re-run it). "
                   "st_rf_*: the radio (st_ prefix: the story's priority and crisis rules). Speakers: CP, the flight (01 / 02 / 03, or their generated "
                   "pilots' stand-ins: data/pilot_pool.json map), EV the town's evacuation control, AO the armour on the outskirts, DR a convoy's driver, "
                   "FD the artillery. cv_*: the civilians in the crowd, faint under the radio (scripts/army_net.gd via tools/voice/armynet.py into "
                   "audio/army_net/). Record: node tools/voice/lines.mjs --prefix st_rf_ (STABILITY 0.5, screams 0).")
    out["lines"] = LINES
    _dump(os.path.join(ROOT, "data", "radio_lines_refugee.json"), out, "\n")
    # The speakers (radio_lines.json): in place, nothing else touched.
    p = os.path.join(ROOT, "data", "radio_lines.json")
    raw, d = _load(p)
    nl = "\r\n" if "\r\n" in raw else "\n"
    for k, v in SPEAKERS.items():
        d["speakers"][k] = v
    _dump(p, d, nl, 2)
    # Kuze's briefing.
    p = os.path.join(ROOT, "data", "briefing_lines.json")
    raw, d = _load(p)
    nl = "\r\n" if "\r\n" in raw else "\n"
    have = {l["id"]: i for i, l in enumerate(d["lines"])}
    for k, v in BRIEF.items():
        if k in have:
            continue  # (tools/sortie/briefing_1023.py owns the existing pieces since 2026-10-23: never overwritten here)
        else:
            d["lines"].append(v)
    _dump(p, d, nl, 2)
    # The generated pilots.
    p = os.path.join(ROOT, "data", "pilot_pool.json")
    raw, d = _load(p)
    nl = "\r\n" if "\r\n" in raw else "\n"
    for k, v in MAP.items():
        d["map"][k] = v
    _dump(p, d, nl)
    print("wrote %d lines, %d briefing lines, %d speakers, %d pilot stand-ins" % (len(LINES), len(BRIEF), len(SPEAKERS), len(MAP)))


if __name__ == "__main__":
    main()
