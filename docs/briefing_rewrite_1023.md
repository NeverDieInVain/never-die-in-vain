# Briefing rewrite, 2026-10-23: before and after

The Developer: "script writing often ends up weirdly clipped, notable in the briefing sessions: 'Taka Flight. A laser hunt. Two groups. No refills. Your job.'" The rules that came out of it are in docs/dialogue_style.md; the source of every piece below is tools/sortie/briefing_1023.py.

**Where the clipped text came from.** Not a runtime model: the modular sortie briefings were hand-written by helpers (tools/sortie/gen_laserjagd_briefing.py, gen_refugee_lines.py, gen_snd_lines.py, gen_captain_lines.py) as strings of two- and three-word sentences, in Japanese and English, read with `[cold] [curt]` tags. scripts/sortie_gen.gd strings one piece per rolled stage together, so a briefing became a run of fragments. The only runtime prompt pushing the same way was Kurenai's chat persona ("stern, clipped and military in delivery", data/characters.json), now fixed, and the shared chat RULES now ask for natural sentences.

**What changed.**
- Every LASERJAGD, REFUGEE EXTRACTION and SEARCH AND DESTROY piece (Col. Kuze) and every THE CAPTAIN'S WING piece (Capt. Kurenai) rewritten as flowing sentences, Japanese and English, all facts kept; Kuze's tags `[curt]` -> `[measured]`.
- Each piece has a second wording (`_v2`; the openers and closes a third, `_v3`), the same facts in other words. scripts/sortie_gen.gd `_brief_variants` picks one per step from the roll's seed (every machine the same). The LASERJAGD opener names the flight: one take per board callsign for each wording (42 takes).
- Story Mission 2 (THE MINAMIDA LINE, ml_b1-5), Kurenai's briefing, rewritten (ml_b5 unchanged) and re-recorded as one take.
- CP's non-urgent radio subtitles (launch, satellite fix, fire missions, relief, debrief grades, REFUGEE updates, THE CAPTAIN'S WING ambience, the other flight's reports): English only, the Japanese already read naturally; no new takes.
- scripts/briefing.gd: every voiced step stays up for its English reading time (1.5 s + 1 s per 17 characters) and at least 1.1 s past the voice.
- Col. Kuze's speaker/voice-sheet description no longer says "clipped" (it fed the QC briefs).

## Briefing pieces

Scores: Gemini clip QC (tools/voice/clip_qc.mjs, one fresh listen per clip) of the installed take.

### sj_b_open

- **Before:** Taka Flight. A Laserjagd. The target: the Laser-class wave up north. You're the ones who kill it.  
  タカ小隊。レーザーヤークトだ。目標は北のレーザー級の群れ。お前たちが潰す。
- **After:** Taka Flight, your orders are a Laserjagd against the Laser-class wave to the north, and it's yours to destroy. (QC 9/10)  
  タカ小隊、お前たちにレーザーヤークトを命じる。目標は北にいるレーザー級の群れだ。お前たちで潰せ。
- **Variant v2:** Taka Flight, command has ordered a Laserjagd. There's a Laser-class wave on the move in the north, and you are going in to destroy it. (QC 9/10)  
  タカ小隊、司令部からレーザーヤークトの命令が出た。北でレーザー級の群れが動いている。お前たちが入って、それを潰してこい。
- **Variant v3:** Eyes front, Taka Flight. Nothing of ours can fly while that Laser-class wave to the north is still alive, so you're going on a Laserjagd to destroy it. (QC 10/10)  
  注目しろ、タカ小隊。北のレーザー級の群れが生きている限り、我々は空に何も上げられん。だからレーザーヤークトを行う。お前たちで潰せ。
- Flight takes: 39 (banshee, fukuro, halberd, hayate, homura, mozu, oboro, shiden, shigure, tsurugi, viper, wraith, zero)

### sj_b_sat

- **Before:** Standard procedure: the satellite fixes their position while you're on the way in. Exact coordinates come to you in flight.  
  標準手順通り、進出中に衛星が位置を特定する。正確な座標は飛行中に送る。
- **After:** Standard procedure applies: the satellite fixes their position while you're on the way in, and the exact coordinates will reach you in flight. (QC 10/10)  
  手順は通常通りだ。進出中に衛星が奴らの位置を特定するので、正確な座標は飛行中に送る。
- **Variant v2:** We don't have them pinned down yet. A satellite will pass overhead while you're in transit, and we'll send you the exact coordinates as soon as it has them. (QC 10/10)  
  正確な位置は、まだ掴めていない。進出中に衛星が上空を通過するから、座標が出たら飛行中に送る。

### sj_b_pad

- **Before:** You launch from the forward airfield. Thirteen kilometres to the line, NOE. Don't burn your propellant before you get there.  
  発進は前進飛行場。前線まで十三キロ、NOEだ。着く前に推進剤を使い果たすな。
- **After:** You launch from the forward airfield, which leaves thirteen kilometres of NOE to the line, so don't burn your propellant before you even get there. (QC 10/10)  
  発進は前進飛行場からだ。前線まで十三キロ、NOEで飛ぶことになる。着く前に推進剤を使い果たすようなことはするな。
- **Variant v2:** You'll go from the forward airfield, so that's thirteen kilometres on the deck before you reach the line, and you'll need every drop of propellant on the far side of it. (QC 10/10)  
  出撃は前進飛行場からだ。前線までの十三キロを、地を這って飛ぶことになる。推進剤は、線の向こうで一滴残らず要るぞ。

### sj_b_pad_g

- **Before:** You launch from the airfield in the rear. A long way to the line, NOE. Don't burn your propellant before you get there.  
  発進は後方の飛行場。前線まで長い距離をNOEで行く。着く前に推進剤を使い果たすな。
- **After:** You launch from the airfield in the rear, so it's a long NOE run to the line. Don't burn your propellant before you even get there. (QC 10/10)  
  発進は後方の飛行場からだ。前線までは長い距離をNOEで飛ぶことになる。着く前に推進剤を使い果たすようなことはするな。
- **Variant v2:** You'll go from the airfield in the rear, so it's a long run on the deck before you reach the line, and you'll need every drop of propellant on the far side of it. (QC 10/10)  
  出撃は後方の飛行場からだ。前線までの長い距離を、地を這って飛ぶことになる。推進剤は、線の向こうで一滴残らず要るぞ。

### sj_b_post

- **Before:** You go from the Hill 512 post on the western ridge. A short run, but the Laser-class can see that ridge. Get down into the valley at once.  
  西の稜線、五一二高地の補給所から出る。距離は短いが、稜線の上はレーザー級から見える。すぐに谷へ降りろ。
- **After:** You go from the Hill 512 post on the western ridge. It's a short run, but the Laser-class can see that ridge, so get down into the valley the moment you're off the pad. (QC 10/10)  
  出撃は西の稜線、五一二高地の補給所からだ。距離は短いが、あの稜線はレーザー級から見えている。発進したら、すぐに谷へ降りろ。
- **Variant v2:** You'll launch from the Hill 512 post up on the western ridge. It's a shorter run, but the ridge is in the Laser-class's line of sight, so drop into the valley straight away. (QC 10/10)  
  五一二高地、西の稜線の補給所から出てもらう。距離は短くなるが、あの稜線はレーザー級の視界に入っている。すぐに谷へ降りろ。

### sj_b_post_g

- **Before:** You go from the hilltop resupply post. A short run, but the Laser-class can see that high ground. Get low at once.  
  高地の補給所から出る。距離は短いが、あの高さはレーザー級から見える。すぐに低く降りろ。
- **After:** You go from the hilltop resupply post. It's a short run, but the Laser-class can see that high ground, so get low the moment you're off the pad. (QC 9/10)  
  出撃は高地の補給所からだ。距離は短いが、あの高さはレーザー級から見えている。発進したら、すぐに低く降りろ。
- **Variant v2:** You'll launch from the resupply post up on the high ground. It's a shorter run, but it's in the Laser-class's line of sight, so get down low straight away. (QC 9/10)  
  高地の補給所から出てもらう。距離は短くなるが、あそこはレーザー級の視界に入っている。すぐに低く降りろ。

### sj_b_farp

- **Before:** You go from the forward point at Kamiyama. The line is right there: you'll cross it with full tanks.  
  上山の前進補給点から出る。前線までは目と鼻の先だ。満タンで線を越えられる。
- **After:** You go from the forward point at Kamiyama. The line is right on top of it, so you'll cross with full tanks. (QC 10/10)  
  出撃は上山の前進補給点からだ。前線は目と鼻の先だから、満タンのまま線を越えられる。
- **Variant v2:** You'll launch from the Kamiyama forward point, close enough to the line that your tanks will still be full when you cross it. Don't waste that. (QC 10/10)  
  上山の前進補給点から出てもらう。前線に近いから、線を越える時もタンクは満タンのはずだ。それを無駄にするな。

### sj_b_farp_g

- **Before:** You go from the forward point. The line is right there: you'll cross it with full tanks.  
  前進補給点から出る。前線までは目と鼻の先だ。満タンで線を越えられる。
- **After:** You go from the forward point. The line is right on top of it, so you'll cross with full tanks. (QC 10/10)  
  出撃は前進補給点からだ。前線は目と鼻の先だから、満タンのまま線を越えられる。
- **Variant v2:** You'll launch from the forward point, close enough to the line that your tanks will still be full when you cross it. Don't waste that. (QC 10/10)  
  前進補給点から出てもらう。前線に近いから、線を越える時もタンクは満タンのはずだ。それを無駄にするな。

### sj_b_quiet

- **Before:** The Nakamura Line is quiet for now. The seismic is moving. The army is waiting for it. You go over them and you don't stop.  
  中村防衛線は今のところ静かだ。地震計は動いている。陸軍は待っている。お前たちは止まらずに越えろ。
- **After:** The Nakamura Line is quiet for now, but the seismic sensors are picking up movement and the army is waiting for what's coming. You go over their heads, and you don't stop. (QC 10/10)  
  中村防衛線は今のところ静かだが、地震計は動きを拾っていて、陸軍は来るものを待ち構えている。お前たちはその頭上を越えて、止まらずに行け。
- **Variant v2:** It's quiet on the Nakamura Line for the moment, but the seismic readings say that won't last, and the army is dug in waiting for it. You fly over them and you keep going. (QC 10/10)  
  中村防衛線は、今はまだ静かだ。だが地震計を見る限り、長くは続かん。陸軍は塹壕で待ち構えている。お前たちは上を越えて、そのまま進め。

### sj_b_quiet_g

- **Before:** The line is quiet for now. The seismic is moving. The army is waiting for it. You go over them and you don't stop.  
  前線は今のところ静かだ。地震計は動いている。陸軍は待っている。お前たちは止まらずに越えろ。
- **After:** The line is quiet for now, but the seismic sensors are picking up movement and the army is waiting for what's coming. You go over their heads, and you don't stop. (QC 10/10)  
  前線は今のところ静かだが、地震計は動きを拾っていて、陸軍は来るものを待ち構えている。お前たちはその頭上を越えて、止まらずに行け。
- **Variant v2:** It's quiet on the line for the moment, but the seismic readings say that won't last, and the army is dug in waiting for it. You fly over them and you keep going. (QC 10/10)  
  前線は、今はまだ静かだ。だが地震計を見る限り、長くは続かん。陸軍は塹壕で待ち構えている。お前たちは上を越えて、そのまま進め。

### sj_b_engaged

- **Before:** The Nakamura Line is under attack as we speak. They're at the wire. You go over the top of it. The army's fight is the army's.  
  中村防衛線は現在、交戦中だ。鉄条網の前まで来ている。上を越えて行け。陸軍の戦いは陸軍のものだ。
- **After:** The Nakamura Line is under attack as we speak, and the BETA are already at the wire. Go straight over the top of it, and leave the army's fight to the army. (QC 10/10)  
  中村防衛線は今まさに交戦中で、BETAは鉄条網の前まで来ている。その上をまっすぐ越えて行け。陸軍の戦いは、陸軍に任せろ。
- **Variant v2:** The Nakamura Line is being hit right now, with the BETA up against the wire. You fly over that fight without joining it, because the Laser-class won't wait for you. (QC 10/10)  
  中村防衛線は現在攻撃を受けていて、BETAは鉄条網に取りついている。その戦いには加わらず、上を越えて行け。レーザー級は、お前たちを待ってはくれん。

### sj_b_engaged_g

- **Before:** The line is under attack as we speak. They're at the wire. You go over the top of it. The army's fight is the army's.  
  前線は現在、交戦中だ。鉄条網の前まで来ている。上を越えて行け。陸軍の戦いは陸軍のものだ。
- **After:** The line is under attack as we speak, and the BETA are already at the wire. Go straight over the top of it, and leave the army's fight to the army. (QC 9/10)  
  前線は今まさに交戦中で、BETAは鉄条網の前まで来ている。その上をまっすぐ越えて行け。陸軍の戦いは、陸軍に任せろ。
- **Variant v2:** The line is being hit right now, with the BETA up against the wire. You fly over that fight without joining it, because the Laser-class won't wait for you. (QC 10/10)  
  前線は現在攻撃を受けていて、BETAは鉄条網に取りついている。その戦いには加わらず、上を越えて行け。レーザー級は、お前たちを待ってはくれん。

### sj_b_push1

- **Before:** Past the line is their country. One advance wave. Punch through it. Don't stop to fight it.  
  線の向こうはBETAの土地だ。前衛の群れが一つ。突き抜けろ。相手にするな。
- **After:** Past the line, it's their country. There's one advance wave in your way: punch straight through it, and don't stop to fight. (QC 10/10)  
  線の向こうはBETAの土地だ。前衛の群れが一つ道を塞いでいるが、まっすぐ突き抜けろ。足を止めて戦うな。
- **Variant v2:** Once you're over the line, you're in their country, with one advance wave between you and the Laser-class. Go through it, not around it, and don't stop to fight. (QC 10/10)  
  線を越えたら、そこはBETAの土地だ。レーザー級までの間に、前衛の群れが一つある。回り込まずに突き抜けろ。止まって戦うな。

### sj_b_push2

- **Before:** Past the line is their country. Two advance waves. Punch through. Save your rounds for the Laser-class.  
  線の向こうはBETAの土地だ。前衛の群れが二つ。突き抜けろ。弾はレーザー級のために取っておけ。
- **After:** Past the line, it's their country. Two advance waves stand in your way, so punch through them both and save your rounds for the Laser-class. (QC 10/10)  
  線の向こうはBETAの土地だ。前衛の群れが二つ道を塞いでいる。両方とも突き抜けて、弾はレーザー級のために取っておけ。
- **Variant v2:** Once you're over the line, there are two advance waves between you and the Laser-class. Go straight through them, because every round you spend there is one you won't have at the end. (QC 10/10)  
  線を越えたら、レーザー級までの間に前衛の群れが二つある。まっすぐ突き抜けろ。そこで使った弾は、最後には残らんからな。

### sj_b_push3

- **Before:** Three advance waves. There is no easy way. Punch through. A machine that stops gets left behind.  
  前衛の群れが三つ。楽な道はない。突き抜けろ。止まった機体は置いていく。
- **After:** There are three advance waves on your route, and there's no easy way past them. Punch through and keep moving, because any machine that stops gets left behind. (QC 10/10)  
  経路上には前衛の群れが三つあって、楽な道はない。突き抜けて、止まるな。止まった機体は、置いていく。
- **Variant v2:** You'll have three advance waves to get through before you even see the Laser-class. Don't stop for any of them: a machine that stops out there is a machine we leave behind. (QC 10/10)  
  レーザー級が見える前に、前衛の群れを三つ抜けることになる。どれにも足を止めるな。あそこで止まった機体は、置いていくしかない。

### sj_b_noguns

- **Before:** No artillery. The corps guns have been sent to another sector. You go in alone.  
  砲兵の支援はない。軍団の砲は別の区域に回された。お前たちだけで行け。
- **After:** There's no artillery for you this time. The corps guns have been sent to another sector, so you go in alone. (QC 10/10)  
  今回は砲兵の支援はない。軍団の砲は別の区域に回されたから、お前たちだけで行くことになる。
- **Variant v2:** Don't expect any artillery. The corps has moved its guns to another sector, which means you're going in alone. (QC 9/10)  
  砲兵は当てにするな。軍団は砲を別の区域に回した。つまり、行くのはお前たちだけだ。

### sj_b_guns

- **Before:** Corps artillery fires on the Laser-class wave. Most of the shells will be burned out of the sky. After they fire they have to recharge. That's when you go in.  
  軍団砲兵がレーザー級の群れに射撃する。砲弾の大半は撃ち落とされるだろう。撃った直後、奴らは再充填が要る。その隙に入れ。
- **After:** Corps artillery will fire on the Laser-class wave. Most of the shells will be burned out of the sky, but after they fire, the Laser-class have to recharge, and that's when you go in. (QC 10/10)  
  軍団砲兵がレーザー級の群れに射撃する。砲弾の大半は撃ち落とされるだろうが、撃った直後の奴らには再充填が要る。その隙に入れ。
- **Variant v2:** The corps guns will fire for you. Don't expect the shells to land, because the Laser-class will burn most of them down, but every shot forces them to recharge, and that's when you go in. (QC 10/10)  
  軍団の砲が、お前たちのために撃つ。砲弾が届くとは思うな、大半はレーザー級に焼かれる。だが撃てば、奴らは再充填が要る。お前たちはその隙に入るんだ。

### sj_b_al

- **Before:** AL rounds first to blind them, then the high explosive. Under the cloud the ceiling rises. It won't last.  
  まずAL弾で奴らの目を潰し、続いて榴弾を撃ち込む。雲の下では照射限界が上がる。長くは持たん。
- **After:** The guns fire AL rounds first to blind them, then follow up with high explosive. The ceiling rises under that cloud, but it won't last long. (QC 10/10)  
  砲はまずAL弾で奴らの目を潰し、続いて榴弾を撃ち込む。雲の下では照射限界が上がるが、長くは持たん。
- **Variant v2:** You'll get AL rounds ahead of the high explosive. The heavy-metal cloud blinds them and lifts the ceiling while it hangs there, so use it quickly, because it thins out fast. (QC 10/10)  
  榴弾の前に、AL弾を撃ち込む。重金属雲が奴らの目を潰し、漂っている間は照射限界が上がる。すぐに薄れるから、手早く使え。

### sj_b_noal

- **Before:** No AL rounds. That's the prefecture's farmland down there: no permission to spread heavy metals over it. ...HE only.  
  AL弾は使えん。下は県の農地だ。重金属を撒く許可は出ない。…榴弾だけで行く。
- **After:** There won't be any AL rounds. That's the prefecture's farmland down there, and nobody will sign off on spreading heavy metals over it. ...So it's high explosive only. (QC 10/10)  
  AL弾は使えん。下は県の農地で、重金属を撒く許可は誰も出さない。…だから、榴弾だけだ。
- **Variant v2:** The use of AL rounds was denied. The prefecture won't allow heavy metals to be spread over its farmland, ...so the guns will fire high explosive and nothing else. (QC 10/10)  
  AL弾の使用は却下された。県が、農地に重金属を撒くことを認めない。…だから砲は、榴弾だけで撃つ。

### sj_b_kill

- **Before:** Jump mode into the herds and kill every Laser-class. Leave one and the sky stays shut.  
  跳躍モードで群れに入り、レーザー級を全て潰せ。一体残れば空は閉じたままだ。
- **After:** When you reach the wave, switch to jump mode and kill every Laser-class you find. Leave even one alive, and the sky stays shut. (QC 10/10)  
  群れに着いたら跳躍モードで入り、レーザー級を一体残らず潰せ。一体でも残れば、空は閉じたままだ。
- **Variant v2:** When you reach them, switch to jump mode, go in, and don't come out until every Laser-class is dead, because a single survivor keeps the sky closed to everyone. (QC 10/10)  
  奴らに着いたら跳躍モードで突入し、レーザー級が全て死ぬまで出てくるな。一体でも生き残れば、空は誰にも開かん。

### sj_b_bomb

- **Before:** When the Laser-class are dead, the bombers come. Get south of the safe line. Anyone late is under the bombs.  
  レーザー級を潰したら爆撃機が来る。安全線の南まで下がれ。遅れた者は爆弾の下だ。
- **After:** Once the Laser-class are dead, the bombers come in. Get south of the safe line before they do, because anyone who's late ends up under the bombs. (QC 10/10)  
  レーザー級を潰したら、爆撃機が来る。その前に安全線の南まで下がれ。遅れた者は、爆弾の下だ。
- **Variant v2:** Kill the Laser-class, and the bombers will follow. When they do, you need to be south of the safe line, because nobody will hold the strike for a pilot who isn't clear in time. (QC 9/10)  
  レーザー級を潰せば、爆撃機が続いて来る。その時には、安全線の南にいろ。間に合わん者のために、爆撃を待つことはない。

### sj_b_hold

- **Before:** No bombers. When the Laser-class are dead you fall back to the line and hold a position until you're relieved.  
  爆撃機は出ない。レーザー級を潰したら防衛線まで戻り、交代が来るまで陣地を守れ。
- **After:** There are no bombers this time. When the Laser-class are dead, fall back to the line and hold a position there until you're relieved. (QC 10/10)  
  今回は爆撃機は出ない。レーザー級を潰したら防衛線まで戻り、交代が来るまで陣地を守れ。

### sj_b_fuel

- **Before:** No resupply. One tank, one load. When it's gone, you withdraw: your flight leader makes that call.  
  補給はない。推進剤も弾も一回分だ。尽きたら撤退だ。編隊長の判断に従え。
- **After:** There's no resupply: you have one tank of propellant and one load of ammunition. When that runs out, you withdraw, and your flight leader makes that call. (QC 10/10)  
  補給はない。推進剤も弾も一回分だけだ。それが尽きたら撤退だが、その判断は編隊長がする。
- **Variant v2:** You get one tank and one load, and nothing comes up behind you. When you're dry, you pull out, but it's your flight leader who says when. (QC 10/10)  
  推進剤も弾も一回分で、後から届くものは何もない。尽きたら撤退だ。ただし、それを決めるのは編隊長だ。

### sj_b_close

- **Before:** That's all. Go.  
  以上だ。行け。
- **After:** That's all. Get to your machines. (QC 10/10)  
  以上だ。機体に乗れ。
- **Variant v2:** I've told you everything you need. Now go. (QC 10/10)  
  必要なことは、全て話した。行け。
- **Variant v3:** That's all. Dismissed, and don't come back here to make excuses. (QC 10/10)  
  以上だ。解散。言い訳をしに戻ってくるなよ。

### sj_b_resupply

- **Before:** No bombers. Fall back to the line and hold it, and relief will be late. A supply convoy brings a reloading frame up behind you, and the guns will fire supply canisters onto your position. Count on neither. The trucks will be hunted and the Laser-class will burn the canisters. While you reload, you are standing still. Remember that.  
  爆撃機は出ない。防衛線まで戻り、陣地を守れ。交代は遅れる。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込む。どちらも当てにするな。トラックは狙われ、容器はレーザー級に焼かれる。補給の間、お前たちは止まっている。それを忘れるな。
- **After:** There won't be any bombers. Once the Laser-class are dead, fall back to the line and hold it, and expect your relief to be late. A supply convoy will bring a reloading frame up behind you, and the guns will fire supply canisters onto your position, but don't count on either: the trucks will be hunted, and the Laser-class will burn the canisters. And remember that while you reload, you're standing still. (QC 10/10)  
  爆撃機は出ない。レーザー級を潰したら防衛線まで戻って守れ。交代は遅れると思え。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込むが、どちらも当てにするな。トラックは狙われるし、容器はレーザー級に焼かれる。それと、補給の間は止まっているということを忘れるな。

### sj_b_resupply_conv

- **Before:** No bombers. Fall back to the line and hold it, and relief will be late. With the guns gone, the only supply is a convoy: it brings a reloading frame up behind you. Don't count on it. The trucks will be hunted. While you reload, you are standing still. Remember that.  
  爆撃機は出ない。防衛線まで戻り、陣地を守れ。交代は遅れる。砲がない以上、補給は輸送隊だけだ。後方から再装填架台を運んでくる。当てにするな。トラックは狙われる。補給の間、お前たちは止まっている。それを忘れるな。
- **After:** There won't be any bombers. Once the Laser-class are dead, fall back to the line and hold it, and expect your relief to be late. With the guns gone, your only supply is a convoy bringing a reloading frame up behind you, and you shouldn't count on it, because the trucks will be hunted. And remember that while you reload, you're standing still. (QC 10/10)  
  爆撃機は出ない。レーザー級を潰したら防衛線まで戻って守れ。交代は遅れると思え。砲がない以上、補給は後方から再装填架台を運んでくる輸送隊だけだが、当てにするな。トラックは狙われる。それと、補給の間は止まっているということを忘れるな。

### sj_b_resupply_late

- **Before:** The bombers will be late. They're re-arming, and it will take time. When the Laser-class are dead, fall back to the line and hold it until the bombers come. A supply convoy brings a reloading frame up behind you, and the guns will fire supply canisters onto your position. Count on neither. The trucks will be hunted and the Laser-class will burn the canisters. While you reload, you are standing still. Remember that.  
  爆撃機は遅れる。再武装に時間がかかる。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込む。どちらも当てにするな。トラックは狙われ、容器はレーザー級に焼かれる。補給の間、お前たちは止まっている。それを忘れるな。
- **After:** The bombers will be late, because they're re-arming and that takes time. Once the Laser-class are dead, fall back to the line and hold it until the bombers come. A supply convoy will bring a reloading frame up behind you, and the guns will fire supply canisters onto your position, but don't count on either: the trucks will be hunted, and the Laser-class will burn the canisters. And remember that while you reload, you're standing still. (QC 10/10)  
  爆撃機は遅れる。再武装に時間がかかっている。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。後方から補給輸送隊が再装填架台を運び、砲兵が補給弾を撃ち込むが、どちらも当てにするな。トラックは狙われるし、容器はレーザー級に焼かれる。それと、補給の間は止まっているということを忘れるな。

### sj_b_resupply_conv_late

- **Before:** The bombers will be late. They're re-arming, and it will take time. When the Laser-class are dead, fall back to the line and hold it until the bombers come. With the guns gone, the only supply is a convoy: it brings a reloading frame up behind you. Don't count on it. The trucks will be hunted. While you reload, you are standing still. Remember that.  
  爆撃機は遅れる。再武装に時間がかかる。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。砲がない以上、補給は輸送隊だけだ。後方から再装填架台を運んでくる。当てにするな。トラックは狙われる。補給の間、お前たちは止まっている。それを忘れるな。
- **After:** The bombers will be late, because they're re-arming and that takes time. Once the Laser-class are dead, fall back to the line and hold it until the bombers come. With the guns gone, your only supply is a convoy bringing a reloading frame up behind you, and you shouldn't count on it, because the trucks will be hunted. And remember that while you reload, you're standing still. (QC 10/10)  
  爆撃機は遅れる。再武装に時間がかかっている。レーザー級を片付けたら防衛線まで戻り、爆撃機が来るまで守れ。砲がない以上、補給は後方から再装填架台を運んでくる輸送隊だけだが、当てにするな。トラックは狙われる。それと、補給の間は止まっているということを忘れるな。

### sj_b_ow_shiden

- **Before:** You won't be alone out there. Shiden Flight goes in with you, up another route. They hunt on their own. If they find the Laser-class first, good. If they don't come back, the job is still yours.  
  お前たちだけではない。シデン小隊が別の経路から同時に入る。奴らは独自に狩る。先にレーザー級を見つければそれでいい。戻らなければ、仕事はお前たちのままだ。
- **After:** You won't be alone out there: Shiden Flight goes in at the same time, up another route, and they'll hunt on their own. If they find the Laser-class first, good, but if they don't come back, the job is still yours. (QC 10/10)  
  お前たちだけではない。シデン小隊が別の経路から同時に入り、独自に狩る。先にレーザー級を見つければそれでいいが、奴らが戻らなくても、仕事はお前たちのままだ。

### sj_b_ow_oboro

- **Before:** You won't be alone out there. Oboro Flight goes in with you, up another route. They hunt on their own. If they find the Laser-class first, good. If they don't come back, the job is still yours.  
  お前たちだけではない。オボロ小隊が別の経路から同時に入る。奴らは独自に狩る。先にレーザー級を見つければそれでいい。戻らなければ、仕事はお前たちのままだ。
- **After:** You won't be alone out there: Oboro Flight goes in at the same time, up another route, and they'll hunt on their own. If they find the Laser-class first, good, but if they don't come back, the job is still yours. (QC 10/10)  
  お前たちだけではない。オボロ小隊が別の経路から同時に入り、独自に狩る。先にレーザー級を見つければそれでいいが、奴らが戻らなくても、仕事はお前たちのままだ。

### rf_b_open

- **Before:** Flight. An evacuation. There's a town that isn't empty yet. It will be empty before the BETA get there. You buy the time.  
  小隊各機。避難支援だ。町が一つ、まだ空になっていない。BETAが着く前に空にする。お前たちはその時間を稼ぐ。
- **After:** Listen, all of you. This is an evacuation: there's a town that isn't empty yet, and it has to be cleared before the BETA get there. Your job is to buy them the time. (QC 10/10)  
  全員、聞け。今回は避難支援だ。まだ空になっていない町が一つあるが、BETAが着く前に空にしなければならん。お前たちは、その時間を稼ぐ。
- **Variant v2:** There's a town that still has people in it, and the BETA are on their way there. This is an evacuation, and you're going to hold them off long enough for everyone to get out. (QC 10/10)  
  まだ人が残っている町があって、BETAがそこへ向かっている。今回は避難支援だ。全員が逃げ出せるまで、お前たちが奴らを食い止める。
- **Variant v3:** Your orders today are to support an evacuation. The people in that town need time to get out before the BETA arrive, and you're the ones who are going to buy it for them. (QC 10/10)  
  今日の命令は避難支援だ。町の住民には、BETAが来る前に逃げる時間が要る。その時間を稼ぐのが、お前たちだ。

### rf_b_pad

- **Before:** You go from the airfield. It's a long way to the town. Save your propellant for when you're there.  
  飛行場から出る。町まで遠い。推進剤は着いてからのために取っておけ。
- **After:** You launch from the airfield, and it's a long way to the town, so save your propellant for when you get there. (QC 9/10)  
  発進は飛行場からで、町までは遠い。推進剤は、着いてからのために取っておけ。
- **Variant v2:** You'll go from the airfield. It's a long flight out to the town, and the time you'll need your propellant most is once you're over it. (QC 9/10)  
  出撃は飛行場からだ。町までは長い飛行になるが、推進剤が一番要るのは、上空に着いてからだぞ。

### rf_b_farp

- **Before:** You go from the forward point. It's close. You'll reach the town with full tanks.  
  前進補給点から出る。近い。満タンで町に着ける。
- **After:** You go from the forward point. It's close, so you'll reach the town with full tanks. (QC 9/10)  
  出撃は前進補給点からだ。近いから、満タンのまま町に着ける。
- **Variant v2:** You'll launch from the forward point, which is close enough that your tanks will still be full when you reach the town. (QC 7/10)  
  前進補給点から出てもらう。町に近いから、着いた時もタンクは満タンのままだ。

### rf_b_station

- **Before:** You're already over the town. Your tanks aren't full. The BETA are already moving.  
  お前たちは既に町の上空にいる。燃料は減っている。BETAはもう動き出した。
- **After:** You're already over the town, but your tanks aren't full, and the BETA are already moving. (QC 10/10)  
  お前たちは既に町の上空にいるが、燃料は減っていて、BETAはもう動き出している。
- **Variant v2:** You're already on station over the town. You've burned some of your propellant getting there, and the BETA have started moving, so there's no time to waste. (QC 10/10)  
  お前たちはもう町の上空で待機している。推進剤はすでに減っているし、BETAも動き出した。無駄にする時間はない。

### rf_b_town_large

- **Before:** A big town. Eighteen hundred people still in it. Buses and army trucks are loading in the square.  
  大きな町だ。まだ千八百人が残っている。バスと陸軍のトラックが広場で積んでいる。
- **After:** It's a big town, with eighteen hundred people still in it, and buses and army trucks are loading them in the square. (QC 10/10)  
  大きな町で、まだ千八百人が残っている。広場では、バスと陸軍のトラックが人を乗せているところだ。
- **Variant v2:** This one's a large town. There are still eighteen hundred people there, and they're being loaded onto buses and army trucks in the square. (QC 9/10)  
  今回は大きな町だ。まだ千八百人が残っていて、広場でバスと陸軍のトラックに乗せている。

### rf_b_town_small

- **Before:** A small town. About a thousand left. The convoys leave from the square.  
  小さな町だ。残りは千人ほど。車列は広場から出る。
- **After:** It's a small town with about a thousand people left, and the convoys leave from the square. (QC 9/10)  
  小さな町で、残っているのは千人ほどだ。車列は、広場から出る。
- **Variant v2:** It's a small town. About a thousand people are still there, and they'll leave by convoy from the square. (QC 9/10)  
  小さな町だ。まだ千人ほどが残っていて、広場から車列で出ていく。

### rf_b_town_port

- **Before:** A port. Two thousand four hundred. The road's no good. Every one of them goes out by ship from the quay, one ship at a time. The bay is the BETA's way in too.  
  港町だ。二千四百人。道路は使えない。全員、岸壁から船で出す。一隻ずつ、だ。湾はBETAの通り道でもある。
- **After:** It's a port, with two thousand four hundred people, and the road is no good, so every one of them goes out by ship from the quay, one ship at a time. And the bay is the BETA's way in, too. (QC 10/10)  
  港町で、残っているのは二千四百人だ。道路が使えないから、全員を岸壁から船で出す。一隻ずつだ。そして湾は、BETAの通り道でもある。
- **Variant v2:** This one's a port town with two thousand four hundred people in it. The roads are cut, so they'll all leave by ship from the quay, one ship at a time, and don't forget that the BETA can come in through the bay as well. (QC 10/10)  
  今回は港町で、二千四百人が残っている。道路は使えないので、全員が岸壁から一隻ずつ船で出る。湾からはBETAも入ってこられることを、忘れるな。

### rf_b_one

- **Before:** The BETA come from one direction. In waves, then without stopping. The Destroyer-class will go for the road.  
  BETAは一方向から来る。波状で、そのあとは止まらない。突撃級は道路を狙う。
- **After:** The BETA come from one direction, in waves at first and then without stopping, and the Destroyer-class will go for the road. (QC 9/10)  
  BETAは一方向から来る。初めは波状に押し寄せ、その後は途切れなくなる。突撃級は、道路を狙ってくるぞ。
- **Variant v2:** They'll come at you from one direction: a few waves to begin with, then a steady stream that doesn't stop, with the Destroyer-class making for the road. (QC 10/10)  
  奴らは一方向から来る。初めは何波かに分かれ、やがて途切れなく押し寄せる。突撃級は、道路を目指してくる。

### rf_b_two

- **Before:** They come from two directions. You are four machines. You can't hold everything. Decide what you hold.  
  二方向から来る。お前たちは四機だ。全部は守れん。どこを守るか、自分で決めろ。
- **After:** They're coming from two directions, and there are only four of you, so you can't hold everything. You'll have to decide what you hold. (QC 10/10)  
  奴らは二方向から来る。お前たちは四機しかいないから、全部は守れん。どこを守るかは、自分で決めろ。
- **Variant v2:** This time they're coming from two directions at once. Four machines can't cover all of it, so choose what you defend, and accept what that costs. (QC 10/10)  
  今回は、二方向から同時に来る。四機で全てを守ることはできん。何を守るか選べ。その代償も含めてだ。

### rf_b_both

- **Before:** An armoured company on the outskirts. A battery behind the line. Use them.  
  町の外れに機甲中隊が一個。後方に砲兵が一個中隊。使え。
- **After:** You'll have an armoured company on the outskirts and a battery behind the line, so use them. (QC 9/10)  
  町の外れに機甲中隊が一個、後方には砲兵中隊が一個いる。使え。
- **Variant v2:** There's an armoured company dug in on the outskirts and a battery of guns behind the line. They're there to be used, so use them. (QC 10/10)  
  町の外れには機甲中隊が布陣していて、後方には砲兵中隊もいる。使うためにいるんだ、遠慮なく使え。

### rf_b_army

- **Before:** An armoured company on the outskirts. No artillery.  
  町の外れに機甲中隊が一個。砲兵はない。
- **After:** There's an armoured company on the outskirts, but no artillery. (QC 10/10)  
  町の外れに機甲中隊が一個いるが、砲兵はいない。
- **Variant v2:** You'll have an armoured company on the edge of town to work with, but there are no guns behind you. (QC 10/10)  
  町の外れの機甲中隊とは連携できるが、後ろに砲はない。

### rf_b_guns

- **Before:** No troops on the ground. The battery behind the line will take fire missions.  
  地上部隊はいない。後方の砲兵が射撃任務を受ける。
- **After:** There are no troops on the ground, but the battery behind the line will take your fire missions. (QC 9/10)  
  地上部隊はいないが、後方の砲兵が射撃任務を受けてくれる。
- **Variant v2:** Nobody's holding the ground except you, though the battery behind the line will fire wherever you call it in. (QC 10/10)  
  地上を守る部隊は、お前たちしかいない。ただし後方の砲兵が、要請すればどこへでも撃つ。

### rf_b_none

- **Before:** No support. The army has pulled south. All the town has is you.  
  支援はない。陸軍は南へ下がった。町にあるのはお前たちだけだ。
- **After:** There's no support, because the army has pulled back south. All that town has is you. (QC 9/10)  
  支援はない。陸軍は南へ下がった。あの町にあるのは、お前たちだけだ。
- **Variant v2:** Don't look for help, because there isn't any. The army has already gone south, and you're the only thing standing between that town and the BETA. (QC 10/10)  
  助けを探すな、どこにもない。陸軍はもう南へ下がった。あの町とBETAの間にいるのは、お前たちだけだ。

### rf_b_last

- **Before:** The last convoy takes everyone left. You take it to the line.  
  最後の車列が残りを全員乗せる。それを防衛線まで連れて行け。
- **After:** The last convoy takes everyone who's left, and you escort it back to the line. (QC 3/10)  
  最後の車列が、残りを全員乗せる。お前たちは、それを防衛線まで送り届けろ。
- **Variant v2:** When the last convoy pulls out with everyone left aboard, you go with it and see it all the way back to the line. (QC 9/10)  
  最後の車列が残った者を全員乗せて出たら、お前たちも付いて行け。防衛線まで守り抜け。

### rf_b_ships

- **Before:** At the end, the ships. Hold the quay until they sail. Whoever doesn't get aboard... doesn't.  
  最後は船だ。出港まで岸壁を守れ。乗れなかった者は…乗れなかった者だ。
- **After:** At the end, it comes down to the ships: hold the quay until they sail. Whoever doesn't get aboard... doesn't. (QC 10/10)  
  最後は船だ。出港まで岸壁を守れ。乗れなかった者は…乗れなかった者だ。
- **Variant v2:** The last of them leave on the ships, and you hold the quay until those ships are out. Anyone still on the quay when they sail is staying there. (QC 9/10)  
  最後の者たちは、船で出る。船が出るまで岸壁を守れ。出港の時に岸壁に残っている者は、そこに残ることになる。

### rf_b_fallback

- **Before:** When the time comes, you fall back. Whoever is still in the town then stays.  
  時間が来たら下がる。その時に町に残っている者は、残る。
- **After:** When the time comes, you fall back, and whoever is still in the town then stays there. (QC 10/10)  
  時間が来たら下がれ。その時に町に残っている者は、そのまま残ることになる。
- **Variant v2:** There's a deadline on this. When it comes, you fall back whether the town is empty or not, and anyone who hasn't got out by then is left behind. (QC 10/10)  
  これには期限がある。その時が来たら、町が空かどうかに関わらず下がれ。それまでに出られなかった者は、取り残される。

### rf_b_fuel

- **Before:** One tank. No resupply. If you're recalled at bingo, you leave the town to them. Don't forget that.  
  推進剤は一本。補給はない。ビンゴで呼び戻されたら、町を見捨てることになる。それを忘れるな。
- **After:** You have one tank and there's no resupply. If you're recalled at bingo, you leave the town to them, so don't forget that. (QC 10/10)  
  推進剤は一本で、補給はない。ビンゴで呼び戻されたら、町を見捨てることになる。それを忘れるな。
- **Variant v2:** It's one tank of propellant and nothing more. If bingo is called, you come home, and that means leaving the town to the BETA, so fly with that in mind. (QC 10/10)  
  推進剤は一本きりで、それ以上はない。ビンゴが出たら帰投だ。それは、町をBETAに明け渡すということだ。そのつもりで飛べ。

### rf_b_close

- **Before:** That's all. Go. ...As many as you can.  
  以上だ。行け。…一人でも多く、だ。
- **After:** That's all. Go. ...Save as many as you can. (QC 9/10)  
  以上だ。行け。…一人でも多く、だ。
- **Variant v2:** That's everything. Now go, and get as many of them out as you can. (QC 10/10)  
  話は以上だ。行って、一人でも多く逃がしてこい。

### sd_b_open

- **Before:** Listen. This morning the line was broken. The breach has been sealed, but before it was, several BETA groups got through into our rear. They're moving inland: toward the towns, the roads, our supply lines.  
  状況を説明する。今朝、防衛線の一部が突破された。突破口は塞いだが、その前に、BETAの群れがいくつか後方へ浸透した。奴らは内陸へ向かっている。町へ、道路へ、我々の補給線へ。
- **After:** Listen. This morning the line was broken. The breach has been sealed, but before it was, several BETA groups got through into our rear, and they're moving inland: toward the towns, the roads, and our supply lines. (QC 10/10)  
  状況を説明する。今朝、防衛線の一部が突破された。突破口は塞いだが、その前に、BETAの群れがいくつか後方へ浸透した。奴らは内陸へ向かっている。町へ、道路へ、我々の補給線へ。
- **Variant v2:** This morning the BETA broke through part of the line. We've closed the gap since, but several groups got into our rear before we did, and they're heading inland, toward the towns, the roads and our supply lines. (QC 10/10)  
  今朝、BETAが防衛線の一部を突破した。突破口はもう塞いだが、その前にいくつかの群れが後方へ浸透し、町や道路、我々の補給線を目指して内陸へ向かっている。

### sd_b_good

- **Before:** The army's observation posts have eyes on them. The reports will be accurate, and frequent. Even so, they don't stop walking. Every report starts going stale the moment it arrives.  
  軍の観測所が奴らを捉えている。報告は正確で、頻繁に入る。それでも奴らは止まらない。報告は、届いた瞬間から古くなる。
- **After:** The army's observation posts have eyes on them, so the reports will be accurate and frequent. Even so, they never stop walking, and every report starts going stale the moment it arrives. (QC 9.5/10)  
  軍の観測所が奴らを捉えているから、報告は正確で、頻繁に入る。それでも奴らは歩き続ける。報告は、届いた瞬間から古くなっていく。
- **Variant v2:** You'll have good eyes on this one: the army's observation posts are tracking them and reporting often. Just remember that a report tells you where they were, not where they are. (QC 9/10)  
  今回は目が利く。軍の観測所が奴らを追っていて、報告も頻繁だ。ただし、報告が示すのは奴らがいた場所で、今いる場所ではない。それを忘れるな。

### sd_b_vague

- **Before:** The observers have lost them. All we have is seismic and the odd sighting. The areas will be wide, and not exact. Sweep your sectors and find them with your own eyes.  
  観測所は奴らを見失った。頼りは震動センサーと、時折の目撃報告だけだ。範囲は広く、正確ではない。区域を掃討して、自分の目で見つけろ。
- **After:** The observers have lost them, so all we have are seismic readings and the odd sighting. The search areas will be wide and imprecise, so sweep your sectors and find them with your own eyes. (QC 10/10)  
  観測所は奴らを見失った。頼りは震動センサーと時折の目撃報告だけだから、範囲は広く、正確ではない。区域を掃討して、自分の目で見つけろ。
- **Variant v2:** We've lost track of them. Between the seismic readings and the odd sighting we can give you a rough area, but no more than that, so you'll have to sweep it and find them yourselves. (QC 10/10)  
  奴らの行方は見失った。震動センサーと時折の目撃報告で大まかな範囲は出せるが、それ以上はない。区域を掃討して、自分たちで見つけ出せ。

### sd_b_poor

- **Before:** Communications behind the line are cut to pieces. What we have is civilians calling in, and smoke. The reports will be late, and rough. ...One of the groups, nobody has reported at all.  
  後方の通信網が寸断されている。入ってくるのは、民間人の通報と、煙だけだ。報告は遅く、粗い。…一つの群れについては、何の報告もない。
- **After:** Communications behind the line are cut to pieces, and all we're getting is civilians calling in and smoke on the horizon. The reports will be late and rough, ...and one of the groups hasn't been reported by anyone at all. (QC 10/10)  
  後方の通信網は寸断されていて、入ってくるのは民間人の通報と煙だけだ。報告は遅く、粗い。…そして群れの一つについては、誰からも報告がない。
- **Variant v2:** Our communications in the rear are in pieces. All we have to go on are telephone calls from civilians and columns of smoke, so the reports will be late and rough. ...And there's one group nobody has reported at all. (QC 10/10)  
  後方の通信は、ずたずただ。頼れるのは民間人からの電話と立ち上る煙くらいだから、情報は遅くて粗い。…それに、誰も報告していない群れが一つある。

### sd_b_few

- **Before:** Two groups got through, each of company strength.  
  浸透したのは、二群。それぞれ中隊規模だ。
- **After:** Two groups got through, each of them about company strength. (QC 9/10)  
  浸透したのは二群で、どちらも中隊規模だ。
- **Variant v2:** You're looking for two groups, both of them roughly company strength. (QC 7/10)  
  探すのは二群で、どちらも、およそ中隊規模だ。

### sd_b_many

- **Before:** Three or four smaller groups got through, spread out. More of them means more time finding them.  
  浸透したのは小規模な群れが三つから四つ。散らばっている。数が多い分、見つけるのに時間がかかる。
- **After:** Three or four smaller groups got through, and they've spread out, so with that many to track down, finding them all will take time. (QC 9.5/10)  
  浸透したのは小規模な群れが三つか四つで、散らばっている。数が多い分、見つけるのに時間がかかるぞ。
- **Variant v2:** This time it isn't one or two big groups but three or four small ones, scattered across the rear, and finding them all will take time. (QC 10/10)  
  今回は大きな群れではなく、小さな群れが三つか四つ、後方に散らばっている。全部見つけるには時間がかかるぞ。

### sd_b_big

- **Before:** Two groups got through. One of them is big, and has Grappler-class in it. Don't underestimate it.  
  浸透したのは、二群。うち一つは大きく、要撃級を含んでいる。侮るな。
- **After:** Two groups got through, and one of them is big, with Grappler-class in it, so don't underestimate it. (QC 10/10)  
  浸透したのは二群で、うち一つは大きく、要撃級を含んでいる。侮るな。
- **Variant v2:** There are two groups, but one of them is large and has Grappler-class with it. Don't take that one lightly. (QC 10/10)  
  群れは二つだが、一つは大きく、要撃級を連れている。そいつは、甘く見るな。

### sd_b_pad

- **Before:** You launch from the airfield. It's a long way out, and they keep walking the whole time.  
  基地から発進する。現場までは遠い。その間も、奴らは歩き続ける。
- **After:** You launch from the base. It's a long way out to the search area, and they keep walking the whole time you're in the air. (QC 10/10)  
  発進は基地からだ。現場までは遠く、その間も奴らは歩き続ける。
- **Variant v2:** You'll go from the base, which puts you a long way from the breach, and every minute you spend getting there is a minute they spend walking. (QC 10/10)  
  基地から出るから、突破口までは遠い。そこへ向かう一分ごとに、奴らも一分歩くということだ。

### sd_b_farp

- **Before:** You launch from the FARP, close to the breach. The hunt starts the moment you're up.  
  前進補給点から発進する。突破口に近い。上がった瞬間から、狩りが始まる。
- **After:** You launch from the FARP, close to the breach, so the hunt starts the moment you're up. (QC 10/10)  
  発進は、突破口に近い前進補給点からだ。上がった瞬間から、狩りが始まる。
- **Variant v2:** You'll go from the forward point right by the breach. There's hardly any transit: the hunt begins as soon as you're airborne. (QC 10/10)  
  突破口のすぐそばの前進補給点から出る。移動の時間は、ほとんどない。上がったら、すぐに狩りだ。

### sd_b_post

- **Before:** You launch from the forward post, on the breach's flank. Let's hope they didn't come through on the far side.  
  前線補給所から発進する。突破口の側面だ。奴らが反対側から来ていなければいいが。
- **After:** You launch from the forward post on the breach's flank. Let's hope they didn't come through on the far side. (QC 10/10)  
  発進は、突破口の側面にある前線補給所からだ。奴らが反対側から抜けていなければいいが。
- **Variant v2:** You'll go from the forward post out on the breach's flank. That's quick if they went your way, and a long chase if they went the other. (QC 7/10)  
  突破口の側面の前線補給所から出る。奴らがこちら側へ来ていれば早いが、反対側なら長い追跡になる。

### sd_b_rules

- **Before:** A group isn't on the map until someone sees it. A report is only a lead: they keep walking. ...Split the flight and you search faster. But one machine that runs into a group alone dies. That call is yours.  
  群れは、誰かが見つけるまで地図に載らない。報告は手掛かりに過ぎない。奴らは歩き続ける。…編隊を分ければ早く探せる。だが単機で群れと出くわせば、死ぬ。判断は任せる。
- **After:** A group isn't on the map until somebody sees it, and a report is only a lead, because they keep walking. ...You'll search faster if you split the flight, but a lone machine that runs into a group won't survive. That call is yours. (QC 10/10)  
  群れは誰かが見つけるまで地図に載らないし、報告も手掛かりに過ぎない。奴らは歩き続けるからな。…編隊を分ければ早く探せるが、単機で群れと出くわせば死ぬ。その判断は任せる。
- **Variant v2:** Remember how this works: nothing goes on the map until someone has seen it, and by the time you get there, it will have moved on. ...Splitting up covers more ground, but a lone machine that finds a group doesn't come back. You decide. (QC 10/10)  
  やり方を忘れるな。誰かが見るまで、地図には何も載らない。そして着く頃には、奴らはもう移動している。…分かれれば広く探せるが、群れを見つけた単機は、帰ってこない。決めるのは、お前たちだ。

### sd_b_fuel

- **Before:** One tank of propellant, no resupply. The same for ammunition. Run dry, and what's left is the army's job.  
  推進剤は一回分、補給はない。弾薬も同じだ。撃ち尽くせば、残りは陸軍の仕事になる。
- **After:** You have one tank of propellant and no resupply, and the same goes for ammunition. Run dry, and whatever's left becomes the army's job. (QC 10/10)  
  推進剤は一回分で補給はなく、弾薬も同じだ。撃ち尽くせば、残りは陸軍の仕事になる。
- **Variant v2:** It's one tank and one load, with nothing coming up behind you. When you're out, you're out, and the army deals with whatever's left. (QC 10/10)  
  推進剤も弾も一回分で、後から届くものはない。尽きたら、そこまでだ。残りは陸軍が片付ける。

### sd_b_close

- **Before:** Find them and kill them before they reach the towns. That's all.  
  奴らが町に着く前に、見つけ出して殺せ。以上だ。
- **After:** Find them and kill them before they reach the towns. That's all. (QC 7/10)  
  奴らが町に着く前に、見つけ出して殺せ。以上だ。
- **Variant v2:** Get to them before they get to the towns. That's all. (QC 10/10)  
  奴らが町に着く前に、こちらが奴らに追いつけ。以上だ。

### cw_b_open

- **Before:** Eyes front. Today I'm flying with you. The line has asked for TSF, and I'm not sending you out there alone.  
  はい、注目。今日は私も一緒に飛ぶわ。防衛線が戦術機を要請してきた。あなたたちだけを行かせるつもりはない。
- **After:** Eyes front, everyone. The line has asked for TSF support, and I'm not sending you out there alone, so today I'm flying with you. (QC 8/10)  
  はい、注目。防衛線が戦術機の支援を要請してきたわ。あなたたちだけを行かせるつもりはないから、今日は私も一緒に飛ぶ。
- **Variant v2:** Alright, listen up. The army's asked for TSF on the line today, and I'll be flying it with you, so you'll have me beside you from start to finish. (QC 10/10)  
  さあ、聞いて。今日は陸軍が、防衛線に戦術機を求めてきたの。私も一緒に飛ぶから、最初から最後まで、あなたたちの隣にいるわ。

### cw_b_pad

- **Before:** We launch from the airfield. It's a long run on the deck, so mind your propellant.  
  出撃は飛行場から。地を這っての長い移動になる。推進剤には気をつけて。
- **After:** We launch from the airfield, and it's a long run on the deck, so mind your propellant. (QC 9/10)  
  出撃は飛行場から。地を這っての長い移動になるから、推進剤には気をつけて。
- **Variant v2:** We're going from the airfield, which means a long run on the deck, so go easy on your propellant until we're there. (QC 9/10)  
  飛行場から出るから、地を這っての長い移動になるわ。着くまでは、推進剤を大事にしてね。

### cw_b_farp

- **Before:** We go from the forward refuelling point. It's close: the tanks will still be full over the line.  
  出撃は前進補給点から。すぐ近くよ。防衛線の上でも、タンクは満タンのまま。
- **After:** We go from the forward refuelling point. It's close, so the tanks will still be full over the line. (QC 10/10)  
  出撃は前進補給点から。すぐ近くだから、防衛線の上でもタンクは満タンのままよ。
- **Variant v2:** We'll launch from the forward point, and it's close enough that we'll still have full tanks over the line. Let's not waste them. (QC 10/10)  
  前進補給点から出るわ。近いから、防衛線の上でもタンクは満タンのはず。無駄にしないでね。

### cw_b_patrol

- **Before:** When the call comes, we'll already be patrolling the line, so the tanks won't be full. Don't waste it.  
  要請が来る時、私たちはもう防衛線を巡回中。推進剤は満タンじゃない。無駄にしないで。
- **After:** When the call comes, we'll already be patrolling the line, so the tanks won't be full. Don't waste what's left. (QC 9/10)  
  要請が来る頃には、私たちはもう防衛線を巡回中だから、推進剤は満タンじゃない。無駄にしないで。
- **Variant v2:** We'll already be up on patrol when the call comes in, so we'll have burned some propellant by then. Make the rest of it count. (QC 10/10)  
  要請が来る頃には、もう巡回で飛んでいるから、推進剤は少し減っているはず。残りを、大事に使って。

### cw_b_charge

- **Before:** The seismic says a Destroyer-class charge is forming up. It comes from here, at this sector. It does not reach the trench.  
  震動計によると、突撃級の突撃が集結している。ここから、この区画へ来る。塹壕には、絶対に届かせない。
- **After:** The seismic readings show a Destroyer-class charge forming up against this sector, and we are not letting it reach the trench. Understood? (QC 9/10)  
  震動計によると、突撃級が突撃に向けて集結していて、この区画を狙ってくるわ。塹壕には絶対に届かせない。いいわね？
- **Variant v2:** There's a Destroyer-class charge massing in front of this sector; the seismic sensors have been picking it up all morning. Our job is to make sure it never reaches the trench. (QC 10/10)  
  この区画の正面に、突撃級が集まっているの。震動計が、朝からずっと拾っているわ。私たちの仕事は、それを塹壕に届かせないこと。

### cw_b_probe

- **Before:** A probe is hitting the line. The army should hold it, but we're cleared to help push it back. We fight beside them, not over their heads.  
  威力偵察が防衛線を叩いている。陸軍は持ちこたえるはずだけど、押し返す支援を許可されたわ。彼らの頭の上じゃなく、隣で戦う。
- **After:** A probe is hitting the line. The army should be able to hold it, but we're cleared to help push it back, and we fight beside them, not over their heads. (QC 10/10)  
  威力偵察が防衛線を叩いている。陸軍は持ちこたえるはずだけど、押し返す支援を許可されたわ。彼らの頭の上じゃなく、隣で戦う。
- **Variant v2:** The BETA are probing the line right now. The army can probably hold on its own, but we've been cleared to help push them back, so we get down beside them and fight with them. (QC 9/10)  
  今、BETAが防衛線を探りに来ているわ。陸軍だけでも持ちこたえられるはずだけど、押し返す手伝いを許可された。だから私たちは、彼らの隣に降りて一緒に戦うの。

### cw_b_lasers

- **Before:** Laser-class are moving up behind the BETA. If they take the high ground, the line loses the sky. A small Laserjagd: low, fast, and every one of them dies.  
  BETAの後方で、レーザー級が前進している。高地を取られたら、防衛線は空を失う。小さなレーザーヤークトよ。低く、速く、一体残らず。
- **After:** Laser-class are moving up behind the main BETA group, and if they reach the high ground, the line loses the sky. So it's a small Laserjagd: we go in low and fast, and kill every one of them. (QC 10/10)  
  BETA群の後方から、レーザー級が前進しているわ。高地を取られたら、防衛線は空を失う。だから小さなレーザーヤークトよ。低く、速く入って、一体残らず潰す。
- **Variant v2:** There are Laser-class coming up behind the herd, heading for the high ground. If they get there, the line loses its sky, so we catch them first: low, fast, and none of them left standing. (QC 9/10)  
  群れの後ろから、レーザー級が高地へ向かっているの。そこを取られたら、防衛線は空を失う。だから先に捕まえるわ。低く、速く、一体も残さずに。

### cw_b_rules

- **Before:** Today's rules. I lead. If my machine gets badly hurt, I'll order the recall, and every one of you comes home with me. No arguments.  
  今日のルール。先頭は私。私の機体がひどくやられたら、撤退を命じる。その時は全員、私と一緒に帰る。反論は聞かないわ。
- **After:** Here are today's rules: I lead, and if my machine is badly damaged, I'll order a withdrawal. When I do, every one of you comes home with me. No arguments. (QC 10/10)  
  今日のルールを言っておくわ。先頭は私。私の機体がひどくやられたら撤退を命じるから、その時は全員、私と一緒に帰る。反論は聞かないわよ。
- **Variant v2:** I lead, and there's one rule that isn't up for debate: if my machine takes a bad hit, I'll order a withdrawal, and all of you come home with me. (QC 9/10)  
  先頭は私。それと、議論の余地のないルールが一つ。私の機体がひどくやられたら撤退を命じるから、その時は全員、私と一緒に帰ること。

### cw_b_fuel

- **Before:** One tank, no resupply. Bingo is called on the lowest tank in the flight.  
  推進剤は一本、補給はなし。ビンゴは、小隊で一番少ない機体で判断する。
- **After:** We've each got one tank and there's no resupply, and bingo is called on whoever's lowest in the flight. (QC 9/10)  
  推進剤は一本ずつで、補給はなし。ビンゴは、小隊で一番少ない機体で判断するわ。
- **Variant v2:** Watch your propellant: there's no resupply, and when the lowest tank in the flight hits bingo, we all go home. (QC 10/10)  
  推進剤に気をつけて。補給はないし、小隊で一番少ない機体がビンゴになったら、全員で帰るわ。

### cw_b_close

- **Before:** That's all. Stay close to me, and we all come home.  
  以上。私から離れないで。そうすれば、全員で帰れるわ。
- **After:** That's all. Stay close to me, and we all come home. (QC 10/10)  
  以上。私から離れないで。そうすれば、全員で帰れるわ。
- **Variant v2:** That's everything. Stay on my wing, and we'll all be back in this room when it's over. (QC 7/10)  
  以上よ。私の隣を離れないで。そうすれば、みんなでこの部屋に戻ってこられる。

### ml_b1

- **Before:** Eyes front. Today you walk the Minamida Line. Rookie: as of today, you're one of mine.  
  はい、注目。今日は南田防衛線の巡回よ。新人、今日からあなたも私の小隊。
- **After:** Eyes front, everyone. Today we're walking the Minamida Line, and, rookie, as of today you're one of mine. (QC 9/10)  
  はい、注目。今日は南田防衛線の巡回よ。それと新人、今日からあなたも、私の小隊の一員だからね。

### ml_b2

- **Before:** Four kilometres of trench across the valley mouth, dug by the army after Nakamura fell. Major Oba's 2nd Battalion holds it.  
  ナカムラが落ちてから陸軍が掘った、谷の出口を塞ぐ四キロの塹壕。守っているのは大庭少佐の第二大隊。
- **After:** The Minamida Line is a four-kilometre trench the army dug across the mouth of the valley after Nakamura fell, and Major Oba's 2nd Battalion holds it. (QC 9/10)  
  南田防衛線は、ナカムラが落ちてから陸軍が谷の出口に掘った、四キロの塹壕よ。そこを守っているのが、大庭少佐の第二大隊。

### ml_b3

- **Before:** West anchor, the road, the east strongpoint, then overwatch on the high ground at the east end. The Okumura Laser-class group is twenty kilometres north: even over the line the ceiling is only about a hundred metres. Fly low.  
  西の錨点から道路、東の拠点、最後に東の高台で待機。奥村のレーザー級は北に二十キロ。線の上でも照射限界は百メートル前後よ。低く飛びなさい。
- **After:** We go from the west anchor to the road, then the east strongpoint, and finish on overwatch on the high ground at the east end. The Okumura Laser-class group is twenty kilometres north, so even over the line the ceiling is only about a hundred metres. Fly low. (QC 8/10)  
  順番は西の錨点、道路、東の拠点で、最後は東の端の高台で待機するわ。奥村のレーザー級の群れは北に二十キロだから、線の上でも照射限界は百メートル前後しかない。低く飛びなさい。

### ml_b4

- **Before:** Seismic has movement to the north. Expect a light probe. Probes are the army's job. Nobody engages until I say so.  
  北で震動反応が出ている。小規模な偵察の群れが来るかもしれない。偵察は陸軍の仕事。私が言うまで、手は出さないこと。
- **After:** Seismic sensors are picking up movement to the north, so expect a light probe. Probes are the army's job, though, and nobody engages until I say so. (QC 10/10)  
  北で震動反応が出ているから、小規模な偵察の群れが来るかもしれない。でも、偵察を相手にするのは陸軍の仕事よ。私が言うまで、誰も手を出さないこと。

### ml_b5

- **Before:** That's all. We'll be home by lunch. Off you go, my precious pilots.  
  以上。昼までには帰るわよ。行ってらっしゃい、私の大事なパイロットたち。
- **After:** That's all. We'll be home by lunch. Off you go, my precious pilots. (QC 9/10)  
  以上。昼までには帰るわよ。行ってらっしゃい、私の大事なパイロットたち。

## Radio subtitles (English only)

- `st_sj_cp_launch_pad` (radio_lines_sortie.json): "You're cleared. Thirteen kilometres to the line, NOE all the way. Don't waste propellant." -> "You're cleared to launch. It's thirteen kilometres to the line and NOE all the way, so don't waste your propellant."
- `st_sj_cp_launch_pad_g` (radio_lines_sortie.json): "You're cleared. It's a long way to the line, NOE all the way. Don't waste propellant." -> "You're cleared to launch. It's a long way to the line and NOE all the way, so don't waste your propellant."
- `st_sj_cp_push` (radio_lines_sortie.json): "Advance waves ahead. Minimum engagement. Punch through and keep moving." -> "There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving."
- `st_sj_cp_sat_exact` (radio_lines_sortie.json): "Satellite fix is in: exact. Three groups, twelve Laser-class. Sending the coordinates now." -> "The satellite fix is in, and it's exact: three groups, twelve Laser-class. I'm sending you the coordinates now."
- `st_sj_cp_sat_exact_8` (radio_lines_sortie.json): "Satellite fix is in: exact. Two groups, eight Laser-class. Sending the coordinates now." -> "The satellite fix is in, and it's exact: two groups, eight Laser-class. I'm sending you the coordinates now."
- `st_sj_cp_sat_vague` (radio_lines_sortie.json): "The satellite only got a smudge. Sending you a search area: they're somewhere in it. Find them by eye." -> "The satellite's analysis is poor, so I'm sending you a search area. They're somewhere inside it: find them by eye."
- `st_sj_cp_sat_late` (radio_lines_sortie.json): "Second pass got an exact fix. Sending it now. Sorry it's late." -> "The second pass got an exact fix, and I'm sending it to you now. Sorry it's late."
- `st_sj_cp_sat_none` (radio_lines_sortie.json): "The satellite couldn't find them. Position unknown. ...You'll have to find them yourselves." -> "The satellite couldn't pick up the Laser-class, so their position is unknown. ...You'll have to find them yourselves."
- `st_sj_cp_firemission` (radio_lines_sortie.json): "Fire mission on the Laser-class wave. Thirty seconds to splash. Hold short and stay low." -> "Fire mission starting on the Laser-class wave, thirty seconds to splash. Hold short and stay low."
- `st_sj_cp_firemission_al` (radio_lines_sortie.json): "Fire mission: AL rounds first, then high explosive. Thirty seconds to splash. Hold short." -> "Fire mission starting: AL rounds first, then high explosive, thirty seconds to splash. Hold short."
- `st_sj_cp_bombers` (radio_lines_sortie.json): "Bombers are inbound. Get south of the safe line. Don't get caught under them." -> "The bombers are starting their run. Fall back south of the safe line, and don't get caught in the strike."
- `st_sj_cp_relief_3` (radio_lines_sortie.json): "A relief flight is on its way. Three minutes out. Hold the line until they get there." -> "A relief flight is on its way, three minutes out. Hold the line until they get there."
- `st_sj_cp_relief_4` (radio_lines_sortie.json): "A relief flight is on its way. Four minutes out. Hold the line until they get there." -> "A relief flight is on its way, four minutes out. Hold the line until they get there."
- `st_sj_cp_relief_5` (radio_lines_sortie.json): "A relief flight is on its way. Five minutes out. Hold the line until they get there." -> "A relief flight is on its way, five minutes out. Hold the line until they get there."
- `st_sj_cp_relief_short` (radio_lines_sortie.json): "The relief flight lost a machine on the way in. Three are still coming." -> "The relief flight lost a machine on the way in, but the other three are still coming."
- `st_sj_cp_relief_none` (radio_lines_sortie.json): "There's no relief to send. Every flight is committed. Hold as long as you can." -> "There's no relief to send, because every flight is out. Hold on for as long as you can."
- `st_sj_cp_ack_rtb` (radio_lines_sortie.json): "Copy. Withdrawal approved. Bring them home." -> "Copy, withdrawal approved. Come on home."
- `st_sj_cp_grade_victory` (radio_lines_sortie.json): "Mission complete. No losses. ...Well done." -> "Mission complete, with no losses. ...Well done."
- `st_sj_cp_grade_victory_civ` (radio_lines_sortie.json): "Mission complete. All pilots back. ...We couldn't save them all. But well done." -> "Mission complete, and all units are back. ...We couldn't save them all, but well done."
- `st_sj_cp_grade_withdrawn` (radio_lines_sortie.json): "The mission failed. Withdrawal confirmed. ...There'll be another." -> "The mission has failed, and your withdrawal is confirmed. ...There'll be another."
- `st_sj_cp_grade_victory_bomb` (radio_lines_sortie.json): "Mission complete. The Laser-class are dead and the bombers did the rest. No losses. ...Well done." -> "Mission complete. The Laser-class have been wiped out, the bombers finished off the rest, and there were no losses. ...Well done."
- `st_sj_aa_cp_across` (radio_lines_sortie.json): "Survivors are back across the line. ...Bring them in." -> "The survivors are back across the line. ...Bring them in."
- `cp2` (radio_lines.json): "Advance waves ahead. Minimum engagement. Punch through and keep moving." -> "There are advance waves ahead of you. Keep the engagement to a minimum: punch through and keep moving."
- `ku_reset` (radio_lines.json): "Machine lost. Resetting. No rush. Again." -> "Machine lost, so I'm resetting it. There's no rush: try again."
- `ku_r_noe_0_2` (radio_lines.json): "NOE: Ctrl. Down on the deck." -> "NOE is Ctrl. Get right down, just off the ground."
- `ku_r_rifle_1_1` (radio_lines.json): "Shoot the targets. Left and right click. All of them." -> "Shoot the targets with the left and right click, all of them."
- `ku_look` (radio_lines.json): "First, look around. Mouse to turn. The whole machine turns with you, so it lags a little." -> "First, look around: the mouse turns you. The whole machine turns with you, so it lags a little."
- `ku_r_cannon_1_2` (radio_lines.json): "They're huge. Hard to miss. Fire." -> "The targets are huge. You can hardly miss, can you? Fire."
- `p1_s1_four` (radio_lines_prologue.json): "Four, Kirishima. First time in the seat. No rush. Just do as I say." -> "Four, Kirishima. Today's your first time in the seat, so don't rush: just do as I tell you."
- `p1_s1_hop` (radio_lines_prologue.json): "Space, once. A jump on the legs alone. Lightly!" -> "Press Space once, for a jump on the legs alone. Lightly!"
- `p1_s1_assist` (radio_lines_prologue.json): "X: terrain assist. A low hover that follows the ground. Fly it out to the marker on the range." -> "X is terrain assist: a low hover that follows the ground. Fly it out to the marker on the range."
- `p1_s1_zoom` (radio_lines_prologue.json): "Z: optical zoom. Each press goes closer. The Soldier-class six hundred metres out, see it? Shoot it." -> "Z is the optical zoom, and each press takes you closer. See the Soldier-class six hundred metres out? Shoot it."
- `p1_s1_he2` (radio_lines_prologue.json): "Six rounds, Ogata. Count them. When you're done, G again: back to the 36." -> "That's six rounds, Ogata, so count them. When you're done, press G again to go back to the 36."
- `p2_s1_teams` (radio_lines_prologue.json): "Teams. Ogata, Kurosawa, Iwasaki: Team Ogata. Asakura, Morishita, Fujimura, Kirishima: Team Asakura." -> "Here are the teams. Ogata, Kurosawa and Iwasaki, you're Team Ogata; Asakura, Morishita, Fujimura and Kirishima, you're Team Asakura."
- `p2_hit_s1` (radio_lines_prologue.json): "Four. I didn't see that. Once." -> "Four. I'll pretend I didn't see that, just this once."
- `tu2_s1_debrief` (radio_lines_tutorial.json): "All down. Nobody broke anything. ...Mostly." -> "Everyone's down, and nobody broke anything. ...Mostly."
- `tu2_s1_midori` (radio_lines_tutorial.json): "Midori, passed. We turn at Bravo. And the way home is... a little special." -> "Midori's passed, and we turn at Bravo. And the way home is... a little special."
- `st_rf_cp_launch` (radio_lines_refugee.json): "You're cleared. A town is evacuating. Keep the BETA out of it until the people are clear." -> "You're cleared to launch. The town's evacuation has begun, so keep the BETA out until the residents are clear."
- `st_rf_cp_update` (radio_lines_refugee.json): "CP to all units. We've reached the town's evacuation control. The first buses are already out. Hurry." -> "CP to all units. We've got through to the town's evacuation control, and the first buses are already out. Hurry."
- `st_rf_cp_station` (radio_lines_refugee.json): "CP to all units. Seismic contact: they're coming. I'm starting the evacuation. Take your positions." -> "CP to all units. We have seismic contact, so they're coming. I'm starting the evacuation: take your positions."
- `st_rf_cp_town` (radio_lines_refugee.json): "Hold the town until the evacuation's done. Get as many out as you can. That's the job today." -> "Hold the town until the evacuation's done, and get as many people out as you can. That's the job today."
- `st_rf_cp_alone` (radio_lines_refugee.json): "There's no support. The army and the guns have pulled south. You're all that town has." -> "There's no support: the army and the guns have pulled back south, so you're all that town has."
- `st_rf_cp_fb_hold` (radio_lines_refugee.json): "Hold two more minutes. That gets the last convoys out. Then you fall back." -> "Hold for two more minutes. That'll get the last convoy out, and then you fall back."
- `st_cw_amb_cp_reserve` (radio_lines_captain.json): "CP to all. Heavy pressure on the sector. Reserves are moving up: hold on." -> "CP to all. The sector's under heavy pressure, but the reserves are moving up, so hold on."
- `st_cw_amb_cp_quiet` (radio_lines_captain.json): "The neighbouring sectors are quiet. Everything that's coming is coming at you." -> "The neighbouring sectors are quiet, so everything that's coming is coming at you."
- `st_cw_amb_cp_last` (radio_lines_captain.json): "Seismic shows nothing more behind them. What's in front of you is all of it." -> "The seismic readings show nothing following them: what's in front of you is all of it."
- `st_ow_cp_across_shiden` (radio_lines_otherwing.json): "Shiden Flight is across the line on your flank. They're hunting the Laser-class on their own." -> "Shiden Flight is across the line on your flank, and they'll hunt the Laser-class on their own."
- `st_ow_cp_across_oboro` (radio_lines_otherwing.json): "Oboro Flight is across the line on your flank. They're hunting the Laser-class on their own." -> "Oboro Flight is across the line on your flank, and they'll hunt the Laser-class on their own."
- `st_ow_cp_pinned_shiden` (radio_lines_otherwing.json): "Shiden's pinned down. They can't get through, they're breaking off. Their groups are yours now." -> "Shiden's pinned down and can't get through, so they're breaking off. Their groups are yours now."
- `st_ow_cp_pinned_oboro` (radio_lines_otherwing.json): "Oboro's pinned down. They can't get through, they're breaking off. Their groups are yours now." -> "Oboro's pinned down and can't get through, so they're breaking off. Their groups are yours now."
- `st_ow_cp_broken_shiden` (radio_lines_otherwing.json): "Shiden's taken too many losses. They're pulling out. Their groups are yours now." -> "Shiden's taken too many losses and they're pulling out, so their groups are yours now."
- `st_ow_cp_broken_oboro` (radio_lines_otherwing.json): "Oboro's taken too many losses. They're pulling out. Their groups are yours now." -> "Oboro's taken too many losses and they're pulling out, so their groups are yours now."

## QC

182 pieces recorded (every rewritten piece and variant, 42 of them flight-named openers), in 10
one-take sessions plus three pickup sessions (docs/voices.md). Piece QC (onetake_pieceqc.mjs) rejected
12 first takes for misreadings (両方, 砲は, 潰し, 生きている, 期限, 補給所, 補給の間, ひどく); their `say`
readings were fixed and they were re-read. Clip QC (clip_qc.mjs, one fresh listen per clip) on the
installed set: mean 9.6/10 (132 at 10, 42 at 9-9.5, 7 at 7-8). Its rejects (高地, 低く, 北 misheard; three
reads it found choppy: sd_b_poor, sj_b_open_viper, sj_b_open_halberd) were re-recorded and pass at 9-10.
Its one remaining reject, rf_b_last ("truncates after 防衛線"), is a false alarm: a blind ElevenLabs
transcription of the installed file has the whole sentence (最後の車列が残りを全員乗せる。お前たちはそれを防衛線まで送り届けろ。).

## Reviewed and left as they were

- Tachibana's story and prologue briefings (hb*, fb*, tb*, pb*), Kurenai's simulator slides (tr1-3) and
  her welcomes: already whole, natural sentences.
- Col. Kuze's refusals in Story Missions 1 and 2 (st_hq_deny1, st_hq_expend, st_hq_court, st_ml_hq_deny):
  curt on purpose, a cold superior refusing over the radio.
- Combat barks (the SL, the wing, the army in contact, the screams): short and urgent by design.
- The retired missions' lines (b*, o*, p*, lj_b*, op_*, lj_cp_*): only a debug scene plays them.
- The flight-2 radio log (data/two_flight_wing.json "log"): radio economy; two lines joined up.
- The older generators (gen_snd_lines.py, gen_refugee_lines.py, gen_captain_lines.py) no longer overwrite
  existing briefing pieces, and their copies of the fixed radio subtitles were updated to match.
