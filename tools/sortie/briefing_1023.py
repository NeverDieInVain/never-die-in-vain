#!/usr/bin/env python3
"""The 2026-10-23 briefing rewrite (docs/briefing_rewrite_1023.md, docs/dialogue_style.md).

The Developer: "script writing often ends up weirdly clipped, notable in the briefing sessions: 'Taka
Flight. A laser hunt. Two groups. No refills. Your job.' - it's very unnatural and non-human sounding."
The modular sortie briefings (Col. Kuze's LASERJAGD / REFUGEE EXTRACTION / SEARCH AND DESTROY pieces,
Capt. Kurenai's THE CAPTAIN'S WING pieces) were written as strings of three-word sentences, Japanese and
English alike. This file is now their source: every piece rewritten as full sentences that join with
connective words, and a second (openers and closes: a third) take of each, so a repeat sortie doesn't
sound canned (scripts/sortie_gen.gd picks one per step from the roll's seed: <id>, <id>_v2, <id>_v3).

  python tools/sortie/briefing_1023.py            # writes data/briefing_lines.json + the EN-only fixes
  python tools/sortie/briefing_1023.py --list     # prints the pieces (id | ja | en), for a GPT pass

Voice: recorded as one-take sessions (tools/voice/onetake.mjs <name>=<ids>), split per piece, QC'd per
piece (onetake_pieceqc.mjs / clip_qc.mjs). Japanese is what's said, English the subtitle; both must say
the same thing. 1998, before Kyoto; never "nest" (a Laser-class group / wave, a Hive).

The older generators (gen_laserjagd_briefing.py, gen_snd_lines.py, gen_refugee_lines.py,
gen_captain_lines.py) still hold their pieces' old text for their radio lines' sake: they're out of step
with the data already (not idempotent), so don't re-run them over this file's pieces; edit here instead.
"""
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# Kuze: formal, cold, grave; never raises his voice. "[curt]" made the reads choppy: measured instead.
K = "[cold] [measured] [stern]"
KG = "[cold] [measured] [grim]"
KU = "[cold] [stern] [urgent]"
KD = "[cold] [measured] [dismissive]"
# Kurenai (THE CAPTAIN'S WING): measured, dry, protective.
R = "[calm] [professional] [warm]"

# The board's FLIGHT CALLSIGNs (data/player_callsigns / radio_callsigns wings): id suffix, Japanese, English.
FLIGHTS = [("", "タカ", "Taka"), ("zero", "ゼロ", "Zero"), ("hayate", "ハヤテ", "Hayate"), ("shiden", "シデン", "Shiden"),
           ("shigure", "シグレ", "Shigure"), ("oboro", "オボロ", "Oboro"), ("homura", "ホムラ", "Homura"), ("tsurugi", "ツルギ", "Tsurugi"),
           ("mozu", "モズ", "Mozu"), ("fukuro", "フクロウ", "Fukuro"), ("viper", "バイパー", "Viper"), ("wraith", "レイス", "Wraith"),
           ("banshee", "バンシー", "Banshee"), ("halberd", "ハルバード", "Halberd")]

# (id, speaker, tags, ja, en). "{FJ}" / "{F}" in an opener: the flight's name (one take per flight).
P = []


def p(id_, sp, tags, ja, en):
    P.append((id_, sp, tags, ja, en))


# ------------------------------------------------------------------ LASERJAGD (Col. Kuze)
p("sj_b_open", "HQ", K, "{FJ}小隊、お前たちにレーザーヤークトを命じる。目標は北にいるレーザー級の群れだ。お前たちで潰せ。",
  "{F} Flight, your orders are a Laserjagd against the Laser-class wave to the north, and it's yours to destroy.")
p("sj_b_open_v2", "HQ", K, "{FJ}小隊、司令部からレーザーヤークトの命令が出た。北でレーザー級の群れが動いている。お前たちが入って、それを潰してこい。",
  "{F} Flight, command has ordered a Laserjagd. There's a Laser-class wave on the move in the north, and you are going in to destroy it.")
p("sj_b_open_v3", "HQ", K, "注目しろ、{FJ}小隊。北のレーザー級の群れが生きている限り、我々は空に何も上げられん。だからレーザーヤークトを行う。お前たちで潰せ。",
  "Eyes front, {F} Flight. Nothing of ours can fly while that Laser-class wave to the north is still alive, so you're going on a Laserjagd to destroy it.")
p("sj_b_sat", "HQ", K, "手順は通常通りだ。進出中に衛星が奴らの位置を特定するので、正確な座標は飛行中に送る。",
  "Standard procedure applies: the satellite fixes their position while you're on the way in, and the exact coordinates will reach you in flight.")
p("sj_b_sat_v2", "HQ", K, "正確な位置は、まだ掴めていない。進出中に衛星が上空を通過するから、座標が出たら飛行中に送る。",
  "We don't have them pinned down yet. A satellite will pass overhead while you're in transit, and we'll send you the exact coordinates as soon as it has them.")
p("sj_b_pad", "HQ", K, "発進は前進飛行場からだ。前線まで十三キロ、NOEで飛ぶことになる。着く前に推進剤を使い果たすようなことはするな。",
  "You launch from the forward airfield, which leaves thirteen kilometres of NOE to the line, so don't burn your propellant before you even get there.")
p("sj_b_pad_v2", "HQ", K, "出撃は前進飛行場からだ。前線までの十三キロを、地を這って飛ぶことになる。推進剤は、線の向こうで一滴残らず要るぞ。",
  "You'll go from the forward airfield, so that's thirteen kilometres on the deck before you reach the line, and you'll need every drop of propellant on the far side of it.")
p("sj_b_pad_g", "HQ", K, "発進は後方の飛行場からだ。前線までは長い距離をNOEで飛ぶことになる。着く前に推進剤を使い果たすようなことはするな。",
  "You launch from the airfield in the rear, so it's a long NOE run to the line. Don't burn your propellant before you even get there.")
p("sj_b_pad_g_v2", "HQ", K, "出撃は後方の飛行場からだ。前線までの長い距離を、地を這って飛ぶことになる。推進剤は、線の向こうで一滴残らず要るぞ。",
  "You'll go from the airfield in the rear, so it's a long run on the deck before you reach the line, and you'll need every drop of propellant on the far side of it.")
p("sj_b_post", "HQ", K, "出撃は西の稜線、五一二高地の補給所からだ。距離は短いが、あの稜線はレーザー級から見えている。発進したら、すぐに谷へ降りろ。",
  "You go from the Hill 512 post on the western ridge. It's a short run, but the Laser-class can see that ridge, so get down into the valley the moment you're off the pad.")
p("sj_b_post_v2", "HQ", K, "五一二高地、西の稜線の補給所から出てもらう。距離は短くなるが、あの稜線はレーザー級の視界に入っている。すぐに谷へ降りろ。",
  "You'll launch from the Hill 512 post up on the western ridge. It's a shorter run, but the ridge is in the Laser-class's line of sight, so drop into the valley straight away.")
p("sj_b_post_g", "HQ", K, "出撃は高地の補給所からだ。距離は短いが、あの高さはレーザー級から見えている。発進したら、すぐに低く降りろ。",
  "You go from the hilltop resupply post. It's a short run, but the Laser-class can see that high ground, so get low the moment you're off the pad.")
p("sj_b_post_g_v2", "HQ", K, "高地の補給所から出てもらう。距離は短くなるが、あそこはレーザー級の視界に入っている。すぐに低く降りろ。",
  "You'll launch from the resupply post up on the high ground. It's a shorter run, but it's in the Laser-class's line of sight, so get down low straight away.")
p("sj_b_farp", "HQ", K, "出撃は上山の前進補給点からだ。前線は目と鼻の先だから、満タンのまま線を越えられる。",
  "You go from the forward point at Kamiyama. The line is right on top of it, so you'll cross with full tanks.")
p("sj_b_farp_v2", "HQ", K, "上山の前進補給点から出てもらう。前線に近いから、線を越える時もタンクは満タンのはずだ。それを無駄にするな。",
  "You'll launch from the Kamiyama forward point, close enough to the line that your tanks will still be full when you cross it. Don't waste that.")
p("sj_b_farp_g", "HQ", K, "出撃は前進補給点からだ。前線は目と鼻の先だから、満タンのまま線を越えられる。",
  "You go from the forward point. The line is right on top of it, so you'll cross with full tanks.")
p("sj_b_farp_g_v2", "HQ", K, "前進補給点から出てもらう。前線に近いから、線を越える時もタンクは満タンのはずだ。それを無駄にするな。",
  "You'll launch from the forward point, close enough to the line that your tanks will still be full when you cross it. Don't waste that.")
p("sj_b_quiet", "HQ", K, "中村防衛線は今のところ静かだが、地震計は動きを拾っていて、陸軍は来るものを待ち構えている。お前たちはその頭上を越えて、止まらずに行け。",
  "The Nakamura Line is quiet for now, but the seismic sensors are picking up movement and the army is waiting for what's coming. You go over their heads, and you don't stop.")
p("sj_b_quiet_v2", "HQ", K, "中村防衛線は、今はまだ静かだ。だが地震計を見る限り、長くは続かん。陸軍は塹壕で待ち構えている。お前たちは上を越えて、そのまま進め。",
  "It's quiet on the Nakamura Line for the moment, but the seismic readings say that won't last, and the army is dug in waiting for it. You fly over them and you keep going.")
p("sj_b_quiet_g", "HQ", K, "前線は今のところ静かだが、地震計は動きを拾っていて、陸軍は来るものを待ち構えている。お前たちはその頭上を越えて、止まらずに行け。",
  "The line is quiet for now, but the seismic sensors are picking up movement and the army is waiting for what's coming. You go over their heads, and you don't stop.")
p("sj_b_quiet_g_v2", "HQ", K, "前線は、今はまだ静かだ。だが地震計を見る限り、長くは続かん。陸軍は塹壕で待ち構えている。お前たちは上を越えて、そのまま進め。",
  "It's quiet on the line for the moment, but the seismic readings say that won't last, and the army is dug in waiting for it. You fly over them and you keep going.")
p("sj_b_engaged", "HQ", KU, "中村防衛線は今まさに交戦中で、BETAは鉄条網の前まで来ている。その上をまっすぐ越えて行け。陸軍の戦いは、陸軍に任せろ。",
  "The Nakamura Line is under attack as we speak, and the BETA are already at the wire. Go straight over the top of it, and leave the army's fight to the army.")
p("sj_b_engaged_v2", "HQ", KU, "中村防衛線は現在攻撃を受けていて、BETAは鉄条網に取りついている。その戦いには加わらず、上を越えて行け。レーザー級は、お前たちを待ってはくれん。",
  "The Nakamura Line is being hit right now, with the BETA up against the wire. You fly over that fight without joining it, because the Laser-class won't wait for you.")
p("sj_b_engaged_g", "HQ", KU, "前線は今まさに交戦中で、BETAは鉄条網の前まで来ている。その上をまっすぐ越えて行け。陸軍の戦いは、陸軍に任せろ。",
  "The line is under attack as we speak, and the BETA are already at the wire. Go straight over the top of it, and leave the army's fight to the army.")
p("sj_b_engaged_g_v2", "HQ", KU, "前線は現在攻撃を受けていて、BETAは鉄条網に取りついている。その戦いには加わらず、上を越えて行け。レーザー級は、お前たちを待ってはくれん。",
  "The line is being hit right now, with the BETA up against the wire. You fly over that fight without joining it, because the Laser-class won't wait for you.")
p("sj_b_push1", "HQ", K, "線の向こうはBETAの土地だ。前衛の群れが一つ道を塞いでいるが、まっすぐ突き抜けろ。足を止めて戦うな。",
  "Past the line, it's their country. There's one advance wave in your way: punch straight through it, and don't stop to fight.")
p("sj_b_push1_v2", "HQ", K, "線を越えたら、そこはBETAの土地だ。レーザー級までの間に、前衛の群れが一つある。回り込まずに突き抜けろ。止まって戦うな。",
  "Once you're over the line, you're in their country, with one advance wave between you and the Laser-class. Go through it, not around it, and don't stop to fight.")
p("sj_b_push2", "HQ", K, "線の向こうはBETAの土地だ。前衛の群れが二つ道を塞いでいる。両方とも突き抜けて、弾はレーザー級のために取っておけ。",
  "Past the line, it's their country. Two advance waves stand in your way, so punch through them both and save your rounds for the Laser-class.")
p("sj_b_push2_v2", "HQ", K, "線を越えたら、レーザー級までの間に前衛の群れが二つある。まっすぐ突き抜けろ。そこで使った弾は、最後には残らんからな。",
  "Once you're over the line, there are two advance waves between you and the Laser-class. Go straight through them, because every round you spend there is one you won't have at the end.")
p("sj_b_push3", "HQ", KG, "経路上には前衛の群れが三つあって、楽な道はない。突き抜けて、止まるな。止まった機体は、置いていく。",
  "There are three advance waves on your route, and there's no easy way past them. Punch through and keep moving, because any machine that stops gets left behind.")
p("sj_b_push3_v2", "HQ", KG, "レーザー級が見える前に、前衛の群れを三つ抜けることになる。どれにも足を止めるな。あそこで止まった機体は、置いていくしかない。",
  "You'll have three advance waves to get through before you even see the Laser-class. Don't stop for any of them: a machine that stops out there is a machine we leave behind.")
p("sj_b_noguns", "HQ", KG, "今回は砲兵の支援はない。軍団の砲は別の区域に回されたから、お前たちだけで行くことになる。",
  "There's no artillery for you this time. The corps guns have been sent to another sector, so you go in alone.")
p("sj_b_noguns_v2", "HQ", KG, "砲兵は当てにするな。軍団は砲を別の区域に回した。つまり、行くのはお前たちだけだ。",
  "Don't expect any artillery. The corps has moved its guns to another sector, which means you're going in alone.")
p("sj_b_guns", "HQ", K, "軍団砲兵がレーザー級の群れに射撃する。砲弾の大半は撃ち落とされるだろうが、撃った直後の奴らには再充填が要る。その隙に入れ。",
  "Corps artillery will fire on the Laser-class wave. Most of the shells will be burned out of the sky, but after they fire, the Laser-class have to recharge, and that's when you go in.")
p("sj_b_guns_v2", "HQ", K, "軍団の砲が、お前たちのために撃つ。砲弾が届くとは思うな、大半はレーザー級に焼かれる。だが撃てば、奴らは再充填が要る。お前たちはその隙に入るんだ。",
  "The corps guns will fire for you. Don't expect the shells to land, because the Laser-class will burn most of them down, but every shot forces them to recharge, and that's when you go in.")
p("sj_b_al", "HQ", K, "砲はまずAL弾で奴らの目を潰し、続いて榴弾を撃ち込む。雲の下では照射限界が上がるが、長くは持たん。",
  "The guns fire AL rounds first to blind them, then follow up with high explosive. The ceiling rises under that cloud, but it won't last long.")
p("sj_b_al_v2", "HQ", K, "榴弾の前に、AL弾を撃ち込む。重金属雲が奴らの目を潰し、漂っている間は照射限界が上がる。すぐに薄れるから、手早く使え。",
  "You'll get AL rounds ahead of the high explosive. The heavy-metal cloud blinds them and lifts the ceiling while it hangs there, so use it quickly, because it thins out fast.")
p("sj_b_noal", "HQ", KD, "AL弾は使えん。下は県の農地で、重金属を撒く許可は誰も出さない。…だから、榴弾だけだ。",
  "There won't be any AL rounds. That's the prefecture's farmland down there, and nobody will sign off on spreading heavy metals over it. ...So it's high explosive only.")
p("sj_b_noal_v2", "HQ", KD, "AL弾の使用は却下された。県が、農地に重金属を撒くことを認めない。…だから砲は、榴弾だけで撃つ。",
  "The use of AL rounds was denied. The prefecture won't allow heavy metals to be spread over its farmland, ...so the guns will fire high explosive and nothing else.")
p("sj_b_kill", "HQ", K, "群れに着いたら跳躍モードで入り、レーザー級を一体残らず潰せ。一体でも残れば、空は閉じたままだ。",
  "When you reach the wave, switch to jump mode and kill every Laser-class you find. Leave even one alive, and the sky stays shut.")
p("sj_b_kill_v2", "HQ", K, "奴らに着いたら跳躍モードで突入し、レーザー級が全て死ぬまで出てくるな。一体でも生き残れば、空は誰にも開かん。",
  "When you reach them, switch to jump mode, go in, and don't come out until every Laser-class is dead, because a single survivor keeps the sky closed to everyone.")
p("sj_b_bomb", "HQ", K, "レーザー級を潰したら、爆撃機が来る。その前に安全線の南まで下がれ。遅れた者は、爆弾の下だ。",
  "Once the Laser-class are dead, the bombers come in. Get south of the safe line before they do, because anyone who's late ends up under the bombs.")
p("sj_b_bomb_v2", "HQ", K, "レーザー級を潰せば、爆撃機が続いて来る。その時には、安全線の南にいろ。間に合わん者のために、爆撃を待つことはない。",
  "Kill the Laser-class, and the bombers will follow. When they do, you need to be south of the safe line, because nobody will hold the strike for a pilot who isn't clear in time.")
p("sj_b_hold", "HQ", KG, "今回は爆撃機は出ない。レーザー級を潰したら防衛線まで戻り、交代が来るまで陣地を守れ。",
  "There are no bombers this time. When the Laser-class are dead, fall back to the line and hold a position there until you're relieved.")
p("sj_b_fuel", "HQ", K, "補給はない。推進剤も弾も一回分だけだ。それが尽きたら撤退だが、その判断は編隊長がする。",
  "There's no resupply: you have one tank of propellant and one load of ammunition. When that runs out, you withdraw, and your flight leader makes that call.")
p("sj_b_fuel_v2", "HQ", K, "推進剤も弾も一回分で、後から届くものは何もない。尽きたら撤退だ。ただし、それを決めるのは編隊長だ。",
  "You get one tank and one load, and nothing comes up behind you. When you're dry, you pull out, but it's your flight leader who says when.")
p("sj_b_close", "HQ", K, "以上だ。機体に乗れ。", "That's all. Get to your machines.")
p("sj_b_close_v2", "HQ", K, "必要なことは、全て話した。行け。", "I've told you everything you need. Now go.")
p("sj_b_close_v3", "HQ", K, "以上だ。解散。言い訳をしに戻ってくるなよ。", "That's all. Dismissed, and don't come back here to make excuses.")
p("sj_b_resupply", "HQ", KG,
  "爆撃機は出ない。レーザー級を潰したら防衛線まで戻って守れ。交代は遅れると思え。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込むが、どちらも当てにするな。トラックは狙われるし、容器はレーザー級に焼かれる。それと、補給の間は止まっているということを忘れるな。",
  "There won't be any bombers. Once the Laser-class are dead, fall back to the line and hold it, and expect your relief to be late. A supply convoy will bring a reloading frame up behind you, and the guns will fire supply canisters onto your position, but don't count on either: the trucks will be hunted, and the Laser-class will burn the canisters. And remember that while you reload, you're standing still.")
p("sj_b_resupply_conv", "HQ", KG,
  "爆撃機は出ない。レーザー級を潰したら防衛線まで戻って守れ。交代は遅れると思え。砲がない以上、補給は後方から再装填架台を運んでくる輸送隊だけだが、当てにするな。トラックは狙われる。それと、補給の間は止まっているということを忘れるな。",
  "There won't be any bombers. Once the Laser-class are dead, fall back to the line and hold it, and expect your relief to be late. With the guns gone, your only supply is a convoy bringing a reloading frame up behind you, and you shouldn't count on it, because the trucks will be hunted. And remember that while you reload, you're standing still.")
p("sj_b_resupply_late", "HQ", KG,
  "爆撃機は遅れる。再武装に時間がかかっている。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込むが、どちらも当てにするな。トラックは狙われるし、容器はレーザー級に焼かれる。それと、補給の間は止まっているということを忘れるな。",
  "The bombers will be late, because they're re-arming and that takes time. Once the Laser-class are dead, fall back to the line and hold it until the bombers come. A supply convoy will bring a reloading frame up behind you, and the guns will fire supply canisters onto your position, but don't count on either: the trucks will be hunted, and the Laser-class will burn the canisters. And remember that while you reload, you're standing still.")
p("sj_b_resupply_conv_late", "HQ", KG,
  "爆撃機は遅れる。再武装に時間がかかっている。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。砲がない以上、補給は後方から再装填架台を運んでくる輸送隊だけだが、当てにするな。トラックは狙われる。それと、補給の間は止まっているということを忘れるな。",
  "The bombers will be late, because they're re-arming and that takes time. Once the Laser-class are dead, fall back to the line and hold it until the bombers come. With the guns gone, your only supply is a convoy bringing a reloading frame up behind you, and you shouldn't count on it, because the trucks will be hunted. And remember that while you reload, you're standing still.")
for cs, csj in (("shiden", "シデン"), ("oboro", "オボロ")):
    p("sj_b_ow_" + cs, "HQ", K, "お前たちだけではない。%s小隊が別の経路から同時に入り、独自に狩る。先にレーザー級を見つければそれでいいが、奴らが戻らなくても、仕事はお前たちのままだ。" % csj,
      "You won't be alone out there: %s Flight goes in at the same time, up another route, and they'll hunt on their own. If they find the Laser-class first, good, but if they don't come back, the job is still yours." % cs.capitalize())

# ------------------------------------------------------------------ REFUGEE EXTRACTION (Col. Kuze)
p("rf_b_open", "HQ", K, "全員、聞け。今回は避難支援だ。まだ空になっていない町が一つあるが、BETAが着く前に空にしなければならん。お前たちは、その時間を稼ぐ。",
  "Listen, all of you. This is an evacuation: there's a town that isn't empty yet, and it has to be cleared before the BETA get there. Your job is to buy them the time.")
p("rf_b_open_v2", "HQ", K, "まだ人が残っている町があって、BETAがそこへ向かっている。今回は避難支援だ。全員が逃げ出せるまで、お前たちが奴らを食い止める。",
  "There's a town that still has people in it, and the BETA are on their way there. This is an evacuation, and you're going to hold them off long enough for everyone to get out.")
p("rf_b_open_v3", "HQ", K, "今日の命令は避難支援だ。町の住民には、BETAが来る前に逃げる時間が要る。その時間を稼ぐのが、お前たちだ。",
  "Your orders today are to support an evacuation. The people in that town need time to get out before the BETA arrive, and you're the ones who are going to buy it for them.")
p("rf_b_pad", "HQ", K, "発進は飛行場からで、町までは遠い。推進剤は、着いてからのために取っておけ。",
  "You launch from the airfield, and it's a long way to the town, so save your propellant for when you get there.")
p("rf_b_pad_v2", "HQ", K, "出撃は飛行場からだ。町までは長い飛行になるが、推進剤が一番要るのは、上空に着いてからだぞ。",
  "You'll go from the airfield. It's a long flight out to the town, and the time you'll need your propellant most is once you're over it.")
p("rf_b_farp", "HQ", K, "出撃は前進補給点からだ。近いから、満タンのまま町に着ける。",
  "You go from the forward point. It's close, so you'll reach the town with full tanks.")
p("rf_b_farp_v2", "HQ", K, "前進補給点から出てもらう。町に近いから、着いた時もタンクは満タンのままだ。",
  "You'll launch from the forward point, which is close enough that your tanks will still be full when you reach the town.")
p("rf_b_station", "HQ", K, "お前たちは既に町の上空にいるが、燃料は減っていて、BETAはもう動き出している。",
  "You're already over the town, but your tanks aren't full, and the BETA are already moving.")
p("rf_b_station_v2", "HQ", K, "お前たちはもう町の上空で待機している。推進剤はすでに減っているし、BETAも動き出した。無駄にする時間はない。",
  "You're already on station over the town. You've burned some of your propellant getting there, and the BETA have started moving, so there's no time to waste.")
p("rf_b_town_large", "HQ", K, "大きな町で、まだ千八百人が残っている。広場では、バスと陸軍のトラックが人を乗せているところだ。",
  "It's a big town, with eighteen hundred people still in it, and buses and army trucks are loading them in the square.")
p("rf_b_town_large_v2", "HQ", K, "今回は大きな町だ。まだ千八百人が残っていて、広場でバスと陸軍のトラックに乗せている。",
  "This one's a large town. There are still eighteen hundred people there, and they're being loaded onto buses and army trucks in the square.")
p("rf_b_town_small", "HQ", K, "小さな町で、残っているのは千人ほどだ。車列は、広場から出る。",
  "It's a small town with about a thousand people left, and the convoys leave from the square.")
p("rf_b_town_small_v2", "HQ", K, "小さな町だ。まだ千人ほどが残っていて、広場から車列で出ていく。",
  "It's a small town. About a thousand people are still there, and they'll leave by convoy from the square.")
p("rf_b_town_port", "HQ", K, "港町で、残っているのは二千四百人だ。道路が使えないから、全員を岸壁から船で出す。一隻ずつだ。BETAは陸から来る。岸壁へ下りる道を、守り抜け。",
  "It's a port, with two thousand four hundred people, and the road is no good, so every one of them goes out by ship from the quay, one ship at a time. The BETA will come overland, so hold the streets down to the quay.")
p("rf_b_town_port_v2", "HQ", K, "今回は港町で、二千四百人が残っている。道路は使えないので、全員が岸壁から一隻ずつ船で出る。BETAは陸側から来る。岸壁までの道を、絶対に通すな。",
  "This one's a port town with two thousand four hundred people in it. The roads are cut, so they'll all leave by ship from the quay, one ship at a time, and the BETA will be coming at them overland, so don't let them through to the quay.")
p("rf_b_one", "HQ", K, "BETAは一方向から来る。初めは波状に押し寄せ、その後は途切れなくなる。突撃級は、道路を狙ってくるぞ。",
  "The BETA come from one direction, in waves at first and then without stopping, and the Destroyer-class will go for the road.")
p("rf_b_one_v2", "HQ", K, "奴らは一方向から来る。初めは何波かに分かれ、やがて途切れなく押し寄せる。突撃級は、道路を目指してくる。",
  "They'll come at you from one direction: a few waves to begin with, then a steady stream that doesn't stop, with the Destroyer-class making for the road.")
p("rf_b_two", "HQ", K, "奴らは二方向から来る。お前たちは四機しかいないから、全部は守れん。どこを守るかは、自分で決めろ。",
  "They're coming from two directions, and there are only four of you, so you can't hold everything. You'll have to decide what you hold.")
p("rf_b_two_v2", "HQ", K, "今回は、二方向から同時に来る。四機で全てを守ることはできん。何を守るか選べ。その代償も含めてだ。",
  "This time they're coming from two directions at once. Four machines can't cover all of it, so choose what you defend, and accept what that costs.")
p("rf_b_both", "HQ", K, "町の外れに機甲中隊が一個、後方には砲兵中隊が一個いる。使え。",
  "You'll have an armoured company on the outskirts and a battery behind the line, so use them.")
p("rf_b_both_v2", "HQ", K, "町の外れには機甲中隊が布陣していて、後方には砲兵中隊もいる。使うためにいるんだ、遠慮なく使え。",
  "There's an armoured company dug in on the outskirts and a battery of guns behind the line. They're there to be used, so use them.")
p("rf_b_army", "HQ", K, "町の外れに機甲中隊が一個いるが、砲兵はいない。",
  "There's an armoured company on the outskirts, but no artillery.")
p("rf_b_army_v2", "HQ", K, "町の外れの機甲中隊とは連携できるが、後ろに砲はない。",
  "You'll have an armoured company on the edge of town to work with, but there are no guns behind you.")
p("rf_b_guns", "HQ", K, "地上部隊はいないが、後方の砲兵が射撃任務を受けてくれる。",
  "There are no troops on the ground, but the battery behind the line will take your fire missions.")
p("rf_b_guns_v2", "HQ", K, "地上を守る部隊は、お前たちしかいない。ただし後方の砲兵が、要請すればどこへでも撃つ。",
  "Nobody's holding the ground except you, though the battery behind the line will fire wherever you call it in.")
p("rf_b_none", "HQ", KG, "支援はない。陸軍は南へ下がった。あの町にあるのは、お前たちだけだ。",
  "There's no support, because the army has pulled back south. All that town has is you.")
p("rf_b_none_v2", "HQ", KG, "助けを探すな、どこにもない。陸軍はもう南へ下がった。あの町とBETAの間にいるのは、お前たちだけだ。",
  "Don't look for help, because there isn't any. The army has already gone south, and you're the only thing standing between that town and the BETA.")
p("rf_b_last", "HQ", K, "最後の車列が、残りを全員乗せる。お前たちは、それを防衛線まで送り届けろ。",
  "The last convoy takes everyone who's left, and you escort it back to the line.")
p("rf_b_last_v2", "HQ", K, "最後の車列が残った者を全員乗せて出たら、お前たちも付いて行け。防衛線まで守り抜け。",
  "When the last convoy pulls out with everyone left aboard, you go with it and see it all the way back to the line.")
p("rf_b_ships", "HQ", KG, "最後は船だ。出港まで岸壁を守れ。乗れなかった者は…乗れなかった者だ。",
  "At the end, it comes down to the ships: hold the quay until they sail. Whoever doesn't get aboard... doesn't.")
p("rf_b_ships_v2", "HQ", KG, "最後の者たちは、船で出る。船が出るまで岸壁を守れ。出港の時に岸壁に残っている者は、そこに残ることになる。",
  "The last of them leave on the ships, and you hold the quay until those ships are out. Anyone still on the quay when they sail is staying there.")
p("rf_b_fallback", "HQ", KG, "時間が来たら下がれ。その時に町に残っている者は、そのまま残ることになる。",
  "When the time comes, you fall back, and whoever is still in the town then stays there.")
p("rf_b_fallback_v2", "HQ", KG, "これには期限がある。その時が来たら、町が空かどうかに関わらず下がれ。それまでに出られなかった者は、取り残される。",
  "There's a deadline on this. When it comes, you fall back whether the town is empty or not, and anyone who hasn't got out by then is left behind.")
p("rf_b_fuel", "HQ", K, "推進剤は一本で、補給はない。ビンゴで呼び戻されたら、町を見捨てることになる。それを忘れるな。",
  "You have one tank and there's no resupply. If you're recalled at bingo, you leave the town to them, so don't forget that.")
p("rf_b_fuel_v2", "HQ", K, "推進剤は一本きりで、それ以上はない。ビンゴが出たら帰投だ。それは、町をBETAに明け渡すということだ。そのつもりで飛べ。",
  "It's one tank of propellant and nothing more. If bingo is called, you come home, and that means leaving the town to the BETA, so fly with that in mind.")
p("rf_b_close", "HQ", K, "以上だ。行け。…一人でも多く、だ。", "That's all. Go. ...Save as many as you can.")
p("rf_b_close_v2", "HQ", K, "話は以上だ。行って、一人でも多く逃がしてこい。", "That's everything. Now go, and get as many of them out as you can.")

# ------------------------------------------------------------------ SEARCH AND DESTROY (Col. Kuze)
p("sd_b_open", "HQ", K, "状況を説明する。今朝、防衛線の一部が突破された。突破口は塞いだが、その前に、BETAの群れがいくつか後方へ浸透した。奴らは内陸へ向かっている。町へ、道路へ、我々の補給線へ。",
  "Listen. This morning the line was broken. The breach has been sealed, but before it was, several BETA groups got through into our rear, and they're moving inland: toward the towns, the roads, and our supply lines.")
p("sd_b_open_v2", "HQ", K, "今朝、BETAが防衛線の一部を突破した。突破口はもう塞いだが、その前にいくつかの群れが後方へ浸透し、町や道路、我々の補給線を目指して内陸へ向かっている。",
  "This morning the BETA broke through part of the line. We've closed the gap since, but several groups got into our rear before we did, and they're heading inland, toward the towns, the roads and our supply lines.")
p("sd_b_good", "HQ", K, "軍の観測所が奴らを捉えているから、報告は正確で、頻繁に入る。それでも奴らは歩き続ける。報告は、届いた瞬間から古くなっていく。",
  "The army's observation posts have eyes on them, so the reports will be accurate and frequent. Even so, they never stop walking, and every report starts going stale the moment it arrives.")
p("sd_b_good_v2", "HQ", K, "今回は目が利く。軍の観測所が奴らを追っていて、報告も頻繁だ。ただし、報告が示すのは奴らがいた場所で、今いる場所ではない。それを忘れるな。",
  "You'll have good eyes on this one: the army's observation posts are tracking them and reporting often. Just remember that a report tells you where they were, not where they are.")
p("sd_b_vague", "HQ", K, "観測所は奴らを見失った。頼りは震動センサーと時折の目撃報告だけだから、範囲は広く、正確ではない。区域を掃討して、自分の目で見つけろ。",
  "The observers have lost them, so all we have are seismic readings and the odd sighting. The search areas will be wide and imprecise, so sweep your sectors and find them with your own eyes.")
p("sd_b_vague_v2", "HQ", K, "奴らの行方は見失った。震動センサーと時折の目撃報告で大まかな範囲は出せるが、それ以上はない。区域を掃討して、自分たちで見つけ出せ。",
  "We've lost track of them. Between the seismic readings and the odd sighting we can give you a rough area, but no more than that, so you'll have to sweep it and find them yourselves.")
p("sd_b_poor", "HQ", KG, "後方の通信網は寸断されていて、入ってくるのは民間人の通報と煙だけだ。報告は遅く、粗い。…そして群れの一つについては、誰からも報告がない。",
  "Communications behind the line are cut to pieces, and all we're getting is civilians calling in and smoke on the horizon. The reports will be late and rough, ...and one of the groups hasn't been reported by anyone at all.")
p("sd_b_poor_v2", "HQ", KG, "後方の通信は、ずたずただ。頼れるのは民間人からの電話と立ち上る煙くらいだから、情報は遅くて粗い。…それに、誰も報告していない群れが一つある。",
  "Our communications in the rear are in pieces. All we have to go on are telephone calls from civilians and columns of smoke, so the reports will be late and rough. ...And there's one group nobody has reported at all.")
p("sd_b_few", "HQ", K, "浸透したのは二群で、どちらも中隊規模だ。", "Two groups got through, each of them about company strength.")
p("sd_b_few_v2", "HQ", K, "探すのは二群で、どちらも、およそ中隊規模だ。", "You're looking for two groups, both of them roughly company strength.")
p("sd_b_many", "HQ", K, "浸透したのは小規模な群れが三つか四つで、散らばっている。数が多い分、見つけるのに時間がかかるぞ。",
  "Three or four smaller groups got through, and they've spread out, so with that many to track down, finding them all will take time.")
p("sd_b_many_v2", "HQ", K, "今回は大きな群れではなく、小さな群れが三つか四つ、後方に散らばっている。全部見つけるには時間がかかるぞ。",
  "This time it isn't one or two big groups but three or four small ones, scattered across the rear, and finding them all will take time.")
p("sd_b_big", "HQ", K, "浸透したのは二群で、うち一つは大きく、要撃級を含んでいる。侮るな。",
  "Two groups got through, and one of them is big, with Grappler-class in it, so don't underestimate it.")
p("sd_b_big_v2", "HQ", K, "群れは二つだが、一つは大きく、要撃級を連れている。そいつは、甘く見るな。",
  "There are two groups, but one of them is large and has Grappler-class with it. Don't take that one lightly.")
p("sd_b_pad", "HQ", K, "発進は基地からだ。現場までは遠く、その間も奴らは歩き続ける。",
  "You launch from the base. It's a long way out to the search area, and they keep walking the whole time you're in the air.")
p("sd_b_pad_v2", "HQ", K, "基地から出るから、突破口までは遠い。そこへ向かう一分ごとに、奴らも一分歩くということだ。",
  "You'll go from the base, which puts you a long way from the breach, and every minute you spend getting there is a minute they spend walking.")
p("sd_b_farp", "HQ", K, "発進は、突破口に近い前進補給点からだ。上がった瞬間から、狩りが始まる。",
  "You launch from the FARP, close to the breach, so the hunt starts the moment you're up.")
p("sd_b_farp_v2", "HQ", K, "突破口のすぐそばの前進補給点から出る。移動の時間は、ほとんどない。上がったら、すぐに狩りだ。",
  "You'll go from the forward point right by the breach. There's hardly any transit: the hunt begins as soon as you're airborne.")
p("sd_b_post", "HQ", K, "発進は、突破口の側面にある前線補給所からだ。奴らが反対側から抜けていなければいいが。",
  "You launch from the forward post on the breach's flank. Let's hope they didn't come through on the far side.")
p("sd_b_post_v2", "HQ", K, "突破口の側面の前線補給所から出る。奴らがこちら側へ来ていれば早いが、反対側なら長い追跡になる。",
  "You'll go from the forward post out on the breach's flank. That's quick if they went your way, and a long chase if they went the other.")
p("sd_b_rules", "HQ", K, "群れは誰かが見つけるまで地図に載らないし、報告も手掛かりに過ぎない。奴らは歩き続けるからな。…編隊を分ければ早く探せるが、単機で群れと出くわせば死ぬ。その判断は任せる。",
  "A group isn't on the map until somebody sees it, and a report is only a lead, because they keep walking. ...You'll search faster if you split the flight, but a lone machine that runs into a group won't survive. That call is yours.")
p("sd_b_rules_v2", "HQ", K, "やり方を忘れるな。誰かが見るまで、地図には何も載らない。そして着く頃には、奴らはもう移動している。…分かれれば広く探せるが、群れを見つけた単機は、帰ってこない。決めるのは、お前たちだ。",
  "Remember how this works: nothing goes on the map until someone has seen it, and by the time you get there, it will have moved on. ...Splitting up covers more ground, but a lone machine that finds a group doesn't come back. You decide.")
p("sd_b_fuel", "HQ", K, "推進剤は一回分で補給はなく、弾薬も同じだ。撃ち尽くせば、残りは陸軍の仕事になる。",
  "You have one tank of propellant and no resupply, and the same goes for ammunition. Run dry, and whatever's left becomes the army's job.")
p("sd_b_fuel_v2", "HQ", K, "推進剤も弾も一回分で、後から届くものはない。尽きたら、そこまでだ。残りは陸軍が片付ける。",
  "It's one tank and one load, with nothing coming up behind you. When you're out, you're out, and the army deals with whatever's left.")
p("sd_b_close", "HQ", K, "奴らが町に着く前に、見つけ出して殺せ。以上だ。", "Find them and kill them before they reach the towns. That's all.")
p("sd_b_close_v2", "HQ", K, "奴らが町に着く前に、こちらが奴らに追いつけ。以上だ。", "Get to them before they get to the towns. That's all.")

# ------------------------------------------------------------------ THE CAPTAIN'S WING (Capt. Kurenai)
p("cw_b_open", None, "[confident] [crisp] [warm]", "はい、注目。防衛線が戦術機の支援を要請してきたわ。あなたたちだけを行かせるつもりはないから、今日は私も一緒に飛ぶ。",
  "Eyes front, everyone. The line has asked for TSF support, and I'm not sending you out there alone, so today I'm flying with you.")
p("cw_b_open_v2", None, "[confident] [crisp] [warm]", "さあ、聞いて。今日は陸軍が、防衛線に戦術機を求めてきたの。私も一緒に飛ぶから、最初から最後まで、あなたたちの隣にいるわ。",
  "Alright, listen up. The army's asked for TSF on the line today, and I'll be flying it with you, so you'll have me beside you from start to finish.")
p("cw_b_pad", None, R, "出撃は飛行場から。地を這っての長い移動になるから、推進剤には気をつけて。",
  "We launch from the airfield, and it's a long run on the deck, so mind your propellant.")
p("cw_b_pad_v2", None, R, "飛行場から出るから、地を這っての長い移動になるわ。着くまでは、推進剤を大事にしてね。",
  "We're going from the airfield, which means a long run on the deck, so go easy on your propellant until we're there.")
p("cw_b_farp", None, R, "出撃は前進補給点から。すぐ近くだから、防衛線の上でもタンクは満タンのままよ。",
  "We go from the forward refuelling point. It's close, so the tanks will still be full over the line.")
p("cw_b_farp_v2", None, R, "前進補給点から出るわ。近いから、防衛線の上でもタンクは満タンのはず。無駄にしないでね。",
  "We'll launch from the forward point, and it's close enough that we'll still have full tanks over the line. Let's not waste them.")
p("cw_b_patrol", None, R, "要請が来る頃には、私たちはもう防衛線を巡回中だから、推進剤は満タンじゃない。無駄にしないで。",
  "When the call comes, we'll already be patrolling the line, so the tanks won't be full. Don't waste what's left.")
p("cw_b_patrol_v2", None, R, "要請が来る頃には、もう巡回で飛んでいるから、推進剤は少し減っているはず。残りを、大事に使って。",
  "We'll already be up on patrol when the call comes in, so we'll have burned some propellant by then. Make the rest of it count.")
p("cw_b_charge", None, R, "震動計によると、突撃級が突撃に向けて集結していて、この区画を狙ってくるわ。塹壕には絶対に届かせない。いいわね？",
  "The seismic readings show a Destroyer-class charge forming up against this sector, and we are not letting it reach the trench. Understood?")
p("cw_b_charge_v2", None, R, "この区画の正面に、突撃級が集まっているの。震動計が、朝からずっと拾っているわ。私たちの仕事は、それを塹壕に届かせないこと。",
  "There's a Destroyer-class charge massing in front of this sector; the seismic sensors have been picking it up all morning. Our job is to make sure it never reaches the trench.")
p("cw_b_probe", None, R, "威力偵察が防衛線を叩いている。陸軍は持ちこたえるはずだけど、押し返す支援を許可されたわ。彼らの頭の上じゃなく、隣で戦う。",
  "A probe is hitting the line. The army should be able to hold it, but we're cleared to help push it back, and we fight beside them, not over their heads.")
p("cw_b_probe_v2", None, R, "今、BETAが防衛線を探りに来ているわ。陸軍だけでも持ちこたえられるはずだけど、押し返す手伝いを許可された。だから私たちは、彼らの隣に降りて一緒に戦うの。",
  "The BETA are probing the line right now. The army can probably hold on its own, but we've been cleared to help push them back, so we get down beside them and fight with them.")
p("cw_b_lasers", None, R, "BETA群の後方から、レーザー級が前進しているわ。高地を取られたら、防衛線は空を失う。だから小さなレーザーヤークトよ。低く、速く入って、一体残らず潰す。",
  "Laser-class are moving up behind the main BETA group, and if they reach the high ground, the line loses the sky. So it's a small Laserjagd: we go in low and fast, and kill every one of them.")
p("cw_b_lasers_v2", None, R, "群れの後ろから、レーザー級が高地へ向かっているの。そこを取られたら、防衛線は空を失う。だから先に捕まえるわ。低く、速く、一体も残さずに。",
  "There are Laser-class coming up behind the herd, heading for the high ground. If they get there, the line loses its sky, so we catch them first: low, fast, and none of them left standing.")
p("cw_b_rules", None, R, "今日のルールを言っておくわ。先頭は私。私の機体がひどくやられたら撤退を命じるから、その時は全員、私と一緒に帰る。反論は聞かないわよ。",
  "Here are today's rules: I lead, and if my machine is badly damaged, I'll order a withdrawal. When I do, every one of you comes home with me. No arguments.")
p("cw_b_rules_v2", None, R, "先頭は私。それと、議論の余地のないルールが一つ。私の機体がひどくやられたら撤退を命じるから、その時は全員、私と一緒に帰ること。",
  "I lead, and there's one rule that isn't up for debate: if my machine takes a bad hit, I'll order a withdrawal, and all of you come home with me.")
p("cw_b_fuel", None, R, "推進剤は一本ずつで、補給はなし。ビンゴは、小隊で一番少ない機体で判断するわ。",
  "We've each got one tank and there's no resupply, and bingo is called on whoever's lowest in the flight.")
p("cw_b_fuel_v2", None, R, "推進剤に気をつけて。補給はないし、小隊で一番少ない機体がビンゴになったら、全員で帰るわ。",
  "Watch your propellant: there's no resupply, and when the lowest tank in the flight hits bingo, we all go home.")
p("cw_b_close", None, "[warm] [confident] [soft]", "以上。私から離れないで。そうすれば、全員で帰れるわ。", "That's all. Stay close to me, and we all come home.")
p("cw_b_close_v2", None, "[warm] [confident] [soft]", "以上よ。私の隣を離れないで。そうすれば、みんなでこの部屋に戻ってこられる。",
  "That's everything. Stay on my wing, and we'll all be back in this room when it's over.")

# ------------------------------------------------------------------ STORY MISSION 2: THE MINAMIDA LINE (Capt. Kurenai, one take)
p("ml_b1", None, "[confident] [crisp]", "はい、注目。今日は南田防衛線の巡回よ。それと新人、今日からあなたも、私の小隊の一員だからね。",
  "Eyes front, everyone. Today we're walking the Minamida Line, and, rookie, as of today you're one of mine.")
p("ml_b2", None, "[serious] [calm]", "南田防衛線は、ナカムラが落ちてから陸軍が谷の出口に掘った、四キロの塹壕よ。そこを守っているのが、大庭少佐の第二大隊。",
  "The Minamida Line is a four-kilometre trench the army dug across the mouth of the valley after Nakamura fell, and Major Oba's 2nd Battalion holds it.")
p("ml_b3", None, "[serious] [focused]", "順番は西の錨点、道路、東の拠点で、最後は東の端の高台で待機するわ。奥村のレーザー級の群れは北に二十キロだから、線の上でも照射限界は百メートル前後しかない。低く飛びなさい。",
  "We go from the west anchor to the road, then the east strongpoint, and finish on overwatch on the high ground at the east end. The Okumura Laser-class group is twenty kilometres north, so even over the line the ceiling is only about a hundred metres. Fly low.")
p("ml_b4", None, "[stern] [firm]", "北で震動反応が出ているから、小規模な偵察の群れが来るかもしれない。でも、偵察を相手にするのは陸軍の仕事よ。私が言うまで、誰も手を出さないこと。",
  "Seismic sensors are picking up movement to the north, so expect a light probe. Probes are the army's job, though, and nobody engages until I say so.")
p("ml_b5", None, "[confident] [warm]", "以上。昼までには帰るわよ。行ってらっしゃい、私の大事なパイロットたち。", "That's all. We'll be home by lunch. Off you go, my precious pilots.")


# The readings eleven_v3 gets wrong (from the earlier takes' QC: gen_snd_lines READ / READ_B, the sj say
# fields), applied to "ja" to make "say".
READ = [("五一二高地", "ごひゃくじゅうに高地"), ("十三キロ", "じゅうさんキロ"), ("千八百人", "せんはっぴゃくにん"), ("二千四百人", "にせんよんひゃくにん"),
        ("千人", "せんにん"), ("推進剤", "すいしんざい"), ("稜線", "りょうせん"), ("上山", "かみやま"), ("中村防衛線", "なかむらぼうえいせん"),
        ("南田防衛線", "みなみだぼうえいせん"), ("地震計", "じしんけい"), ("鉄条網", "てつじょうもう"), ("前衛", "ぜんえい"), ("群れ", "むれ"),
        ("砲兵", "ほうへい"), ("射撃", "しゃげき"), ("再充填", "さいじゅうてん"), ("奴ら", "やつら"), ("AL弾", "エーエルだん"), ("榴弾", "りゅうだん"),
        ("照射限界", "しょうしゃげんかい"), ("跳躍", "ちょうやく"), ("爆撃機", "ばくげきき"), ("交代", "こうたい"), ("撤退", "てったい"),
        ("NOE", "エヌオーイー"), ("レーザー級", "レーザーきゅう"), ("突撃級", "とつげききゅう"), ("要撃級", "ようげききゅう"), ("補給輸送隊", "ほきゅうゆそうたい"),
        ("再装填架台", "さいそうてんかだい"), ("補給弾", "ほきゅうだん"), ("補給", "ほきゅう"), ("容器", "ようき"), ("再武装", "さいぶそう"),
        ("防衛線", "ぼうえいせん"), ("機甲中隊", "きこうちゅうたい"), ("岸壁", "がんぺき"), ("港町", "みなとまち"), ("一隻", "いっせき"), ("出港", "しゅっこう"),
        ("浸透", "しんとう"), ("突破口", "とっぱこう"), ("観測所", "かんそくじょ"), ("震動計", "しんどうけい"), ("震動", "しんどう"), ("掃討", "そうとう"),
        ("中隊規模", "ちゅうたいきぼ"), ("二群", "にぐん"), ("前進補給点", "ぜんしんほきゅうてん"), ("前線補給所", "ぜんせんほきゅうじょ"), ("単機", "たんき"),
        ("煙", "けむり"), ("戦術機", "せんじゅつき"), ("区画", "くかく"), ("塹壕", "ざんごう"), ("威力偵察", "いりょくていさつ"), ("偵察", "ていさつ"),
        ("小隊", "しょうたい"), ("経路", "けいろ"), ("独自", "どくじ"), ("錨点", "びょうてん"), ("奥村", "おくむら"), ("大庭", "おおば"), ("帰投", "きとう"),
        ("重金属雲", "じゅうきんぞくうん"), ("重金属", "じゅうきんぞく"), ("後方", "こうほう"),
        # 空 as "empty" (から), not the sky (そら, v3's default)
        ("空になって", "からになって"), ("空にしなければ", "からにしなければ"), ("空かどうか", "からかどうか"),
        ("のは、", "のわ、"),
        # (piece QC 2026-10-23, the first takes: 両方 read りくほう, 砲は なまは, 潰し つどし, 生きている いちている)
        ("両方", "りょうほう"), ("砲は", "ほうは"), ("潰し", "つぶし"), ("生きている", "いきている"),
        ("期限", "きげん"), ("低く降りろ", "ひくく降りろ"), ("北のレーザー", "きたのレーザー"), ("補給所", "ほきゅうじょ"), ("補給の間", "ほきゅうのあいだ"), ("狙われる", "ねらわれる")]
# The pieces whose Japanese the rewrite kept word for word: their old hand-fixed "say" stays.
HAND_SAY = {"rf_b_ships", "rf_b_close", "sd_b_open", "sd_b_close", "cw_b_probe", "cw_b_close", "ml_b5"}


def say_of(ja):
    s = ja
    for k, v in sorted(READ, key=lambda kv: -len(kv[0])):  # (longest first: 中村防衛線 before 防衛線)
        s = s.replace(k, v)
    return s if s != ja else None


def expand():
    """The pieces with the openers' flights spelled out: [(id, speaker, tags, ja, en)]."""
    out = []
    for id_, sp, tags, ja, en in P:
        if "{F" in ja or "{F" in en:
            for suf, fj, fe in FLIGHTS:
                if suf == "":
                    out.append((id_, sp, tags, ja.replace("{FJ}", fj), en.replace("{F}", fe)))
                else:
                    out.append((id_ + "_" + suf, sp, tags, ja.replace("{FJ}", fj), en.replace("{F}", fe)))
        else:
            out.append((id_, sp, tags, ja, en))
    return out


# English-only fixes (the Japanese reads naturally; the subtitle was telegraphic): file -> {id: en}.
EN_ONLY = {
    "data/radio_lines_sortie.json": {
        "st_sj_cp_launch_pad": "You're cleared to launch. It's thirteen kilometres to the line and NOE all the way, so don't waste your propellant.",
        "st_sj_cp_launch_pad_g": "You're cleared to launch. It's a long way to the line and NOE all the way, so don't waste your propellant.",
        "st_sj_cp_push": "There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving.",
        "st_sj_cp_sat_exact": "The satellite fix is in, and it's exact: three groups, twelve Laser-class. I'm sending you the coordinates now.",
        "st_sj_cp_sat_exact_8": "The satellite fix is in, and it's exact: two groups, eight Laser-class. I'm sending you the coordinates now.",
        "st_sj_cp_sat_vague": "The satellite's analysis is poor, so I'm sending you a search area. They're somewhere inside it: find them by eye.",
        "st_sj_cp_sat_late": "The second pass got an exact fix, and I'm sending it to you now. Sorry it's late.",
        "st_sj_cp_sat_none": "The satellite couldn't pick up the Laser-class, so their position is unknown. ...You'll have to find them yourselves.",
        "st_sj_cp_firemission": "Fire mission starting on the Laser-class wave, thirty seconds to splash. Hold short and stay low.",
        "st_sj_cp_firemission_al": "Fire mission starting: AL rounds first, then high explosive, thirty seconds to splash. Hold short.",
        "st_sj_cp_bombers": "The bombers are starting their run. Fall back south of the safe line, and don't get caught in the strike.",
        "st_sj_cp_relief_3": "A relief flight is on its way, three minutes out. Hold the line until they get there.",
        "st_sj_cp_relief_4": "A relief flight is on its way, four minutes out. Hold the line until they get there.",
        "st_sj_cp_relief_5": "A relief flight is on its way, five minutes out. Hold the line until they get there.",
        "st_sj_cp_relief_short": "The relief flight lost a machine on the way in, but the other three are still coming.",
        "st_sj_cp_relief_none": "There's no relief to send, because every flight is out. Hold on for as long as you can.",
        "st_sj_cp_ack_rtb": "Copy, withdrawal approved. Come on home.",
        "st_sj_cp_grade_victory": "Mission complete, with no losses. ...Well done.",
        "st_sj_cp_grade_victory_civ": "Mission complete, and all units are back. ...We couldn't save them all, but well done.",
        "st_sj_cp_grade_withdrawn": "The mission has failed, and your withdrawal is confirmed. ...There'll be another.",
        "st_sj_cp_grade_victory_bomb": "Mission complete. The Laser-class have been wiped out, the bombers finished off the rest, and there were no losses. ...Well done.",
        "st_sj_aa_cp_across": "The survivors are back across the line. ...Bring them in.",
    },
    "data/radio_lines.json": {
        "cp2": "There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving.",
        # Kurenai's simulator (the Japanese is already whole sentences; the subtitles were chopped)
        "ku_reset": "Machine lost, so I'm resetting it. There's no rush: try again.",
        "ku_r_noe_0_2": "NOE is Ctrl. Get right down, just off the ground.",
        "ku_r_rifle_1_1": "Shoot the targets with the left and right click, all of them.",
        "ku_look": "First, look around: the mouse turns you. The whole machine turns with you, so it lags a little.",
        "ku_r_cannon_1_2": "The targets are huge. You can hardly miss, can you? Fire.",
    },
    "data/radio_lines_prologue.json": {
        # Tachibana's first steps (PROLOGUE I / II): the same, subtitles only
        "p1_s1_four": "Four, Kirishima. Today's your first time in the seat, so don't rush: just do as I tell you.",
        "p1_s1_hop": "Press Space once, for a jump on the legs alone. Lightly!",
        "p1_s1_assist": "X is terrain assist: a low hover that follows the ground. Fly it out to the marker on the range.",
        "p1_s1_zoom": "Z is the optical zoom, and each press takes you closer. See the Soldier-class six hundred metres out? Shoot it.",
        "p1_s1_he2": "That's six rounds, Ogata, so count them. When you're done, press G again to go back to the 36.",
        "p2_s1_teams": "Here are the teams. Ogata, Kurosawa and Iwasaki, you're Team Ogata; Asakura, Morishita, Fujimura and Kirishima, you're Team Asakura.",
        "p2_hit_s1": "Four. I'll pretend I didn't see that, just this once.",
    },
    "data/radio_lines_tutorial.json": {
        "tu2_s1_debrief": "Everyone's down, and nobody broke anything. ...Mostly.",
        "tu2_s1_midori": "Midori's passed, and we turn at Bravo. And the way home is... a little special.",
    },
    "data/radio_lines_refugee.json": {
        "st_rf_cp_launch": "You're cleared to launch. The town's evacuation has begun, so keep the BETA out until the residents are clear.",
        "st_rf_cp_update": "CP to all units. We've got through to the town's evacuation control, and the first buses are already out. Hurry.",
        "st_rf_cp_station": "CP to all units. We have seismic contact, so they're coming. I'm starting the evacuation: take your positions.",
        "st_rf_cp_town": "Hold the town until the evacuation's done, and get as many people out as you can. That's the job today.",
        "st_rf_cp_alone": "There's no support: the army and the guns have pulled back south, so you're all that town has.",
        "st_rf_cp_fb_hold": "Hold for two more minutes. That'll get the last convoy out, and then you fall back.",
    },
    "data/radio_lines_captain.json": {
        "st_cw_amb_cp_reserve": "CP to all. The sector's under heavy pressure, but the reserves are moving up, so hold on.",
        "st_cw_amb_cp_quiet": "The neighbouring sectors are quiet, so everything that's coming is coming at you.",
        "st_cw_amb_cp_last": "The seismic readings show nothing following them: what's in front of you is all of it.",
    },
    "data/radio_lines_otherwing.json": {
        "st_ow_cp_across_shiden": "Shiden Flight is across the line on your flank, and they'll hunt the Laser-class on their own.",
        "st_ow_cp_across_oboro": "Oboro Flight is across the line on your flank, and they'll hunt the Laser-class on their own.",
        "st_ow_cp_pinned_shiden": "Shiden's pinned down and can't get through, so they're breaking off. Their groups are yours now.",
        "st_ow_cp_pinned_oboro": "Oboro's pinned down and can't get through, so they're breaking off. Their groups are yours now.",
        "st_ow_cp_broken_shiden": "Shiden's taken too many losses and they're pulling out, so their groups are yours now.",
        "st_ow_cp_broken_oboro": "Oboro's taken too many losses and they're pulling out, so their groups are yours now.",
    },
}


def _set_en(path, lid, en):
    """Swap one line's "en" in place in the file's own formatting (one-line entries and indented ones alike)."""
    fp = os.path.join(ROOT, path)
    s = open(fp, encoding="utf-8").read()
    d = json.loads(s)
    old = d["lines"][lid]["en"]
    if old == en:
        return False
    k = s.find('"%s"' % lid)
    if k < 0:
        raise SystemExit("no %s in %s" % (lid, path))
    o = '"en": %s' % json.dumps(old, ensure_ascii=False)
    j = s.find(o, k)
    if j < 0:
        raise SystemExit("no en for %s in %s" % (lid, path))
    s = s[:j] + '"en": %s' % json.dumps(en, ensure_ascii=False) + s[j + len(o):]
    json.loads(s)
    open(fp, "w", encoding="utf-8", newline="\n").write(s)
    return True


def main():
    if "--list" in sys.argv:
        for id_, sp, tags, ja, en in P:
            print("%s | %s | %s" % (id_, ja, en))
        return
    fp = os.path.join(ROOT, "data/briefing_lines.json")
    d = json.load(open(fp, encoding="utf-8"))
    lines = d["lines"]
    at = {l["id"]: i for i, l in enumerate(lines)}
    changed, added = [], []
    for id_, sp, tags, ja, en in expand():
        e = {"id": id_}
        if sp:
            e["speaker"] = sp
        e["tags"] = tags
        e["ja"] = ja
        sy = say_of(ja)
        if id_ in at:
            old = lines[at[id_]]
            if id_ in HAND_SAY and old.get("ja") == ja and old.get("say"):
                sy = old["say"]  # (a line whose Japanese this rewrite kept keeps its hand-fixed reading)
            if sy:
                e["say"] = sy
            e["en"] = en
            for k, v in old.items():
                if k not in e and k not in ("say",):
                    e[k] = v
            if old != e:
                changed.append(id_)
                if old.get("ja") != ja or old.get("tags") != tags or old.get("say") != e.get("say"):
                    e["_rerecord"] = True
            lines[at[id_]] = e
        else:
            if sy:
                e["say"] = sy
            e["en"] = en
            e["_rerecord"] = True
            # after its base (the variant's parent id, or the last of its family)
            base = re.sub(r"_v\d+(_[a-z]+)?$", "", id_)
            fam = [i for i, l in enumerate(lines) if l["id"] == base or l["id"].startswith(base + "_")]
            k = (max(fam) + 1) if fam else len(lines)
            lines.insert(k, e)
            at = {l["id"]: i for i, l in enumerate(lines)}
            added.append(id_)
    todo = [l["id"] for l in lines if l.pop("_rerecord", False)]
    open(fp, "w", encoding="utf-8", newline="\n").write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")
    n_en = 0
    for path, m in EN_ONLY.items():
        for lid, en in m.items():
            n_en += _set_en(path, lid, en)
    print("briefing lines: %d changed, %d added; %d to (re)record; %d radio subtitles fixed" % (len(changed), len(added), len(todo), n_en))
    if todo:
        print("to (re)record: " + ",".join(todo))


if __name__ == "__main__":
    main()
