class_name WardrobeTest
extends RefCounted
## OBSOLETE 2026-11-03: tests the old pixel-head catalogue (now data/cosmetics.json, mothballed) in the old lounge; the
## wardrobe is the Set 4 models' now (data/wardrobe.json, scripts/cosmetics.gd).
## --lounge-test-wardrobe=DIR (lounge.gd): the WARDROBE end to end, on the TEST saves (Pilots: any
## --lounge-test* flag). Prints WARDROBE TEST PASS / FAIL lines, the debrief roll distribution per
## DIFFICULTY and mission status, and WARDROBE TEST ALL PASS / SOME FAILED; shots lounge_wardrobe_*.png.
##   1. grants a set of unlocks into the test account
##   2. walks up to the terminal in the quarters, E opens it; equips an item in every slot (and is refused
##      a locked one), APPLY: the account's loadout, the pilot's look, the lounge chibi (overlay layers, the
##      hat's clip, the cosmetic hairstyle's atlas row and fx, the 3D items) all have it
##   3. every head type wears it (the overlay fitted to each head class; hair only on a human head)
##   4. simulated debrief rolls for every tier x grade (pure: nothing granted), then a real one, a story
##      signature (first time only), the card coupling
##   5. the pilot dies (Pilots.finish_mission): the successor still has every unlock and wears the loadout

const SET := ["cos:hair_flame", "cos:hair_braid", "cos:hat_helmet", "cos:hat_crown", "cos:eye_aviators", "cos:eye_visor",
	"cos:face_oni", "cos:face_camo", "cos:acc_mantle", "cos:acc_redscarf", "cos:aura_orbitals", "cos:aura_halo", "cos:aura_fireflies"]


static func steps(L) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var ok := [true]
	var check := func(what: String, good: bool): print("WARDROBE TEST %s: %s" % ["PASS" if good else "FAIL", what]); ok[0] = ok[0] and good
	var w := [null]
	var chibi := func() -> Chibi: return (L.me as ChibiSprite).chibi
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		var n := 0
		for u in SET:
			if Pilots.grant_unlock(u, "test"):
				n += 1
		check.call("granted %d unlocks into the test account (%s)" % [n, Pilots.ACCOUNT_FILE], n == SET.size() and Pilots.ACCOUNT_FILE.contains("test_"))
		check.call("a locked item is not owned, a starter is", not Cosmetics.owned("hat_tophat") and Cosmetics.owned("hat_forage"))
		var keep_lo = Pilots.account.get("wardrobe", {})
		Pilots.account["wardrobe"] = {"acc": "acc_headset", "hat": "hat_forage"}  # a save from before the headset was retired
		check.call("a retired item (the Comms Headset) in an old loadout is ignored", Cosmetics.loadout() == {"hat": "hat_forage"}
			and Cosmetics.item("acc_headset").is_empty() and Cosmetics.layers({"cos": {"acc": "acc_headset"}}).is_empty())
		Pilots.account["wardrobe"] = keep_lo
		var wa := "lounge" if L.MAPS["lounge"].get("wardrobe", Vector2.INF) != Vector2.INF else "quarters"  # (the original hub: in the quarters corridor)
		L._go_area(wa, L.MAPS[wa]["wardrobe"])
		L.me.facing = PI)
	at.call(0.8, func(): L._shot("wardrobe_terminal"))
	at.call(0.1, func():
		L._interactions()
		check.call("the prompt at the terminal: '%s'" % L._interact.get("text", "-"), String(L._interact.get("text", "")).contains("WARDROBE"))
		w[0] = L._open_wardrobe()
		check.call("E opens the WARDROBE", L.panel != null and L.panel.has_meta("wardrobe")))
	at.call(0.5, func(): L._shot("wardrobe_panel_hat"))
	var picks := {"hair": "hair_flame", "hat": "hat_helmet", "eyes": "eye_aviators", "face": "face_camo", "acc": "acc_mantle", "aura": "aura_orbitals"}
	for slot in picks:
		at.call(0.25, func():
			var wd: Wardrobe = w[0]
			wd.select_slot(slot)
			wd.pick(picks[slot])
			check.call("equip %s in %s (draft %s)" % [picks[slot], slot, wd.draft.get(slot, "-")], wd.draft.get(slot, "") == picks[slot])
			L._shot("wardrobe_panel_%s" % slot))
	at.call(0.25, func():
		var wd: Wardrobe = w[0]
		wd.select_slot("hat")
		wd.pick("hat_tophat")  # locked
		check.call("a locked pick is refused (hat still %s)" % wd.draft.get("hat", "-"), wd.draft.get("hat", "") == "hat_helmet")
		wd.apply())
	at.call(0.4, func():
		var lo := Cosmetics.loadout()
		check.call("APPLY saved the account's loadout %s" % JSON.stringify(lo), lo.size() == 6 and FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE).contains("hat_helmet"))
		var cos: Dictionary = Pilots.me["look"].get("cos", {})
		check.call("... and the pilot wears it (look.cos %s)" % JSON.stringify(cos), cos == lo)
		var ch: Chibi = chibi.call()
		var ids: Array = ch._cos_layers.map(func(l): return l["id"])
		check.call("the lounge chibi's overlay layers %s (hat, eyewear, face; one quad)" % [ids], ids == ["face_camo", "eye_aviators", "hat_helmet"] and ch._cos_quad != null)
		check.call("the helmet clips the hair (entry %d)" % ch._cos_clip, ch._cos_clip >= 0)
		var hi := Cosmetics.hair_info(ch.look)
		var mat: ShaderMaterial = ch._ph_front.material_override
		check.call("the cosmetic hairstyle: row %d of the hair atlas, fx %d" % [ch._ph_row, int(mat.get_shader_parameter("hair_fx"))],
			not hi.is_empty() and ch._ph_row == int(hi["row"]) and mat.get_shader_parameter("atlas") == Cosmetics.hair_texture() and int(mat.get_shader_parameter("hair_fx")) == 1)
		var names := []
		for n in ch.find_children("cos_*", "", true, false):
			names.append(String(n.name))
		check.call("the 3D items on the body %s" % [names], "cos_mantle" in names and "cos_orbitals" in names)
		check.call("the lounge hello carries it (others see it)", (L._hello_data()["look"] as Dictionary).get("cos", {}) == lo))
	at.call(0.2, func():
		var wd: Wardrobe = w[0]
		wd.select_slot("hat"); wd.pick("hat_crown")
		wd.select_slot("aura"); wd.pick("aura_halo")
		wd.select_slot("hair"); wd.pick("hair_braid")
		wd.apply()
		var ch: Chibi = chibi.call()
		check.call("crown + halo: the crown clips the hair under it (tall hair no longer pokes through), halo on top (%s)" % [ch._cos_layers.map(func(l): return l["id"])],
			ch._cos_clip >= 0 and ch._cos_layers[-1]["id"] == "aura_halo")
		# (the bug the Developer saw: both quads are transparent and the distance sort drew the overlay BEHIND the
		# head, so eyewear and face items never showed; the overlay must draw after the head)
		var pr_cos: int = (ch._cos_quad.material_override as ShaderMaterial).render_priority
		var pr_head: int = (ch._ph_front.material_override as ShaderMaterial).render_priority
		check.call("the overlay draws over the head (render priority %d > %d)" % [pr_cos, pr_head], pr_cos > pr_head))
	at.call(0.4, func(): L._shot("wardrobe_crown_halo"); L._close_panel())
	# every head type
	at.call(0.2, func():
		for hk in Chibi.HEADS:
			for body in ["female", "male"]:
				var lk := {"head": hk, "body": body, "hair_style": 1, "cos": Cosmetics.loadout()}
				var ch := Chibi.new()
				ch.setup(lk)
				var ls := Cosmetics.layers(lk)
				var cls := Cosmetics.head_class(lk)
				var hair := Cosmetics.hair_info(lk)
				var good: bool = ls.size() == 4 and (hair.is_empty() == (hk != "human"))
				check.call("%s %s (class %s): %d layers, hair %s, %d tris" % [hk, body, cls, ls.size(), "row %d" % hair["row"] if not hair.is_empty() else "kept own", ch.tri_count], good)
				ch.free())
	# the debrief rolls
	at.call(0.2, func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 1234
		var none := {"__": true}  # (owns nothing: every roll a fresh account's)
		for tier in Cosmetics.ROLL_TIERS:
			for grade in [MissionStatus.VICTORY, MissionStatus.PYRRHIC, MissionStatus.WITHDRAWN]:
				var cnt := {}
				var total := 0
				for k in 2000:
					for e in Cosmetics.roll(tier, grade, rng, none):
						var key := "%s %s" % [e["tier"], e["kind"]]
						cnt[key] = int(cnt.get(key, 0)) + 1
						total += 1
				var keys := cnt.keys()
				keys.sort()
				print("ROLLS %s TIER %-9s x2000 debriefs: %.2f per debrief  %s" % [tier, grade, total / 2000.0, "  ".join(keys.map(func(k): return "%s %.1f%%" % [k, 100.0 * cnt[k] / maxf(total, 1)]))])
		# how long a whole tier takes on a fresh account (owned items are skipped)
		for tier in Cosmetics.ROLL_TIERS:
			var have := {"__": true}
			var n := 0
			var target := Cosmetics.pool(tier, "cos").size()
			while n < 400:
				n += 1
				for e in Cosmetics.roll(tier, MissionStatus.VICTORY, rng, have):
					have[e["uid"]] = true
				if Cosmetics.pool(tier, "cos").all(func(e): return have.has(e["uid"])):
					break
			print("ROLLS %s TIER: all %d cosmetics owned after %d VICTORY sorties" % [tier, target, n])
		var over := 0
		for tier in Cosmetics.ROLL_TIERS:
			for k in 500:
				for e in Cosmetics.roll(tier, MissionStatus.VICTORY, rng, none):
					if Cosmetics.ROLL_TIERS.find(String(e["tier"])) > Cosmetics.ROLL_TIERS.find(tier) or String(e["rolled"]) != tier:
						over += 1
		check.call("a sortie never pays above its own DIFFICULTY tier (LJ round 3 #8)", over == 0)
		check.call("a withdrawal rolls nothing", Cosmetics.roll("S", MissionStatus.WITHDRAWN, rng).is_empty() and Cosmetics.roll("S", MissionStatus.TOTAL_LOSS, rng).is_empty())
		var before := Pilots.unlocks("cos:").size() + Pilots.unlocks("card:").size()
		var got := Cosmetics.debrief_rewards("B", MissionStatus.VICTORY)
		var after := Pilots.unlocks("cos:").size() + Pilots.unlocks("card:").size()
		check.call("a real B TIER VICTORY debrief granted %s" % [got.map(func(e): return "%s (%s, rolled %s)" % [e["uid"], e["tier"], e["rolled"]])], got.size() == 2 and after == before + 2)
		var sig := Cosmetics.debrief_rewards("", MissionStatus.VICTORY, "story_02", true, true)
		var sig2 := Cosmetics.debrief_rewards("", MissionStatus.VICTORY, "story_02", true, true)
		check.call("THE MINAMIDA LINE's first completion: %s; the second: nothing" % [sig.map(func(e): return e["uid"])], sig.size() == 1 and sig[0]["uid"] == "cos:hat_hachimaki" and sig2.is_empty())
		check.call("a failed story gives nothing", Cosmetics.debrief_rewards("", MissionStatus.TOTAL_LOSS, "story_01", false, true).is_empty())
		var cards := Cosmetics.reward_cards()
		check.call("the reward cards read (%d, from %s)" % [cards.size(), "beta_bash.json" if FileAccess.file_exists("res://data/beta_bash.json") else "battlemon.json"], cards.size() > 0))
	# the debrief's reward cards (a strip over a stand-in HUD)
	at.call(0.2, func():
		var hud := Hud.new()
		hud.size = Vector2(1280, 720)
		L.ui.add_child(hud)
		hud.results = [[1, "SAKURA", true, 3, 10, 5, 0]]
		hud.set("_fade", 1.0)
		var rw := [{"uid": "cos:hat_crown", "kind": "cos", "id": "hat_crown", "name": "Imperial Crown", "tier": "S", "slot": "hat"},
			{"uid": "card:x", "kind": "card", "id": "x", "name": "TANKLING", "tier": "D", "slot": "card"}]
		var strip := RewardStrip.new(hud, rw, Pilots.me["look"])
		hud.add_child(strip)
		L.set_meta("wd_hud", hud))
	at.call(1.2, func():
		var hud: Hud = L.get_meta("wd_hud")
		var strip: RewardStrip = hud.get_child(hud.get_child_count() - 1)
		check.call("the debrief's reward strip popped %d cards" % strip._cards.size(), strip._cards.size() == 2)
		L._shot("wardrobe_debrief_rewards")
		hud.queue_free())
	# death: the successor keeps everything
	at.call(0.3, func():
		var owned := Pilots.unlocks("cos:")
		var lo := Cosmetics.loadout()
		var entry := Pilots.finish_mission(false, 3, 0, "Laser strike", "TEST SORTIE")
		check.call("the pilot died (hall entry wears the look: %s)" % JSON.stringify(entry.get("look", {}).get("cos", {})), Pilots.me.is_empty() and entry.get("look", {}).get("cos", {}) == lo)
		Pilots.create("HANA", "NEWBIE", Chibi.default_look())
		check.call("the successor still owns all %d cosmetic unlocks" % owned.size(), Pilots.unlocks("cos:").size() == owned.size() and owned.all(func(u): return Pilots.has_unlock(u)))
		check.call("... and inherits the loadout (%s)" % JSON.stringify(Pilots.me["look"].get("cos", {})), Pilots.me["look"].get("cos", {}) == lo)
		var reread = JSON.parse_string(FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE))
		check.call("the account file keeps them", reread is Dictionary and (reread.get("unlocks", {}) as Dictionary).size() >= owned.size()))
	at.call(0.3, func(): print("WARDROBE TEST %s" % ("ALL PASS" if ok[0] else "SOME FAILED")); L.get_tree().quit())
	return s
