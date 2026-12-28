class_name KurenaiHeart
extends RefCounted
## Captain Kurenai's soft spot (the Developer 2026-11-02: "start to wire in possible romance options for kurenai, for
## now make her swoon over the line 'You can always count on me' since she is a frog squad fan and romantic at heart").
## The first piece of a Kurenai romance: she isn't datable yet (Romance.can_date leaves her out: she's the CO, and the
## sortie-together gates don't fit her), but your pilot can win her over a little at a time, and the game keeps count.
##
## The trigger: Ace's sign-off from FROG SQUAD ("...and remember, you can always count on me", data/cutscenes/
## frog_squad_ep1.json), typed to her in the chat (detect). She doesn't wait on the model: a scripted, flustered answer
## (swoon), first time the big one, after that she knows you're doing it on purpose and it still works. Each time adds
## to her heart, notes it in her memory (CharMemory) and the next prompts carry it (prompt_block), so in free chat she
## remembers and stays a little warmer with you.
##
## Save (per pilot, user://pilot.json): me["kurenai_heart"] = {"heart": n, "swoons": n, "first": date, "last": date}.
## Lines: data/kurenai_heart.json. Test: --lounge-test=DIR --chat-test="kurenai:You can always count on me|..." --chat-nokey.

const DATA := "res://data/kurenai_heart.json"
const CID := "kurenai"
## Ace's line, give or take ("you can always count on me", "always count on me, Captain"), or the Japanese
## (いつでも頼って / いつでも頼れ, as the radio wheel's catchphrase has it).
const CATCH := "(?i)\\balways\\s+count\\s+on\\s+me\\b|いつでも(たよ|頼)(って|れ)"

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {}
	return _data


## Is this what you typed to her Ace's line?
static func detect(text: String) -> bool:
	return RegEx.create_from_string(CATCH).search(text) != null


static func rec() -> Dictionary:
	return Pilots.me.get("kurenai_heart", {}) if Pilots.has_pilot() else {}


static func heart() -> int:
	return int(rec().get("heart", 0))


## She hears it: her answer ("[mood] line"), the count and the memory note kept.
static func swoon() -> String:
	var r := rec()
	var n := int(r.get("swoons", 0))
	var today := Time.get_date_string_from_system()
	var key := "first" if n == 0 else ("again" if n < 4 else "often")
	var lines: Array = data().get("swoon", {}).get(key, ["[shy] ...That's Ace's line, pilot."])
	if Pilots.has_pilot():
		if n == 0:
			r["first"] = today
		r["swoons"] = n + 1
		r["heart"] = int(r.get("heart", 0)) + (int(data().get("heart_first", 3)) if n == 0 else int(data().get("heart_again", 1)))
		r["last"] = today
		Pilots.me["kurenai_heart"] = r
		Pilots.save_pilot()
	CharMemory.note(CID, String(data().get("note_first" if n == 0 else "note_again", "The pilot said Ace's line to you.")))
	LogBatch.out("KURENAI swoon #%d (heart %d)" % [n + 1, heart()])
	return String(lines[randi() % lines.size()])


## Her side of it for the chat prompt: the secret she keeps, and how far the pilot's got. "" with no pilot.
static func prompt_block() -> String:
	if not Pilots.has_pilot():
		return ""
	var out := PackedStringArray([String(data().get("prompt", ""))])
	var n := int(rec().get("swoons", 0))
	if n > 0:
		out.append(String(data().get("prompt_said", "")) % n)
	var tiers: Array = data().get("tiers", [])
	var h := heart()
	var tier := ""
	for t in tiers:
		if h >= int(t["from"]):
			tier = String(t["prompt"])
	if tier != "":
		out.append(tier)
	return "\n".join(out)
