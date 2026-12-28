class_name LobbyConsts
extends RefCounted
## The lobby's shared tables: the wingmates' and Kurenai's looks, the PEEPMASTER's stock, Kurenai's tips and the
## mirror's lines. Used by the iso base (ChibiLobby, IsoNet, IsoRomance, PeepVend, Inventory, LobbyPanels); they lived in
## the old lounge (scripts/lounge_state.gd) until it was retired (2026-11-16). Moved verbatim.

## The three wingmates from the radio portraits, as chibis.
const WINGMATES := {
	1: {"name": "KAGARI", "look": {"head": "human", "hair_style": 4, "hair": "#7a2230", "skin": 1, "eyes": "#d0a030", "suit": "#c0392b", "officer": false}},
	2: {"name": "TSUKIKAGE", "look": {"head": "human", "hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0", "officer": false}},
	3: {"name": "HAYABUSA", "look": {"head": "human", "hair_style": 0, "hair": "#2a2320", "skin": 1, "eyes": "#e0a020", "suit": "#e08a20", "officer": false}},
}
const OFFICER_LOOK := {"head": "human", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0", "suit": "#c0392b", "officer": true}

## The PEEPMASTER's stock: [name, kind, colour, line]. (Kinds: can, packet, smokes, lighter; Inventory keeps what's
## vended, by name. New ones go on the end: the net's "vend" sends the index.)
const VEND := [
	["COFEFE", "can", "#3a2418", "Black, bitter, bottomless. Mostly bottomless."],
	["PEEP-COLA", "can", "#3a9a5a", "Fizzy and green. It peeps back at you."],
	["LILYPAD LEMONADE", "can", "#d8c838", "Tastes of summer and, faintly, pond."],
	["BETA-BLOCKER ENERGY", "can", "#c0392b", "Not a medical product. Not a beta blocker. Probably."],
	["PEEP-OUT CHIPS", "packet", "#e0a020", "Peep out. Crunch in."],
	["RIBBIT RINGS", "packet", "#3aa04a", "Onion-ish. Frog-shaped. Do not ask."],
	["CHOC CROAK", "packet", "#6a3a20", "A chocolate bar with a suspicious bounce."],
	["BUG BITES", "packet", "#8a6a3a", "Crunchy. High protein. Don't read the label."],
	# (the Developer 2026-10-31: "add some cigarettes to the vending machine", and a lighter: the INVENTORY's)
	["PEEP SMOKES", "smokes", "#c0392b", "Twenty to a pack. The frog on the box looks disappointed in you."],
	["CROAK LIGHTER", "lighter", "#3aa04a", "Flick, flame, ribbit. Refillable, allegedly."],
	# (the Developer 2026-11-02: "croaka cola", its own can in the lobby's hands: Set4Hold; at the end, the indices kept)
	["CROAKA COLA", "can", "#d8342a", "The real thing, according to the frog. 330 ml of it."],
]
const KURENAI_TIPS := [
	"Fly low. The Laser-class decide how high 'low' is, and it gets lower the closer you get.",
	"X in jump mode is the terrain assist. Four metres up, the lasers don't bother with you.",
	"Ration your propellant, pilot. There is no resupply out there.",
	"Shoot the Tank-class off your wingmates. They'd do the same for you.",
	"Read the ARCHIVE terminal before your first sortie. That's an order.",
	"The PEEPMASTER's COFEFE is terrible. Drink it anyway.",
	"A Destroyer only goes in straight lines. Don't be on the line.",
]
const MIRROR_LINES := ["Looking sharp, pilot.", "Is that... a grey hair? Already?", "Fortified suit: still fortifying.",
	"Smile. The captain says morale is a resource.", "You look like someone who survives sorties.", "Fix your collar. Kurenai notices."]
