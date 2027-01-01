extends RefCounted
## HATE MODE (SETTINGS > AESTHETICS; the Developer 2026-12-31: "have an aesthetic option, that replaces all the loading screen
## hints/text ... with hate comments from the various sources", "call it hate mode"). OFF to start with. ON: the loading screen's
## tip is a real comment about the game in the PILOT'S NOTE's place, with the site it was left on. Never the name of who left it.
## Word for word, never translated (they're quotes: not in the .pot). A long one is cut to whole sentences of it, "[...]" where
## something's left out.

const HEADING := "HATE MAIL"

## [the site, the comment]
const COMMENTS := [
	["itch.io", "Are we deadass right now"],
	["itch.io", "Will AI always be a part of the project? if so i dont think i can support or enjoy it."],
	["itch.io", "yuck, i enjoy the gameplay but that sounds horrible. Such a shame they they use ai images and voices."],
	["itch.io", "its not just the art lol"],
	["itch.io", "ai slop"],
	["itch.io", "With so little information and officiality, this looks too sketchy to even consider downloading."],
	["itch.io", "the fps counter wont piss off ive bound it to like 8 different keys and its really distracting as hell"],
	["itch.io", "Well, it's as expected. Game itself is more of a free template project for modders. You're gonna have to go somewhere else for anything more."],
	["Reddit", "It's touching a new low [...]"],
	["Reddit", "[...] It's as good as project mikhail was at launch, which I also tried for fun before refunding [...]"],
	["YouTube", "AI-slop powered fans: \"Fine, I'll do it myself!\""],
	["YouTube", "Claude slop but peak"],
	["YouTube", "game development is pretty fast when it's being pushed out by AI. [...]"],
	["YouTube", "[...] I hate all the aislop but it’s still fun"],
	["YouTube", "Claude, create a mecha combat game for me, make no mistakes."],
	["YouTube", "never claude in vain"],
	["YouTube", "Oh wow vibeslop how original"],
	["YouTube", "I don't have a problem with vibecoded games by itself but you guys really need to learn to stop letting Claude cover the screen in text"],
	["YouTube", "I hope they replace the AI assets in the game."],
	["YouTube", "slop"],
	["YouTube", "Ugh AI development and heavy AI integration, hard pass"],
	["YouTube", "Claude code working the fryers"],
	["YouTube", "honestly this game looks awesome but like, i don't like the ai sounding song, with the weird pitch/sound they usually have"],
	["YouTube", "Bitterly disappointed to learn this was kludged together with AI - I'd rather play a game made by someone."],
	["YouTube", "it uses ai art however so im good"],
	["YouTube", "[...] It makes me feel gross for enjoying it as much as I do, but I won't claim it isn't enjoyable."],
	["YouTube", "claude english ughhh"],
	["YouTube", "Claude, make me a Muv-Luv game. Make no mistakes."],
	["YouTube", "sadly whole game is made with AI"],
	["YouTube", "[...] adaptations and official spinoff games are turbo trash. so now we're getting this ai slop that looks better"],
	["YouTube", "Why ai?"],
	["YouTube", "I just wish the characters weren't A.I. generated..."],
	["YouTube", "yo wtf was that ai generated bullshit at the end? no wonder all the movement seemed sort of jank it's probably vibecoded."],
	["YouTube", "the AI portraits are so cringe"],
	["YouTube", "Fuck this is made entirely with Claude isn't?"],
	["YouTube", "if you like the slop go for it, I will not argue about your preferences. [...]"],
	["YouTube", "Well it is ass in other aspects too"],
	["YouTube", "id suggest giving the music gen a second pass, it still has the distinctive AI tinniness."],
	["YouTube", "more like ai generated everything"],
	["YouTube", "You guys should really hire some actual composers man, and artists"],
	["YouTube", "Hooray! All my life I've dreamed of AI slop characters who never shut up."],
	["YouTube", "it looks cool but the ai music is really distracting because it sound really shitty."],
	["YouTube", "ai slop"],
	["YouTube", "Ai generated music. Yuck."],
	["YouTube", "you almost had me but the garbage AI generated illustrations/portraits are a deal breaker for me, sorry pal"],
	["YouTube", "Very immersive game but it's pretty bare bones atm"],
	["YouTube", "this has no game design bro"],
	["YouTube", "Looks fun but janky tsf movement lol"],
	["YouTube", "Does anything actually fight back?  Other than shooting alot of targets, I didn't see any challenge."],
	["YouTube", "Yeah this one needs a rework because right now this is the worst mission in the game by far. [...]"],
	["YouTube", "Анимации конечно выглядят не очень хорошо"],
	["YouTube", "The game lost a lot of appeal for me when I figured out that the BETA really can't deal with speed. If you stay fast, low, and away from Forts, you're basically invincible."],
	["YouTube", "Muv-Luv Definitely Died In Vain."],
	["YouTube", "imo speed kind of kills the vibe of the game, makes the beta feel less scary."],
	["YouTube", "yeah those new reavers need to be nerfed, having a tsf beta that has health more than a  regular tsf and fort is immersion breaking."],
	["YouTube", "Bork gets touched: \"That's it for me I have to self destruct RIGHT NOW!!!!\"\nI hate this bs."],
	["YouTube", "No rental projection? thumbs down"],
	["YouTube", "Fort-class are a bit to easy to face, no? [...]"],
	["YouTube", "Could have been cool but it has that tone like it's made for geldings."],
	["YouTube", "Looks good but a little bit trivial? Or is it just an easy showcase mission?"],
	["YouTube", "Looks nice, but I am triggered with how poorly the player is focused on objectives"],
	["YouTube", "I hope there's a way to tone down the voice chatter. It's a bit too much at the moment lol"],
	["YouTube", "This looks great, only complaint is how tinny everything sounds, especially the voices"],
	["YouTube", "[...] They all act like they're dying in droves meanwhile it's the enemies that's just getting mowed down like grass under a lawnmower. [...]"],
]

static var _on := -1  # (-1: not read yet)


static func on() -> bool:
	if "--hate-mode" in OS.get_cmdline_user_args():  # (tests: on for this run, not saved)
		return true
	if _on < 0:
		_on = 1 if Game.get_setting("display", "hate_mode", false) == true else 0
	return _on == 1


static func set_on(v: bool) -> void:
	_on = 1 if v else 0
	Game.save_setting("display", "hate_mode", v)


## One of them as the loading screen shows it.
static func line(i: int) -> String:
	var c: Array = COMMENTS[posmod(i, COMMENTS.size())]
	return "\"%s\"\n- %s" % [String(c[1]), String(c[0])] if not String(c[1]).contains("\"") else "%s\n- %s" % [String(c[1]), String(c[0])]
