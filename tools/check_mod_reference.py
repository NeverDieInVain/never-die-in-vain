"""THE MOD REFERENCE CHECK (2026-12-21, the Developer: "make sure all json modability stuff is documented for human and LLM
review"): keeps tools/modkit/mod_reference.json, the inventory of every file a mod can add, replace or patch and every key
the game reads in it, in step with the game. docs/MOD_REFERENCE.md and docs/MOD_REFERENCE_LARGE.md are made from it.

  python tools/check_mod_reference.py              check; a FLAG line each, exit 1 if any
  python tools/check_mod_reference.py --write-md   writes the two docs from the JSON first (never edit them by hand)
  python tools/check_mod_reference.py --code-keys  also lists, per reader of a mod hook, quoted keys it reads that no
                                                   entry names (a hint list: some are other dictionaries' keys)

What it checks:
  1. The reference: every field there, anchors unique, groups / status / types known, no key twice in a file, a "ref"
     that points where --write-md puts the table.
  2. The code (scripts/**/*.gd): every data/ path a script names ("res://data/..." or "data/..."; %s / %d as a wildcard;
     a folder: some entry under it) has an entry; a raw read (FileAccess / JSON.parse_string, not Mods.read_json) of a
     file the reference calls patchable.
  3. The files: every file under data/ has an entry; every key in the game's own files, and in mods_example/ (patch files
     too, laid on their target's entry), matches a key of its entry (<word> and [] as wildcards; "_" keys are comments).
New hook or key: add it to the JSON (same format), run --write-md, run this. No Godot needed.
"""
import argparse, glob, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REF = os.path.join(ROOT, "tools", "modkit", "mod_reference.json")
MD = os.path.join(ROOT, "docs", "MOD_REFERENCE.md")
MD_LARGE = os.path.join(ROOT, "docs", "MOD_REFERENCE_LARGE.md")

GROUPS = ["Mod files", "Equipment", "Machines", "BETA", "Pilots and AI", "Research", "Missions",
	"Operations and mission builder", "Radio and text", "Story and characters", "Lobby and wardrobe",
	"Cockpit and poses", "Network (locked)", "Dev and tests"]
STATUS = ["mod", "tool", "content", "locked", "dev"]
FORMATS = ["json", "text", "binary", "folder", "audio"]
TOPS = ["object", "array", "text", "binary"]
BASE_TYPES = ["string", "number", "int", "bool", "object", "array", "vec3", "color", "res_path", "id", "any", "null"]
FILE_FIELDS = ["anchor", "path", "also", "group", "title", "status", "format", "top", "patchable", "mp_key", "local_only",
	"net_locked", "new_files", "ref", "readers", "summary", "notes", "example", "docs", "keys"]
KEY_FIELDS = ["key", "type", "default", "required", "min", "max", "enum", "meaning", "where"]
BIG = 150  # a file with more keys has its full table in MOD_REFERENCE_LARGE.md (and its top-level keys in MOD_REFERENCE.md)
SKIP_EXT = (".import", ".uid")

flags = []


def flag(what):
	flags.append(what)
	print("FLAG " + what)


# --- paths ---

def norm(p):
	"""A path as the reference writes it: no res://, wildcards (%s, %d, %02d, <word>) as <*>."""
	p = p.replace("\\", "/")
	p = p[len("res://"):] if p.startswith("res://") else p
	p = re.sub(r"%[-0-9.]*[sdif]", "<*>", p)
	return re.sub(r"<[^<>/]*>", "<*>", p)


def pat_re(p):
	parts = re.split(r"(<\*>)", norm(p))
	return re.compile("".join("[^/]+" if x == "<*>" else re.escape(x) for x in parts))


def inst(p):
	return norm(p).replace("<*>", "X")


class Patterns:
	"""Every entry's path and "also" paths; the most literal one wins where several match."""

	def __init__(self, files):
		self.pats = []  # (regex, literal chars, entry, pattern)
		for f in files:
			for p in [f["path"]] + list(f.get("also", [])):
				self.pats.append((pat_re(p), len(norm(p).replace("<*>", "")), f, p))

	def entry_of(self, path):
		best = None
		for rx, lit, f, p in self.pats:
			if rx.fullmatch(norm(path)) and (best is None or lit > best[0]):
				best = (lit, f)
		return best[1] if best else None

	def covers(self, lit):
		"""A path a script names (maybe with wildcards, maybe a folder): does some entry cover it?"""
		n = norm(lit)
		if not re.search(r"\.[A-Za-z0-9]+$", n):  # (a folder, or the start of a path built in code)
			start = inst(n.rstrip("/") + "/")
			return any(inst(p).startswith(start) or rx.match(start) for rx, _, _, p in self.pats)
		rx_l = pat_re(n)
		return any(rx.fullmatch(inst(n)) or rx_l.fullmatch(inst(p)) for rx, _, _, p in self.pats)


# --- keys ---

def segs(key):
	out = []
	for part in key.split("."):
		m = re.match(r"^(.*?)((?:\[\])*)$", part)
		if m.group(1) or part == "":  # ("a.b." : the key "" inside b, as some files have)
			out.append(m.group(1))
		out += ["[]"] * (len(m.group(2)) // 2)
	return out


class Node:
	def __init__(self):
		self.lit, self.wild, self.lst = {}, [], None

	def child(self, s):
		if s == "[]":
			self.lst = self.lst or Node()
			return self.lst
		if "<" in s:
			rx = "".join(".+" if x.startswith("<") else re.escape(x) for x in re.split(r"(<[^<>]*>)", s) if x)
			for r, n, _ in self.wild:
				if r.pattern == rx:
					return n
			n = Node()
			self.wild.append((re.compile(rx, re.S), n, s))
			return n
		return self.lit.setdefault(s, Node())

	def find(self, k):
		"""(child, its name in the reference) or (None, k)."""
		if k in self.lit:
			return self.lit[k], k
		for r, n, label in self.wild:
			if r.fullmatch(k):
				return n, label
		return None, k

	def bare(self):
		return not self.lit and not self.wild and self.lst is None


def tree(entry, todo=()):
	"""The entry's keys as a tree; its TODO keys count too (being written: the game's files may have them already)."""
	root = Node()
	for k in [e["key"] for e in entry["keys"]] + [t for t in todo if re.fullmatch(r"[A-Za-z0-9_<>\[\].]+", t)]:
		n = root
		for s in segs(k):
			n = n.child(s)
	return root


def walk(v, node, path, where, patch, out):
	"""Flags every key in v that node doesn't name. A patch: {"__merge_by_id": [...]} stands for the list's items."""
	if node is None or node.bare():
		return
	if isinstance(v, dict):
		if patch and "__merge_by_id" in v:
			for r in v["__merge_by_id"] if isinstance(v["__merge_by_id"], list) else []:
				walk({k: x for k, x in r.items() if k != "__remove"} if isinstance(r, dict) else r, node.lst, path + "[]", where, patch, out)
			return
		for k, x in v.items():
			if k.startswith("_"):
				continue
			c, label = node.find(k)
			p = (path + "." if path else "") + label
			if c is None:
				out[(where, p)] = out.get((where, p), 0) + 1
			else:
				walk(x, c, p, where, patch, out)
	elif isinstance(v, list) and node.lst is not None:
		for x in v:
			walk(x, node.lst, path + "[]", where, patch, out)


# --- the checks ---

def check_ref(doc):
	seen = set()
	for f in doc["files"]:
		a = f.get("anchor", "?")
		for k in FILE_FIELDS:
			if k not in f:
				flag("reference %s: no \"%s\"" % (a, k))
		if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", a) or a in seen:
			flag("reference %s: anchor not unique or not a-z 0-9 -" % a)
		seen.add(a)
		for k, allowed in (("group", GROUPS), ("status", STATUS), ("format", FORMATS), ("top", TOPS)):
			if f.get(k) not in allowed:
				flag("reference %s: %s \"%s\" isn't one of %s" % (a, k, f.get(k), allowed))
		if f.get("patchable") not in (True, False, "partly"):
			flag("reference %s: patchable must be true, false or \"partly\"" % a)
		want = "docs/%s#%s" % ("MOD_REFERENCE_LARGE.md" if len(f.get("keys", [])) > BIG else "MOD_REFERENCE.md", a)
		if f.get("ref") != want:
			flag("reference %s: ref should be %s" % (a, want))
		keys = set()
		for e in f.get("keys", []):
			for k in KEY_FIELDS:
				if k not in e:
					flag("reference %s %s: no \"%s\"" % (a, e.get("key"), k))
			if e.get("key") in keys:
				flag("reference %s: key %s twice" % (a, e.get("key")))
			keys.add(e.get("key"))
			for t in str(e.get("type", "")).split("|"):
				while t.startswith("array<") and t.endswith(">"):
					t = t[6:-1]
				if t not in BASE_TYPES:
					flag("reference %s %s: type \"%s\" unknown" % (a, e.get("key"), e.get("type")))
	for t in doc.get("todo", []):
		if t.get("anchor") not in seen:
			flag("reference todo: no file %s" % t.get("anchor"))
	slugs = {}
	for f in doc["files"]:  # (a "docs" link "docs/X.md#anchor" must name a heading there)
		for d in f.get("docs", []):
			m = re.fullmatch(r"(docs/[\w.-]+\.md)#([\w-]+)", d)
			if not m:
				continue
			if m.group(1) not in slugs:
				fp = os.path.join(ROOT, *m.group(1).split("/"))
				hs = open(fp, encoding="utf-8").read().splitlines() if os.path.exists(fp) else []
				slugs[m.group(1)] = {_slug(h) for h in hs if h.startswith("#")} | set(re.findall(r'<a id="([^"]+)"', "\n".join(hs)))
			if m.group(2) not in slugs[m.group(1)]:
				flag("reference %s: docs link %s names no heading there" % (f["anchor"], d))


def _slug(heading):
	"""A Markdown heading's anchor, as GitHub makes it."""
	h = heading.lstrip("#").strip().lower()
	return re.sub(r"[^\w\- ]", "", h).replace(" ", "-")


LIT = re.compile(r"\"((?:res://)?data/[^\"\s]*)[^\"]*\"")  # (the path at the start of a string: "data/x.json missing" too)
## Paths the code names that need no entry, and why.
IGNORE = {"data/battlemon.json": "beta_bash.json's old name: read only when beta_bash.json is missing (scripts/cosmetics.gd)"}
RAW = re.compile(r"get_file_as_string\(|get_file_as_bytes\(|FileAccess\.open\(|FileAccess\.open_compressed\(")


def _code(line):
	"""The line less its comment (a # outside a string)."""
	q = None
	for i, c in enumerate(line):
		if q:
			q = None if c == q and line[i - 1] != "\\" else q
		elif c in "\"'":
			q = c
		elif c == "#":
			return line[:i]
	return line


def check_code(pats):
	n = 0
	for path in sorted(glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True)):
		rel = os.path.relpath(path, ROOT).replace("\\", "/")
		text = open(path, encoding="utf-8", errors="replace").read()
		consts = dict(re.findall(r"const\s+([A-Z_0-9]+)\s*(?::=|=)\s*\"((?:res://)?data/[^\"]*)\"", text))
		for i, line in enumerate(text.split("\n"), 1):
			code = _code(line)
			for lit in LIT.findall(code):
				if norm(lit).rstrip("/") in ("data", "") or norm(lit) in IGNORE:
					continue
				n += 1
				if not pats.covers(lit):
					flag("%s:%d names %s: no entry in the reference" % (rel, i, lit))
			if RAW.search(code) and "read_json(" not in code and "WRITE" not in code and not re.search(r"_tests?\.gd$", rel):  # (a save, a test: raw on purpose)
				for lit in LIT.findall(code) + [consts[c] for c in re.findall(r"\b([A-Z_0-9]+)\b", code) if c in consts]:
					e = pats.entry_of(lit) if re.search(r"\.json$", norm(lit)) else None
					if e is not None and e["patchable"] is True:
						flag("%s:%d reads %s raw (not Mods.read_json), but the reference says patchable: yes" % (rel, i, lit))
	return n


def check_files(doc, pats):
	todo = {}
	for t in doc.get("todo", []):
		todo.setdefault(t["anchor"], []).append(str(t.get("key", "")))
	trees = {f["anchor"]: tree(f, todo.get(f["anchor"], [])) for f in doc["files"]}
	out, n_files = {}, 0
	for path in sorted(glob.glob(os.path.join(ROOT, "data", "**", "*"), recursive=True)):
		if os.path.isdir(path) or path.endswith(SKIP_EXT):
			continue
		rel = os.path.relpath(path, ROOT).replace("\\", "/")
		e = pats.entry_of(rel)
		if e is None:
			flag("%s: a data file with no entry in the reference" % rel)
			continue
		n_files += 1
		if rel.endswith(".json") and e["format"] == "json":
			_walk_file(path, rel, e, trees, False, out)
	for mod in sorted(glob.glob(os.path.join(ROOT, "mods_example", "*"))):
		for path in sorted(glob.glob(os.path.join(mod, "**", "*.json"), recursive=True)):
			rel = os.path.relpath(path, mod).replace("\\", "/")
			patch = rel.startswith("patches/")
			target = re.sub(r"^patches/[^/]+/", "", rel) if patch else rel
			e = pats.entry_of(target)
			where = "mods_example/%s/%s" % (os.path.basename(mod), rel)
			if e is None:
				flag("%s: no entry in the reference for %s" % (where, target))
				continue
			n_files += 1
			_walk_file(path, where, e, trees, patch, out)
	for (where, p), n in out.items():
		flag("%s: key %s isn't in the reference%s" % (where, p, " (%d times)" % n if n > 1 else ""))
	return n_files


def _walk_file(path, where, e, trees, patch, out):
	try:
		v = json.load(open(path, encoding="utf-8-sig"))
	except ValueError as err:
		flag("%s: not JSON (%s)" % (where, err))
		return
	walk(v, trees[e["anchor"]], "", "%s [%s]" % (where, e["anchor"]), patch, out)


def code_keys(doc):
	"""Hint list: quoted keys a mod hook's own reader (its first "readers" script) reads (.get("k" / ["k"] / .has("k")) that
	no entry it reads names. Some are other dictionaries' keys (the save, the livery): read the line before adding one."""
	todo = {}
	for t in doc.get("todo", []):
		todo.setdefault(t["anchor"], []).append(str(t.get("key", "")))
	by_script = {}
	for f in doc["files"]:
		for r in f["readers"]:
			by_script.setdefault(r.split(":")[0], []).append(f)
	main = {f["readers"][0].split(":")[0] for f in doc["files"] if f["status"] == "mod" and f["readers"]}  # (a hook's own reader)
	for script, fs in sorted(by_script.items()):
		if script not in main or not os.path.exists(os.path.join(ROOT, script)):
			continue
		known = {s for f in fs for k in [e["key"] for e in f["keys"]] + todo.get(f["anchor"], []) for s in segs(k)}
		text = open(os.path.join(ROOT, script), encoding="utf-8", errors="replace").read()
		used = set(re.findall(r"(?:\.get\(|\[|\.has\()\"([a-z_][a-z0-9_]*)\"", text))
		miss = sorted(u for u in used if u not in known)
		if miss:
			print("CODE KEYS %s (%s): %s" % (script, ", ".join(sorted({f["anchor"] for f in fs})), ", ".join(miss)))


# --- the docs ---

def esc(t):
	"""Plain text for Markdown: <word> paths into code, other < escaped, no line breaks."""
	out = []
	for i, part in enumerate(re.split(r"(`[^`]*`)", str(t).replace("\r", "").replace("\n", " "))):
		if i % 2:
			out.append(part)
			continue
		part = re.sub(r"[\w/.:-]*<[\w*|.-]+>(?:[\w/.-]|<[\w*|.-]+>)*", _code_span, part)
		segs_ = re.split(r"(`[^`]*`)", part)
		out.append("".join(s if j % 2 else s.replace("<", "&lt;") for j, s in enumerate(segs_)))
	return "".join(out)


def _code_span(m):
	s = m.group(0)
	tail = s[len(s.rstrip(".")):]  # (a sentence's full stop stays outside)
	return "`%s`%s" % (s.rstrip("."), tail)


def cell(t):
	return esc(t).replace("|", "\\|")


def jv(v, cut=60):
	s = json.dumps(v, ensure_ascii=False)
	return s if len(s) <= cut else s[:cut - 3] + "..."


def type_cell(t):
	return " or ".join("`%s`" % x for x in str(t).split("|"))


def default_cell(e):
	if e["default"] is None:
		return "required" if e["required"] else "-"
	return "`%s`" % jv(e["default"]).replace("|", "\\|").replace("`", "'")


def range_cell(e):
	r = []
	if e["min"] is not None and e["max"] is not None:
		r.append("%s to %s" % (fmt(e["min"]), fmt(e["max"])))
	elif e["min"] is not None:
		r.append("at least %s" % fmt(e["min"]))
	elif e["max"] is not None:
		r.append("at most %s" % fmt(e["max"]))
	if e["enum"]:
		r.append("one of " + ", ".join("`%s`" % jv(x, 40).strip("\"").replace("|", "\\|") for x in e["enum"]))
	return "; ".join(r) if r else "-"


def fmt(n):
	return ("%d" % n) if isinstance(n, (int, float)) and float(n).is_integer() else str(n)


def yn(v):
	return {True: "yes", False: "no", "partly": "partly"}.get(v, str(v))


def section(f, todo, full, large_link):
	ln = ['<a id="%s"></a>' % f["anchor"], "", "### %s: `%s`" % (esc(f["title"]).replace("`", ""), f["path"]), ""]
	ln.append("- **Path:** `%s`" % f["path"])
	if f["also"]:
		ln.append("- **Also:** %s" % ", ".join("`%s`" % p for p in f["also"]))
	ln.append("- **Status:** %s" % f["status"])
	ln.append("- **Patchable:** %s" % yn(f["patchable"]))
	ln.append("- **Multiplayer key:** %s%s" % (yn(f["mp_key"]), " (Mods.LOCAL_ONLY)" if f["local_only"] else (" (Mods.NET_LOCKED: a mod carrying it is refused)" if f["net_locked"] else "")))
	ln.append("- **New files:** %s" % yn(f["new_files"]))
	ln.append("- **Read by:** %s" % ", ".join("`%s`" % r for r in f["readers"]))
	if f["docs"]:
		ln.append("- **Docs:** %s" % ", ".join("`%s`" % d for d in f["docs"]))
	ln += ["", esc(f["summary"]), ""]
	cues = [m for m in (re.match(r"^Cue kind ([^:]+): (.*)$", n) for n in f["notes"]) if m]
	notes = [n for n in f["notes"] if not re.match(r"^Cue kind ([^:]+): ", n)]
	if notes:
		ln += ["Notes:", ""] + ["- %s" % esc(n) for n in notes] + [""]
	if cues and not full:
		ln += ["Cue kinds: %d, in a table in [MOD_REFERENCE_LARGE.md](MOD_REFERENCE_LARGE.md#%s)." % (len(cues), f["anchor"]), ""]
	elif cues:  # (a list-record language: one row a kind, its form and what it does)
		ln += ["| Cue kind | Form | Meaning |", "|---|---|---|"]
		for m in cues:
			rest = m.group(2)
			at = rest.rfind("]: ")
			form, what = (rest[:at + 1], rest[at + 3:]) if at >= 0 else ("", rest)
			ln.append("| `%s` | `%s` | %s |" % (m.group(1), form.replace("`", "'").replace("|", "\\|"), cell(what)))
		ln.append("")
	for t in todo:
		ln += ["> **TODO** (`%s`): %s" % (t.get("key", ""), esc(t.get("note", "")).replace("TODO: ", "", 1)), ""]
	if f["example"]:
		try:
			ex = json.dumps(json.loads(f["example"]), indent=2, ensure_ascii=False)
		except ValueError:
			ex = f["example"]
		ln += ["Example:", "", "```json", ex, "```", ""]
	keys = f["keys"] if full else [k for k in f["keys"] if len(segs(k["key"])) <= (2 if k["key"].startswith("[]") else 1)]
	if large_link:
		ln += ["Top-level keys only. The full table (%d keys): [MOD_REFERENCE_LARGE.md](MOD_REFERENCE_LARGE.md#%s)." % (len(f["keys"]), f["anchor"]), ""]
	if keys:
		ln += ["| Key | Type | Default | Range | Meaning |", "|---|---|---|---|---|"]
		ln += ["| `%s` | %s | %s | %s | %s |" % (k["key"].replace("|", "\\|"), type_cell(k["type"]), default_cell(k), range_cell(k), cell(k["meaning"])) for k in keys]
		ln.append("")
	elif f["format"] == "json":
		ln += ["No keys of its own (described above).", ""]
	else:
		ln += ["Not JSON: no keys (%s)." % f["format"], ""]
	return ln


HOW = """## How to read this

- Every file a mod can add, replace or patch has a section: where it goes, whether a patch works on it, whether it's in
  the multiplayer join key, what the game does with it, then a table of every key the game reads in it.
- **Path**: the game's path, without `res://`. Put your file at the same path in your mod. `<id>` and the other
  `<words>` are names you choose (a new gun's id, a mission's id).
- **Status**: `mod` a hook made for mods. `tool` a file one of the game's tools saves (SAVE TO MOD). `content` the game's
  own content: you may replace or patch it. `locked` a mod carrying it is refused. `dev` tests only: changing it does
  nothing in the game.
- **Patchable**: `yes` ship only the keys you change, at `patches/<your mod id>/<path>` ([Patch files](#mod-patches)).
  `no` ship the whole file. `partly` some parts of the game read it without your patch (the notes say which).
- **Multiplayer key**: `yes` everyone in a game needs the same file; a player whose file differs is turned away when
  they join.
- **New files**: `yes` a mod may add more files at that path (a new gun, a new mission).
- **Key**: `a.b` is the key `b` inside the object `a`. `a[]` is every item of the list `a` (`[]` alone: the file is a
  list). `<word>` is a key you choose; where only some names work, Range lists them. Keys starting with `_` are
  comments: the game never reads them.
- **Type**: `string` text, `number`, `int` a whole number, `bool` true or false, `object` {...}, `array` [...], `vec3`
  [x, y, z], `color` [r, g, b] or [r, g, b, a] from 0 to 1, or "#rrggbb", `res_path` "res://...", `id` lower case
  letters, digits, - and _, `any` anything. `array<number>`: a list of numbers.
- **Default**: what the game uses when the key is left out. `required`: the file or the record is skipped without it.
  `-`: nothing.
- **Range**: the game holds the value inside it. A value outside is moved to the nearest one, unless the notes say
  it's left out.
- Units: m metres, s seconds, m/s, deg degrees, x times.
- **TODO** lines mark keys that are still being written. Don't rely on them yet.
- The same, as data for tools and AI assistants: `tools/modkit/mod_reference.json` (the modding kit's
  `mod_reference.json`). It also names the script and function that read each key. Long defaults are cut short here
  (`...`): the JSON has them whole.
"""


def write_md(doc):
	todo_by = {}
	for t in doc.get("todo", []):
		todo_by.setdefault(t["anchor"], []).append(t)
	files = doc["files"]
	big = [f for f in files if f["ref"].startswith("docs/MOD_REFERENCE_LARGE.md")]
	head = ["# NEVER DIE IN VAIN: mod reference", "",
		"Every file a mod can add, replace or patch, and every key the game reads in it, read from the game's code"
		" (game version %s, %d files, %d keys)." % (doc["game_version"], len(files), sum(len(f["keys"]) for f in files)),
		"The guides are [MODDING.md](MODDING.md) and the modding kit's README.txt: start there. This is the full list.", "",
		"Made from `tools/modkit/mod_reference.json` by `python tools/check_mod_reference.py --write-md`. Don't edit it by"
		" hand: change the JSON, then run that. The full key tables of the %d largest files are in"
		" [MOD_REFERENCE_LARGE.md](MOD_REFERENCE_LARGE.md)." % len(big), "", HOW, "## Files at a glance", "",
		"| File | Status | Patchable | MP key | Keys | Section |", "|---|---|---|---|---|---|"]
	for f in files:
		head.append("| `%s` | %s | %s | %s | %d | [%s](#%s) |" % (f["path"], f["status"], yn(f["patchable"]), yn(f["mp_key"]),
			len(f["keys"]), cell(f["title"]), f["anchor"]))
	head.append("")
	body = []
	for g in GROUPS:
		gf = [f for f in files if f["group"] == g]
		if not gf:
			continue
		body += ["## %s" % g, ""]
		for f in gf:
			body += section(f, todo_by.get(f["anchor"], []), f not in big, f in big)
	body += ["## Still being written (TODO)", "", "Keys other work is adding right now. Each is also under its file above.", ""]
	body += ["- [%s](#%s) `%s`: %s" % (t["anchor"], t["anchor"], t.get("key", ""), esc(t.get("note", "")).replace("TODO: ", "", 1)) for t in doc.get("todo", [])]
	body.append("")
	_put(MD, head + body)
	large = ["# NEVER DIE IN VAIN: mod reference, the largest files", "",
		"The full key tables of the files with more than %d keys. Their sections, notes and top-level keys are in"
		" [MOD_REFERENCE.md](MOD_REFERENCE.md), with how to read the tables. Made from"
		" `tools/modkit/mod_reference.json` by `python tools/check_mod_reference.py --write-md`: don't edit it by hand." % BIG, ""]
	for f in big:
		large += section(f, todo_by.get(f["anchor"], []), True, False)
	_put(MD_LARGE, large)


def _put(path, lines):
	text = "\n".join(lines).rstrip("\n") + "\n"
	tmp = path + ".tmp"
	open(tmp, "w", encoding="utf-8", newline="\n").write(text)
	os.replace(tmp, path)
	print("WROTE %s (%d KB)" % (os.path.relpath(path, ROOT), len(text.encode("utf-8")) // 1024))


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("--write-md", action="store_true")
	ap.add_argument("--code-keys", action="store_true")
	a = ap.parse_args()
	doc = json.load(open(REF, encoding="utf-8"))
	check_ref(doc)
	if a.write_md:
		write_md(doc)
	pats = Patterns(doc["files"])
	n_lit = check_code(pats)
	n_files = check_files(doc, pats)
	if a.code_keys:
		code_keys(doc)
	print("MOD REFERENCE %s: %d files, %d keys in the reference; %d data/ paths named in the code; %d game and example files walked; %d flagged" % (
		"PASS" if not flags else "FAIL", len(doc["files"]), sum(len(f["keys"]) for f in doc["files"]), n_lit, n_files, len(flags)))
	sys.exit(1 if flags else 0)


if __name__ == "__main__":
	main()
