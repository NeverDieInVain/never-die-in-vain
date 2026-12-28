import json
p = 'data/briefing_lines.json'
s = open(p, encoding='utf-8').read()
d = json.loads(s)
T = "[cold] [curt] [stern]"
NEW = [
    ("sj_b_open", T, "タカ小隊。レーザーヤークトだ。目標は北のレーザー級の群れ。お前たちが潰す。", "Taka Flight. A Laserjagd. The target: the Laser-class wave up north. You're the ones who kill it."),
    ("sj_b_sat", "[cold] [curt]", "標準手順通り、進出中に衛星が位置を特定する。正確な座標は飛行中に送る。", "Standard procedure: the satellite fixes their position while you're on the way in. Exact coordinates come to you in flight."),
    ("sj_b_pad", T, "発進は前進飛行場。前線まで十三キロ、NOEだ。着く前に推進剤を使い果たすな。", "You launch from the forward airfield. Thirteen kilometres to the line, NOE. Don't burn your propellant before you get there."),
    ("sj_b_post", T, "西の稜線、五一二高地の補給所から出る。距離は短いが、稜線の上はレーザー級から見える。すぐに谷へ降りろ。", "You go from the Hill 512 post on the western ridge. A short run, but the Laser-class can see that ridge. Get down into the valley at once."),
    ("sj_b_farp", "[cold] [curt]", "上山の前進補給点から出る。前線までは目と鼻の先だ。満タンで線を越えられる。", "You go from the forward point at Kamiyama. The line is right there: you'll cross it with full tanks."),
    ("sj_b_quiet", T, "中村防衛線は今のところ静かだ。地震計は動いている。陸軍は待っている。お前たちは止まらずに越えろ。", "The Nakamura Line is quiet for now. The seismic is moving. The army is waiting for it. You go over them and you don't stop."),
    ("sj_b_engaged", "[cold] [curt] [urgent]", "中村防衛線は現在、交戦中だ。鉄条網の前まで来ている。上を越えて行け。陸軍の戦いは陸軍のものだ。", "The Nakamura Line is under attack as we speak. They're at the wire. You go over the top of it. The army's fight is the army's."),
    ("sj_b_push1", T, "線の向こうはBETAの土地だ。前衛の群れが一つ。突き抜けろ。相手にするな。", "Past the line is their country. One advance wave. Punch through it. Don't stop to fight it."),
    ("sj_b_push2", T, "線の向こうはBETAの土地だ。前衛の群れが二つ。突き抜けろ。弾はレーザー級のために取っておけ。", "Past the line is their country. Two advance waves. Punch through. Save your rounds for the Laser-class."),
    ("sj_b_push3", "[cold] [curt] [grim]", "前衛の群れが三つ。楽な道はない。突き抜けろ。止まった機体は置いていく。", "Three advance waves. There is no easy way. Punch through. A machine that stops gets left behind."),
    ("sj_b_noguns", "[cold] [curt] [grim]", "砲兵の支援はない。軍団の砲は別の区域に回された。お前たちだけで行け。", "No artillery. The corps guns have been sent to another sector. You go in alone."),
    ("sj_b_guns", T, "軍団砲兵がレーザー級の群れに射撃する。砲弾の大半は撃ち落とされるだろう。撃った直後、奴らは再充填が要る。その隙に入れ。", "Corps artillery fires on the Laser-class wave. Most of the shells will be burned out of the sky. After they fire they have to recharge. That's when you go in."),
    ("sj_b_al", T, "まずAL弾で奴らの目を潰し、続いて榴弾を撃ち込む。雲の下では照射限界が上がる。長くは持たん。", "AL rounds first to blind them, then the high explosive. Under the cloud the ceiling rises. It won't last."),
    ("sj_b_noal", "[cold] [curt] [dismissive]", "AL弾は使えん。下は県の農地だ。重金属を撒く許可は出ない。…榴弾だけで行く。", "No AL rounds. That's the prefecture's farmland down there: no permission to spread heavy metals over it. ...HE only."),
    ("sj_b_kill", T, "跳躍モードで群れに入り、レーザー級を全て潰せ。一体残れば空は閉じたままだ。", "Jump mode into the herds and kill every Laser-class. Leave one and the sky stays shut."),
    ("sj_b_bomb", T, "レーザー級を潰したら爆撃機が来る。安全線の南まで下がれ。遅れた者は爆弾の下だ。", "When the Laser-class are dead, the bombers come. Get south of the safe line. Anyone late is under the bombs."),
    ("sj_b_hold", "[cold] [curt] [grim]", "爆撃機は出ない。レーザー級を潰したら防衛線まで戻り、交代が来るまで陣地を守れ。", "No bombers. When the Laser-class are dead you fall back to the line and hold a position until you're relieved."),
    ("sj_b_fuel", "[cold] [curt]", "補給はない。推進剤も弾も一回分だ。尽きたら撤退だ。編隊長の判断に従え。", "No resupply. One tank, one load. When it's gone, you withdraw: your flight leader makes that call."),
    ("sj_b_close", "[cold] [curt]", "以上だ。行け。", "That's all. Go."),
    ("sj_b_pad_g", T, "発進は後方の飛行場。前線まで長い距離をNOEで行く。着く前に推進剤を使い果たすな。", "You launch from the airfield in the rear. A long way to the line, NOE. Don't burn your propellant before you get there."),
    ("sj_b_post_g", T, "高地の補給所から出る。距離は短いが、あの高さはレーザー級から見える。すぐに低く降りろ。", "You go from the hilltop resupply post. A short run, but the Laser-class can see that high ground. Get low at once."),
    ("sj_b_farp_g", "[cold] [curt]", "前進補給点から出る。前線までは目と鼻の先だ。満タンで線を越えられる。", "You go from the forward point. The line is right there: you'll cross it with full tanks."),
    ("sj_b_quiet_g", T, "前線は今のところ静かだ。地震計は動いている。陸軍は待っている。お前たちは止まらずに越えろ。", "The line is quiet for now. The seismic is moving. The army is waiting for it. You go over them and you don't stop."),
    ("sj_b_engaged_g", "[cold] [curt] [urgent]", "前線は現在、交戦中だ。鉄条網の前まで来ている。上を越えて行け。陸軍の戦いは陸軍のものだ。", "The line is under attack as we speak. They're at the wire. You go over the top of it. The army's fight is the army's."),
]
ids = {l["id"] for l in d["lines"]}
for i, tags, ja, en in NEW:
    if i in ids:
        continue
    d["lines"].append({"id": i, "speaker": "HQ", "tags": tags, "ja": ja, "en": en})
open(p, 'w', encoding='utf-8', newline='\n').write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")
print("ok")
