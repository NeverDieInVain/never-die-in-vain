#!/usr/bin/env python3
"""Builds localisation/ndiv.pot: every English text a player can read, for translators.

  python tools/localisation/make_template.py            writes the template
  python tools/localisation/make_template.py --check    exit 1 if it is out of date
  python tools/localisation/make_template.py --dummy <dir>/fr.po    a made-up language, every text [Ťĥüś]: what stays plain
                                                        English in the game isn't translatable yet (--lang=fr --lang-dir=<dir>)
  python tools/localisation/make_template.py --audit    also writes what it left out, and why, to recordings/localisation_audit.txt

Two sources: the string literals in scripts/*.gd, and named fields of the JSON files in data/ and xinba/ (DATA_RULES).
Xinba's mod (scripts/xinba, xinba/) has its Chinese and its English side by side: the English is taken (xinba_shown).
Reads only; the game itself doesn't use the template. Repeated texts are one entry with every place listed.
The English text is the key, as in Godot's own gettext import, so no ids are needed in the game's files.
"""
import collections
import fnmatch
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "localisation" / "ndiv.pot"

# ---------------------------------------------------------------- scripts

# Tests, dev tools and viewers: no player sees them.
SKIP_SCRIPTS = """*_test *_tests *_debug debug_scenes pose_lab pose_native* pose_offsets clothing_studio cutscene_viewer
cutscene_notes bozo_viewer cockpit_body_viewer cockpit_poser decal_editor quaternius_viewer grey_room terrain_view mat_scan
main_prof fps_bench frame_log frame_guard hitch lang_check gfx_ab style_tuner testroom ceil_field_dump float_probe area_scan vram_list
instance_census draw_split iso_audit iso_net_tests allies_showcase base_kit_showcase log_batch dev_flags event_log flight_recorder
audio_log *_watch beta_meshes_old mech_v2 shorts_hud t18_designs
kagari_walk kill_pressure mech_model_state hate_mode""".split()
# Mostly notes for the AI chat model: only what is plainly put on screen counts.
PROMPT_SCRIPTS = """char_memory chat_hooks bark_context romance romance_gen sorties_flown pilot_ranks pilot_mood
kurenai_heart fallen pilot_gen misconduct""".split()

# A literal passed to one of these is a name, a path or a log line, never text on screen.
CODE_CALLS = set("""print prints printerr print_rich push_error push_warning printt get has load preload begins_with ends_with find
rfind contains split get_slice get_slice_count join trim_prefix trim_suffix get_node get_node_or_null has_node has_method call
call_deferred connect emit_signal set set_deferred erase get_setting set_setting play is_action_pressed is_action_just_pressed
is_action_released is_action_just_released is_action get_vector get_axis set_shader_parameter get_shader_parameter add_to_group
is_in_group get_nodes_in_group get_first_node_in_group add_theme_color_override add_theme_font_override add_theme_constant_override
add_theme_font_size_override add_theme_stylebox_override add_theme_icon_override compile open file_exists dir_exists has_meta
get_meta set_meta remove_meta has_feature get_environment has_signal rpc rpc_id instantiate_bus get_bus_index save_setting
get_value set_value has_section_key get_var has_key get_as_text find_child find_bone has_animation get_animation add_animation
replace replacen count countn is_class class_exists assert execute create_process match matchn store_line store_string
get_datetime_string_from_system add_user_signal tween_property add_track log_event note_event out _tlog tlog lap_s lap
get_string_from_utf8 search search_all sub""".split())

# A script's own little log function: "func _t(s): if _log: LogBatch.out(...)".
LOGGER = re.compile(r"^(?:static )?func (\w+)\([^\n]*\n?(?:\t(?!\t*func)[^\n]*\n){0,3}?\t*[^\n]*(?:LogBatch\.out|\bprint)\([^\n\"]*\b(?:s|t|msg|text|line|what)\b", re.M)
CODE_LOG = {"out", "_tlog", "tlog", "_log", "log_line"}
TOKEN = re.compile(r'''(?P<ws>[ \t\r\\]+)|(?P<com>\#[^\n]*)|(?P<nl>\n)
 |(?P<str>[r&^$]?(?:"""(?:\\.|[^\\])*?"""|\'\'\'(?:\\.|[^\\])*?\'\'\'|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'))
 |(?P<id>[A-Za-z_]\w*)|(?P<num>\d[\w.]*)|(?P<op>==|!=|<=|>=|:=|\+=|->|&&|\|\||.)''', re.X | re.S)
ESC = {"n": "\n", "t": "\t", '"': '"', "'": "'", "\\": "\\", "r": "", "\n": ""}


def unescape(s):
    s = re.sub(r"\\u([0-9a-fA-F]{4})", lambda m: chr(int(m[1], 16)), s)
    return re.sub(r"\\(.)", lambda m: ESC.get(m[1], m[0]), s, flags=re.S)


def literals(src):
    """(line, text, context) for every plain string literal; "a" + "b" comes out as one text."""
    toks, line, margin = [], 1, set()  # margin: the tokens at the left edge, where a function ends
    for m in TOKEN.finditer(src):
        k, v = m.lastgroup, m[0]
        if k not in ("ws", "com"):
            if m.start() == 0 or src[m.start() - 1] == "\n":
                margin.add(len(toks))
            toks.append((k, v, line))
        line += v.count("\n")
    stack, i, n = [], 0, len(toks)
    func = ""
    stmt = 0  # where this statement's tokens start

    def step(j, d):  # the next token that isn't a line break
        j += d
        while 0 <= j < n and toks[j][0] == "nl":
            j += d
        return j

    while i < n:
        k, v, ln = toks[i]
        if i in margin and k == "id" and not stack:
            func = ""
        if k == "nl":
            if not stack:
                stmt = i + 1
        elif v == "func" and i + 1 < n and (i == stmt or toks[i - 1][1] == "static"):
            func = toks[i + 1][1]
        elif v in "([{":
            p = toks[i - 1] if i else ("", "", 0)
            callee = p[1] if v == "(" and p[0] == "id" else ""
            if callee == "call" and i > 2 and toks[i - 2][1] == ".":  # txt.call("..."): a little function of its own, by its name
                callee = toks[i - 3][1] if DRAW.search(toks[i - 3][1]) else callee
            index = v == "[" and (p[0] in ("id", "str") or p[1] in ")]") and p[1] not in ("in", "return", "and", "or", "not", "else", "if")
            stack.append((callee, index))
        elif v in ")]}" and stack:
            stack.pop()
        elif k == "str" and v[0] in "\"'":
            parts, j = [], i
            while True:
                s = toks[j][1]
                q = 3 if s[:3] in ('"""', "'''") else 1
                parts.append(unescape(s[q:-q]))
                a = step(j, 1)
                b = step(a, 1) if a < n else n
                own = b + 1 < n and toks[b + 1][1] in (".", "[")  # "Awarded: " + ";  ".join(x): the second is no part of the first
                if a < n and b < n and toks[a][1] == "+" and toks[b][0] == "str" and toks[b][1][0] in "\"'" and not own and (stack or a == j + 1):
                    j = b
                else:
                    break
            prev = toks[i - 1] if i else ("", "", 0)
            nxt = toks[j + 1] if j + 1 < n else ("", "", 0)
            calls = [c for c, _ in stack if c]
            yield ln, "".join(parts), {
                "prev": prev[1], "next": nxt[1], "calls": calls, "index": bool(stack and stack[-1][1]),
                "stmt": " ".join(t[1] for t in toks[stmt:i] if t[0] != "nl")[-400:],
                "head": " ".join(t[1] for t in toks[stmt:stmt + 3]), "func": func, "format": nxt[1] == "%", "joined": nxt[1] == "+" or prev[1] in ("+", "+="),
            }
            i = j
        i += 1


SINK = re.compile(r"\b(text|tooltip_text|placeholder_text|dialog_text|title|hint|label|caption|objective|note|name_shown|_heading)\s*(=|:=|\+=)(?!=)"
                  r'|"(label|name|title|text|hint|head|sub|key|objective|note|desc|button|tab|cat)" :$')
DRAW = re.compile(r"draw_(multiline_)?string|^t$|^_?(txt|say|lbl|choice_row)$|^_?(label|lbl|button|btn|row|head|header|heading|title|text|toast|say|tell|notice|hint|note|status|line|banner|message|feed|subtitle|caption|announce|prompt|section|add_item|set_item_text|add_button|radio_text|flash)s?$")


def why_not(text, c, name):
    """Why a literal isn't text on screen ("" = it is)."""
    t = text.strip()
    words = re.findall(r"[A-Za-z][A-Za-z'’-]*", re.sub(r"%[-+0-9.*]*[a-z]|\{\w+\}|\[/?\w+[^\]]*\]", " ", t))
    words = [w for w in words if len(w) > 1 or w in "IaA"]
    if not any(len(w) > 1 for w in words):
        return "no words"
    if re.fullmatch(r"[A-Z.]{8,}", t) and "." in t.strip(".") or re.fullmatch(r"\.+[A-Z]+\.*|[A-Z]+\.{2,}", t) and len(set(t)) < 4:
        return "pixel art"
    if re.fullmatch(r"[a-z0-9_ ]+([.:][a-z0-9_ ]+)+|#[0-9a-fA-F]{3,8}|(FX|SP|DP|OP)\d*", t):
        return "id"
    if re.search(r"\(\?|\\b|\[\^|\]\[|\\s|\.\*", t):
        return "pattern"
    if SKIP_FUNCS.search(c["func"]) and name != "operations_page":  # (its _test is the page TEST)
        return "test or AI prompt"
    if re.fullmatch(r"[a-z]+/[a-z0-9.-]+", t) or t.startswith("X-Title"):
        return "id"
    if any(x in CODE_LOG or x in c["loggers"] for x in c["calls"]) or re.search(r"\bprint\w*\b|LogBatch", c["stmt"]):
        return "log"
    if c["prev"] in ("==", "!=", "in") or c["next"] in ("==", "!=", "in"):
        return "compared"
    if c["next"] == ":" or c["index"]:
        return "key"
    shown_default = c["prev"] == "," and c["calls"][-1:] == ["get"] and (t.isupper() or t[0].isupper() and " " in t) and len(t) > 2  # d.get("name", "BASE")
    shown_default = shown_default or c["stmt"].endswith('set_meta ( "title" ,') or 'set_meta ( "title" , "// ' in c["stmt"]  # (a Mission Builder page's heading)
    if c["calls"] and c["calls"][-1] in CODE_CALLS and not shown_default or any(x.startswith(("print", "push_")) or x in ("assert", "_log", "log", "dbg", "_dbg") for x in c["calls"]):
        return "code call"
    if re.search(r"://|^--\S|^\.{0,2}/(?!/ )|\.(gd|json|glb|png|jpg|mp3|ogg|wav|tscn|txt|cfg|zip|tres|exe|log|bin|md|gdshader)\b(?! )", t) and not re.search(r"[a-z]{3,} [a-z]{2,} [a-z]{2,}", t):
        return "path"
    if re.match(r"\s*(shader_type|#if|uniform |void |float |vec\d)", text) or "shader_type" in t or "ALBEDO" in t:
        return "shader"
    if re.match(r"[A-Z][A-Z0-9]{3,}( [A-Z]+)* %\d*\.\df", t) or re.match(r"[A-Z]{5,}( [A-Z]+)*:? .*%[.\d]*f.*%", t) and re.search(r"[a-z]{3,}", t) and "append" in c["calls"]:
        return "log"
    on_screen = bool(SINK.search(c["stmt"])) or any(DRAW.search(x) for x in c["calls"])
    if re.search(r"%[-+]?\.[23]f|\(%\.0f, %\.0f\)|^UPNP TEST|AUDIT|\bTEST( %d)?$|igd_status", t) and name not in ("auto_config_panel", "ai_key_panel") or "#%d" in t and "report #%d" not in t:
        return "log"
    if re.match(r"- [A-Z].*\b(you|You|YOU)\b", t) or re.search(r"not the player's|the player's flight", t):
        return "AI prompt or record"
    if t[0].islower() and "%" in t and not on_screen:
        return "lower case, not shown"
    if name in PROMPT_SCRIPTS and not on_screen and c["func"] != "progress_parts":
        return "AI prompt or record"
    if name == "char_chat" and "MODEL" in c["stmt"][:30] or t == "You are a TSF pilot stationed at this base.":
        return "AI prompt or record"
    if NAMES.match(c["stmt"]) and not re.search(r"_|[a-z][A-Z]", t) and not (t.islower() and " " not in t):
        return ""
    if len(words) == 1 and not re.search(r"\s", t):
        if re.search(r"_|[a-z][A-Z]|\d[a-z]", t) or t.islower():
            return "id"
        if not on_screen or len(words[0]) < 3:
            return "one word, not shown"
    elif " " not in t and "_" in t:
        return "id"
    elif not re.search(r"[A-Z.!?]", t) and not on_screen:
        return "lower case, not shown"
    return ""


# A test, or what the AI chat model is told, inside a script that also has text for the player.
SKIP_FUNCS = re.compile(r"_tests?$|^test_steps$|^_(gen|stage2|follow)_steps$|^board_talk_steps$|^_mock|^system_prompt$|^mission_block$|^language_line$")
# Tables of names shown as they are: const HAIR_STYLES := ["Short", ...].
NAMES = re.compile(r"const \w*(NAMES|STYLES|TABS|TITLES|LABELS|QUICK|SPOTS)(_\w+)? ")
# Lower-case phrases that are shown: a caption under a picture, the steps of the loading screen, why a file can't be used.
# (script: what they look like; "" = every one the script has)
LOWER = {"main": "", "operation_editor": r"^%d [a-zB]", "lore_graphic": "", "pool_rules": "", "pool_table": "behind the line", "pool_game": r"^%s left the", "lounge_beta_bash": "is busy",
         "intro": "", "custom_pilots": "", "custom_pilots_page": "", "mods": "", "mods_page": "", "tsf_custom": "", "my_music": "", "ai_key_panel": "", "host_settings": "",
         "server_browser": "", "hosting": "router", "key_binds_page": "", "settings_rows": "", "pad_input": "", "controls_card": "", "mission_board": "slot if they",
         "awards": "", "awards_display": "sortie", "training": "", "chibi_lobby": r"casual clothes|^\*c", "hud": "return to lobby", "char_chat": r"%d left", "bug_quit": "more"}
# Shown, but built so that no rule sees it.
EXTRA = [("scratch", "pool: the cue ball went in"), ("Whatever the left pylon carries", "the hangar: an extra pylon arm"), ("Whatever the right pylon carries", "the hangar: an extra pylon arm"),
         ("36 mm, 4,000 rounds", "the hangar: an extra pylon arm's gun"), ("Armour-piercing, 120 rounds", "the hangar: an extra pylon arm's gun"), ("Nothing on this arm", "the hangar: an extra pylon arm"),
         ("offline", "a server that can't be reached"), ("DATING", "your standing with a pilot"), ("1ST LT.", "rank"), ("2ND LT.", "rank"), ("CAPT.", "rank"), ("COL.", "rank"), ("CAPTAIN", "rank"), ("CADET", "rank"),
         ("issued", "the base shop: free, every pilot has it"), ("%d objects", "the archive: how many documents are in a folder"),
         ("ON", "a setting's value"), ("NO", "an answer"), ("DO", "the Mission Builder: over the list of what an event does"), ("Yours.", "the Mission Builder: a unit the player put there, not the mission's own")]
# The Mission Builder's friendly vehicles, counted ("%d %s" in the script): PLURALS has both ends.
EXTRA += [(t, "TSF research") for t in ("Europe", "Cluster", "Six-cell")]
EXTRA += [(t, "the Mission Builder: friendly vehicles (never BETA)") for t in ("%d TANK%s", "%d IFV%s", "%d SP GUN%s", "%d HOWITZER%s", "%d ROCKET LAUNCHER%s", "%d TRUCK%s", "%d JEEP%s")]


# One English word with two meanings that another language has two words for: {(script, text): (msgctxt, what to tell the
# translator)}. The script shows it with Lang.t(text, msgctxt) or a Button's translation_context. (In a file without it the
# plain entry is used.) A script with both meanings: (script, text, what the statement has in it where it's this one).
BETA_TANK = "The BETA Tank-class, a monster. Not the vehicle: that's the entry without a context."
CONTEXTS = {("paint_editor", "FACE"): ("paint brush", "How much the brush paints: one flat face (surface) of the TSF's armour, not a person's face."),
            ("operation_editor", "TANKS", "SHARE_NAMES"): ("beta", BETA_TANK), ("os_config", "TANK"): ("beta", BETA_TANK), ("tsf_os", "TANK"): ("beta", BETA_TANK),
            ("hud", "%d TANK%s"): ("beta", BETA_TANK + " How many are at the hatch."),
            ("hud", "%d SOLDIER%s"): ("beta", "The BETA Soldier-class, a monster, not a person. How many are at the hatch."),
            ("tsf_os", "SOLDIER"): ("beta", "The BETA Soldier-class, a monster, not a person."),
            ("os_config", "DESTROYER"): ("beta", "The BETA Destroyer-class, a monster. Not the warship: that's the entry without a context."),
            ("tsf_os", "DESTROYER"): ("beta", "The BETA Destroyer-class, a monster. Not the warship: that's the entry without a context."),
            ("pvp_match", "DRAW"): ("match result", "A drawn PvP match: a tie. Not drawing a sword (that's the entry without a context)."),
            ("peep_vend", "PUSH"): ("vending machine", "The flap on a vending machine: push it open. Not an advance (that's the entry without a context).")}
# Counted texts, "KILL%s" % ("" if n == 1 else "S"): one entry with msgid_plural, so a language has all its own forms. The code
# stays as it is: Lang knows both English texts on screen and picks the form by the number (the first %d).
PLURALS = {t: tuple(re.sub(r"(?<=[A-Za-z])%s", e, t).strip(" ") for e in ends) for ends, texts in {
    ("", "s"): ["%d model%s found: pick one.", "%d wave set%s of its own.", "%d IFV%s", "%d allied unit%s", "%d defence%s", "%d BETA herd%s", "Flown as %d player%s.", "%d change%s to the map.", "%d event%s.",
                "NOT THEIR TURN (after %d more sortie%s of yours)"],
    ("", "S"): ["GIDS: %d EPISODE%s", "%d RESPAWN%s EACH", "%d TANK%s", "%d SOLDIER%s", "%d SP GUN%s", "%d HOWITZER%s", "%d ROCKET LAUNCHER%s", "%d TRUCK%s", "%d JEEP%s", "FIRST TO %d KILL%s",
                "SEARCH AND DESTROY - %d GROUP%s LOOSE", "CULLING OPERATION - %d PACK%s LEFT", "%s - %d LASER-CLASS GROUP%s LEFT",
                "%d TARGET%s HIT", "RECALLED - %d PACK%s LEFT", "RECALLED - %d GROUP%s STILL LOOSE"],
    ("Y", "IES"): ["[4] RECRUITMENT ..... %d VACANC%s, the wing's candidates"],
}.items() for t in texts}
PLURALS[".  %d change%s to the mission's map."] = ("%d change to the mission's map.", "%d changes to the mission's map.")  # (Lang takes the columns one by one)


def is_choice(c):
    """An upper-case word that is one of a set of values: a settings choice, a title from a table, a ternary's end."""
    return "const " in c["stmt"] or "return" in c["stmt"] or c["prev"] in ("else", "[", ",", "(") or c["next"] in ("if", "]")


# XINBA'S MOD (moistbobo 2026-12-29: TSF research for the translators). _t("中文", "English"), "English" if en else "中文", tables called
# *_EN or *EN: his text for the player. What's outside of these: only words his Board plainly draws.
HAN = re.compile(r"[\u3000-\u303f\u3400-\u9fff\uff00-\uffef]")
XINBA_PAIR = re.compile(r"\bif (not )?(\w+ \. )*(en|english|zh)$|\bif [\w .]*\. en else$")
XINBA_TABLE = re.compile(r"(const|var) (\w*EN(_\w+)?|LABELS|RACKS|ITEMS)\b")
XINBA_EXTRA = {"Mk57", "LockSight", "Shoulder"}  # (these write English with no Chinese beside it)
XINBA_NOT = {"OFPFree", "Cigar-Frog Games", "Xinba", "XINBA", "UPDATES_", "NOTICE_", "ZH", "EN", "ID", "XBLAB", "InnerLeft", "InnerRight", "Crossmember", "Saddle", "Pods", "SFX", "ACTV", "Microsoft YaHei", "Microsoft YaHei UI", "Noto Sans CJK SC"}


def xinba_shown(text, c, name):
    t = text.strip()
    if HAN.search(text):
        return "Xinba's Chinese"
    if not re.search(r"[A-Za-z]{2}", re.sub(r"%[-+0-9.*]*[a-z]", " ", t)):
        return "no words"
    if t in XINBA_NOT or re.search(r"^[a-z0-9_/]+$|^(res|user)://|\.(gd|json|txt|png|wav)$|^#[0-9a-f]+$|;|#$", t):
        return "id"
    if c["prev"] in ("==", "!=") or c["next"] in ("==", "!=") or c["index"] or c["next"] == ":":
        return "key"
    if c["calls"][-1:] == ["_t"] or XINBA_PAIR.search(c["stmt"]) or c["next"] == "if" or XINBA_TABLE.match(c["head"]):
        return ""
    return why_not(text, c, name) or ("" if name in XINBA_EXTRA else "Xinba's, not a pair")


def from_scripts(add, skip):
    for p in sorted((ROOT / "scripts").rglob("*.gd"), key=lambda p: ("xinba" in p.parts, p)):  # (his last: a word the game has too stays the game's)
        name = p.stem
        xinba = "xinba" in p.parts
        if any(fnmatch.fnmatch(name, g) for g in SKIP_SCRIPTS):
            continue
        rel = p.relative_to(ROOT).as_posix()
        src = p.read_text(encoding="utf-8-sig")
        loggers = {m[1] for m in LOGGER.finditer(src)}
        for ln, text, c in literals(src):
            c["loggers"] = loggers
            r = xinba_shown(text, c, name) if xinba else why_not(text, c, name)
            if r == "lower case, not shown" and name in LOWER and re.search(LOWER[name], text) and re.search(r"[a-z]{3}", text) and " " in text.strip() and not re.search(r"--|px\)|loads as", text):
                r = ""
            if text.startswith("# ") and text.isupper():  # (settings_rows.gd: "# " marks a heading, it isn't drawn)
                text, r = text[2:], ""
            elif not r or r == "one word, not shown":
                pass
            if r == "one word, not shown" and text.strip().isupper() and len(text.strip()) > 2 and is_choice(c):
                r = ""
            if r:
                if r not in ("no words", "id"):
                    skip(r, f"{rel}:{ln}", text)
                continue
            if xinba and not text.rstrip().endswith(":"):  # (joined to other columns: "   /   Cocoon" is looked up as "Cocoon")
                text = text.strip(" /·")
            ctx = next((v[0] for k, v in CONTEXTS.items() if k[:2] == (name, text) and (len(k) < 3 or k[2] in c["stmt"])), "")
            add(text, f"{rel}:{ln}", "TSF research" if xinba else "interface", fmt=c["format"], part=c["joined"], ctx=ctx)


# ---------------------------------------------------------------- data

# (files, fields, kind). A field is the JSON key the text sits under (a list's texts sit under the list's key);
# "a.b" needs the parent too. The first rule that matches a file wins; a file with no rule is left out (--audit says so).
STORY = """name description difficulty_name title head sub points params steps objective key note any done walk jump noe safe armed
g36 g120 zoom zoomed label text debrief_title debrief_sub flight_name fate line plan_label plan_labels marker_label nest_label
allies_note tier_name desc en names""".split()
DATA_RULES = [
    ("data/missions/*.json", STORY, "mission"),
    ("data/sorties/dogfight/*", [], ""), ("data/sorties/laserjagd_anime/*", [], ""),
    ("data/sorties/zones/*.json", "name names farp_name post_name alt_name extract_alt_name front_name".split(), "place name"),
    ("data/sorties/*.json", STORY, "mission"),
    ("data/zones/*.json", ["/name", "base.name"], "place name"),
    ("data/radio_lines*.json", ["en", "en_tpl", "label", "sub", "speakers.name"], "radio"),
    ("data/radio_flight_calls.json", ["en"], "radio"),
    ("data/briefing_lines.json", ["en", "en_tpl", "speaker.name"], "briefing"),
    ("data/pa_lines.json", ["en"], "base PA"), ("data/bed_lines.json", ["en"], "dialogue"),
    ("data/town_voices.json", ["en"], "street voices"),
    ("data/intro/*.json", ["en", "stage", "name", "label"], "intro"),
    ("data/characters.json", "greet canned unit bio rank SERVICE FLIES TEMPER ROLE STYLE BACKGROUND GRADUATED HOME TEACHES".split(), "character"),
    ("data/chat_topics.json", "say kagari tsukikage hayabusa hothead steady joker nervous grim any".split(), "chat"),
    ("data/romance.json", ["*"], "chat"), ("data/romance_gen.json", ["*", "!flirt"], "chat"),
    ("data/pilot_moods.json", ["*", "!tone", "!say", "!open"], "chat"),
    ("data/kurenai_heart.json", "first again often".split(), "chat"),
    ("data/pilot_pool.json", ["personalities.label", "personalities.bio", "personalities.greet", "fact", "lines.en", "lines.en_tpl"], "character"),
    ("data/pilot_roster.json", ["en", "lines"], "character"),
    ("data/two_flight_wing.json", ["*"], "character"),
    ("data/pilot_ranks.json", ["classes.name", "classes.short", "classes.hidden_name", "classes.title"], "interface"),
    ("data/awards.json", "name desc open comm_first comm_second comm_third comm_steadfast unit_citation present close barks barks_grief".split(), "award"),
    ("data/after_action.json", ["ejected_cause"], "interface"),
    ("data/controls_card.json", ["*"], "interface"), ("data/player_callsigns.json", ["name"], "interface"),
    ("data/lore.json", ["title", "body"], "archive"),
    ("data/terminal_lore.json", "name title caption body rows fields".split(), "archive"),
    ("data/beta_bash.json", "name attacks flavour".split(), "card game"),
    ("data/bedroom_catalog.json", ["name", "note"], "shop"),
    ("data/wardrobe.json", ["slot_names", "name", "desc"], "shop"),
    ("data/operations/*.json", ["/title"], "mission"),
    ("data/sidearms.json", ["name", "desc"], "shop"),
    ("data/loadouts.json", ["name", "guns", "about"], "loadout"), ("data/equipment/*.json", ["name", "label", "about"], "loadout"),
    ("data/allies.json", ["name"], "interface"), ("data/orbital_divers.json", ["/note"], "interface"),
    ("data/cutscenes/*news_*.json", "text items title sub label withheld".split(), "television"),  # (Teito News and BWS World News)
    ("data/cutscenes/frog_squad_ep1_alt.json", ["text", "who"], "television"),
    ("xinba/NDIV_Research/fleet.json", ["en", "desc_en"], "TSF research"),
    ("xinba/NDIV_Research/weapons.json", "en short_en role_en line_en trait_en".split(), "TSF research"),
    ("xinba/data/equipment/racks/*.json", ["name", "about"], "TSF research"), ("xinba/mod_assets/ndiv_xinba/caws.json", ["name"], "TSF research"),
]
# Upper-case ids the rules' fields also hold (speaker slots, key names).
IDS = re.compile(r"[A-Z]{1,2}\d?|ESCAPE|QUOTELEFT|BRACKETLEFT|CAPSLOCK|COMMA|PERIOD|SLASH|BACKSLASH|SEMICOLON|res://.*|#[0-9a-f]{6}")
MOOD = re.compile(r"^\[\w+\] ")


def retired(d):
    return isinstance(d, dict) and bool(d.get("dev") or d.get("obsolete"))


def from_data(add, skip):
    files = subprocess.run(["git", "ls-files", "data", "xinba"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", check=True).stdout.splitlines()
    for rel in sorted(f for f in files if f.endswith(".json")):
        rule = next((r for r in DATA_RULES if fnmatch.fnmatch(rel, r[0])), None)
        if rule is None or not rule[1]:
            skip("data file left out", rel, "")
            continue
        doc = json.loads((ROOT / rel).read_text(encoding="utf-8-sig"))
        if rel.startswith("data/missions/") and retired(doc):
            skip("mission off the board", rel, "")
            continue
        allow, deny = {k for k in rule[1] if k[0] != "!"}, {k[1:] for k in rule[1] if k[0] == "!"}

        def walk(o, path, near):
            if isinstance(o, dict):
                for k, v in o.items():
                    if not k.startswith("_"):
                        walk(v, path + [k], o)
            elif isinstance(o, list):
                if rule[2] == "mission" and len(o) >= 3 and o[1] == "objective" and isinstance(o[2], str):
                    # a story cue [t, "objective", text, key line, note]: Hud draws all three through Lang.t
                    for k in range(2, min(len(o), 5)):
                        if isinstance(o[k], str) and re.search(r"[A-Za-z]{2}", o[k]):
                            add(o[k], rel + ":" + ".".join(str(q) for q in path + [k]), rule[2])
                    return
                for k, v in enumerate(o):
                    walk(v, path + [k], near)
            elif isinstance(o, str) and re.search(r"[A-Za-z]{2}", o):
                names = [k for k in path if isinstance(k, str)]
                key = names[-1] if names else ""
                ok = key in allow or "*" in allow or (len(names) == 1 and "/" + key in allow)
                ok = ok or any("." in a and a.split(".")[1] == key and a.split(".")[0] in names[:-1] for a in allow)
                ok = ok or (len(names) > 1 and names[-2] in allow and names[-2] in ("plan_labels", "names", "slot_names"))
                where = rel + ":" + ".".join(str(k) for k in path)
                if not ok or key in deny or any(n in deny for n in names):
                    if " " in o:
                        skip("data field not shown", where, o)
                    return
                t = o.strip()
                if not re.search(r"[A-Za-z]{2}", re.sub(r"\{\w+\}|%\w", "", t)) or re.search(r"\b(tools|scripts)/|the Developer 20\d\d" + ("" if "controls_card" in rel else r"|^\("), t) and rule[2] != "intro":
                    return
                if IDS.fullmatch(t) or re.fullmatch(r"[a-z0-9_]+(:[\w.,-]+)?", t) and "*" in allow or re.search(r"[぀-ヿ]", t) and not re.search(r"[A-Za-z]{3}", t):
                    return
                ja = near.get("ja") or near.get("name_ja") if key in ("en", "en_tpl", "name") else None
                who = near.get("speaker") or near.get("who")
                add(o, where, rule[2], who=who if isinstance(who, str) else None, ja=ja if isinstance(ja, str) else None)

        walk(doc, [], {})


def from_xinba_guide(add):
    """F8 > GUIDE, Xinba's player guide: a paragraph is one text. (Its patch notes stay English: they change with every version.)"""
    p = ROOT / "xinba/NDIV_Research/NOTICE_EN.txt"
    for ln in p.read_text(encoding="utf-8-sig").splitlines():
        if re.search(r"[A-Za-z]{2}", ln):
            add(ln.strip(), "xinba/NDIV_Research/NOTICE_EN.txt", "TSF research guide")
    for p in sorted((ROOT / "xinba/data/equipment/guns").glob("*.json")):  # (as WeaponGate.gd _description() makes it: the English half of each pair)
        about = str(json.loads(p.read_text(encoding="utf-8-sig")).get("about", ""))
        out = []
        for f in about.split(" · "):
            zh, _, en = f.partition(" / ")
            out.append(("F8 " if zh.startswith("F8 ") else "") + en if en and not zh.isdigit() else f)
        if about and not HAN.search(" · ".join(out)):
            add(" · ".join(out), p.relative_to(ROOT).as_posix(), "TSF research")


# ---------------------------------------------------------------- the template

def quote(s):
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\t", "\\t").replace("\r", "")
    if "\n" not in s:
        return f'"{s}"'
    return '""\n' + "\n".join('"' + x.replace("\n", "\\n") + '"' for x in s.splitlines(keepends=True))


CTX = "\x04"  # between a context and its text in `entries`, as gettext has it
AREAS = ["interface", "mission", "place name", "briefing", "radio", "intro", "dialogue", "chat", "character", "TSF research", "TSF research guide"]
HEADER = """# NEVER DIE IN VAIN: every English text in the game, for translators.
# Made by tools/localisation/make_template.py. Don't edit this file: run the tool again.
# To translate: open it in Poedit (or any .po editor), make a new translation, save it as your language's code (fr.po, de.po).
# Counts have a msgid_plural: Poedit asks for each of your language's forms (it fills in the Plural-Forms line below).
# Keep %s, %d, {name} and [happy] exactly as they are. Line breaks matter: most texts have a fixed space on screen.
msgid ""
msgstr ""
"Project-Id-Version: Never Die in Vain\\n"
"MIME-Version: 1.0\\n"
"Content-Type: text/plain; charset=UTF-8\\n"
"Content-Transfer-Encoding: 8bit\\n"
"Plural-Forms: nplurals=INTEGER; plural=EXPRESSION;\\n"
"""


def build():
    entries, left = {}, collections.defaultdict(list)

    def add(text, where, area, who=None, ja=None, fmt=False, part=False, ctx=""):
        e = entries.setdefault((ctx + CTX if ctx else "") + text, {"refs": [], "areas": [], "who": [], "ja": [], "fmt": False, "part": False})
        for k, v in (("refs", where), ("areas", area), ("who", who), ("ja", ja)):
            if v and v not in e[k]:
                e[k].append(v)
        e["fmt"] |= fmt
        e["part"] |= part

    def skip(why, where, text):
        left[why].append((where, text))

    from_scripts(add, skip)
    from_data(add, skip)
    for text in [t for t in entries if re.search(r"(FOLLOW|HOLD ON) [A-Z]+-1\b", t)]:  # (the player leads: StoryCore._you_lead_tick's words)
        t = re.sub(r"HOLD ON [A-Z]+-1\b", "YOU LEAD: HOLD HERE", re.sub(r"FOLLOW [A-Z]+-1\b", "YOU LEAD", text))
        add(t, "scripts/story_core.gd", "mission")
    from_xinba_guide(add)
    for text, what in EXTRA:
        add(text, "tools/localisation/make_template.py", what, fmt="%" in text)
    for what, gone in (("CONTEXTS", [k[1] for k, c in CONTEXTS.items() if c[0] + CTX + k[1] not in entries]), ("PLURALS", [t for t in PLURALS if not any(e.split(CTX)[-1] == t for e in entries)])):
        if gone:
            sys.exit(f"{what} in tools/localisation/make_template.py: no script has {gone} any more")
    notes = {c[0] + CTX + k[1]: c[1] for k, c in CONTEXTS.items()}
    rank = lambda e: AREAS.index(e["areas"][0]) if e["areas"][0] in AREAS else len(AREAS)
    out = [HEADER]
    for text, e in sorted(entries.items(), key=lambda x: rank(x[1])):  # (stable: file order within an area)
        o = ["#. " + ", ".join(e["areas"]) + (". Speaker: " + ", ".join(e["who"][:4]) if e["who"] else "")]
        if e["part"]:
            o.append("#. Part of a longer text: joined to other words in the game.")
        if text in notes:
            o.append("#. " + notes[text])
        if MOOD.match(text):
            o.append("#. The [word] at the start picks the face: leave it in English.")
        o += ["#. Japanese in the game: " + j.replace("\n", " / ") for j in e["ja"][:2]]
        # (a script's line number moves with every edit: the file alone, so the template changes only when a text does)
        refs = list(dict.fromkeys(r.split(":")[0] if r.startswith("scripts/") else r for r in e["refs"]))
        o += ["#: " + r.replace(" ", "_") for r in refs[:6]]
        if e["fmt"] and re.search(r"%[-+0-9.*]*[sdfcx]", text):
            o.append("#, c-format")
        if CTX in text:
            ctx, text = text.split(CTX)
            o.append("msgctxt " + quote(ctx))
        if text in PLURALS:
            one, more = PLURALS[text]
            o += ["msgid " + quote(one), "msgid_plural " + quote(more), 'msgstr[0] ""', 'msgstr[1] ""', ""]
        else:
            o += ["msgid " + quote(text), 'msgstr ""', ""]
        out.append("\n".join(o))
    return "\n".join(out), entries, left


def dummy(entries):
    """A made-up language: accents on every letter, brackets round each text, %s and {name} left alone."""
    look = str.maketrans("ACDEGHIJKLNORSTUWYZacdeghijklnorstuwyz", "ÂĆĎĘĜĤÎĴĶĽŇÖŘŜŤÜŴŶŽâćďęĝĥîĵķľňöřŝťüŵŷž")
    keep = re.compile(r"(%%|%[-+0]*(?:\d+|\*)?(?:\.\d+)?[sdfcxX]|\{\w+\}|^\[\w+\] )")
    out = ['msgid ""\nmsgstr ""\n"Language: fr\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Plural-Forms: nplurals=2; plural=(n > 1);\\n"\n']

    def made_up(text):
        bits = keep.split(text)
        new = "".join(b if i % 2 else b.translate(look) for i, b in enumerate(bits))
        mood = MOOD.match(new)
        new = (mood[0] + "[" + new[mood.end():] if mood else "[" + new) + "]"
        return quote(new)

    for text in entries:
        ctx, text = text.split(CTX) if CTX in text else ("", text)
        if text in PLURALS:
            one, more = PLURALS[text]
            out.append((f"msgctxt {quote(ctx)}\n" if ctx else "") + f"msgid {quote(one)}\nmsgid_plural {quote(more)}\nmsgstr[0] {made_up(ctx + ' ' + one if ctx else one)}\nmsgstr[1] {made_up(ctx + ' ' + more if ctx else more)}\n")
        else:
            out.append((f"msgctxt {quote(ctx)}\n" if ctx else "") + f"msgid {quote(text)}\nmsgstr {made_up(ctx + ' ' + text if ctx else text)}\n")
    return "\n".join(out)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    pot, entries, left = build()
    if "--audit" in sys.argv:
        p = ROOT / "recordings" / "localisation_audit.txt"
        p.parent.mkdir(exist_ok=True)
        p.write_text("\n".join(f"{why}\t{w}\t{t!r}" for why in left for w, t in left[why]), encoding="utf-8")
        print("left out, and why:", p)
    if "--dummy" in sys.argv:
        p = Path(sys.argv[sys.argv.index("--dummy") + 1])
        p.write_text(dummy(entries), encoding="utf-8", newline="\n")
        print("dummy language:", p)
        return 0
    if "--check" in sys.argv:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == pot
        print("LOCALISATION TEMPLATE:", "up to date" if same else "out of date, run tools/localisation/make_template.py")
        return 0 if same else 1
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(pot, encoding="utf-8", newline="\n")
    words = sum(len(t.split()) for t in entries)
    by = collections.Counter(e["areas"][0] for e in entries.values())
    print(f"{OUT.relative_to(ROOT)}: {len(entries)} texts, {words} words")
    print("  " + ", ".join(f"{k} {v}" for k, v in by.most_common()))
    return 0


sys.exit(main())
