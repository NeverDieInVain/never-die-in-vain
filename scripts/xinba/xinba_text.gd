extends RefCounted
## XINBA'S MOD IN OTHER LANGUAGES (moistbobo 2026-12-29: TSF research in the translation automation; the Developer: "queue that change up").
## His text comes as Chinese and English side by side. Chinese stays his own. His English goes through the game's language
## (Lang, localisation/ndiv.pot) where it's drawn, never before: his scripts compare and store the English.
## Labels and buttons need nothing: Godot asks Lang's Book for them.


## English as the player's language has it. en: his text is the English one now.
static func shown(s: String, en := true) -> String:
	return Lang.t(s) if Lang.on and en and not Lang.code.begins_with("zh") else s


## What the board's language button says his English is.
static func language() -> String:
	return Lang.title().capitalize() if Lang.on and not Lang.code.begins_with("zh") else "English"
