"""Flag `"...%d..." % [...]` formats whose arguments are not numbers.

  python tools/fmt_lint.py                 every scripts/**/*.gd; exit 1 if any BAD
  python tools/fmt_lint.py --maybe         also list MAYBE lines (values that can be null / text)
  python tools/fmt_lint.py FILE...         only those files

Why: "%d" / "%f" / "%x" / "%o" / "%c" fed a String, a bool, null, a Vector or an Array, in the
`"..." % [a, b]` form, prints "ERROR: String formatting error: a number is required."
(variant_op.h:770, the engine's checked String % Array) and the line comes out unformatted; the script
goes on. (`"%d" % v` with an untyped v stops the function with a SCRIPT ERROR instead.) That error was
the last line of the Godot log before the NDIV.exe+0x283BA03 crash on several player reports (list
item 75, 2026-12-21). A bool counts: "%d" % [true] fails.

BAD   = the argument is plainly not a number (text, bool, null, a vector, a typed String / bool
        variable, a call whose return type is text), or the count of arguments is wrong.
MAYBE = can be a non-number at run time: Dictionary.get(k) / get_meta(k) with no default (null),
        .get(k, "text"), a property that some script declares as text / bool. Cast at the source
        (int(...), float(...)) or use %s.
Reads the scripts as text (types from declarations, not a real type check): a value from a Dictionary
or JSON it can't see into. A line holding "# fmt-ok" is skipped (say why after it).
"""
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
NUMERIC = set("doxXfc")
NON_NUM_TYPES = {"String", "StringName", "bool", "NodePath", "Array", "Dictionary", "Vector2", "Vector2i",
                 "Vector3", "Vector3i", "Vector4", "Vector4i", "Color", "Transform3D", "Transform2D", "Basis",
                 "Quaternion", "Rect2", "Rect2i", "AABB", "Plane", "Callable", "Signal", "PackedStringArray",
                 "PackedByteArray", "PackedInt32Array", "PackedInt64Array", "PackedFloat32Array",
                 "PackedFloat64Array", "PackedVector2Array", "PackedVector3Array", "PackedColorArray"}
NUM_TYPES = {"int", "float"}
STR_METHODS = {"to_upper", "to_lower", "capitalize", "strip_edges", "substr", "left", "right", "replace",
               "replacen", "join", "pad_zeros", "pad_decimals", "get_file", "get_basename", "get_extension",
               "get_base_dir", "trim_prefix", "trim_suffix", "c_escape", "format", "repeat", "lpad", "rpad",
               "to_snake_case", "to_camel_case", "to_pascal_case", "get_slice", "md5_text", "sha256_text",
               "uri_encode", "xml_escape", "path_join", "erase", "insert", "reverse", "dedent", "indent",
               "strip_escapes", "get_class", "get_path", "to_json"}
BOOL_METHODS = {"is_empty", "begins_with", "ends_with", "contains", "containsn", "has", "has_meta",
                "has_method", "has_node", "has_signal", "is_valid", "is_null", "is_inside_tree",
                "is_queued_for_deletion", "is_connected", "is_playing", "is_visible_in_tree", "is_finite",
                "is_zero_approx", "is_equal_approx", "is_valid_int", "is_valid_float", "file_exists",
                "dir_exists", "is_action_pressed", "is_pressed", "is_stopped", "is_processing"}
STR_FUNCS = {"str", "String", "StringName", "tr", "tr_n", "var_to_str", "type_string", "error_string",
             "NodePath", "JSON.stringify", "char"}
BOOL_FUNCS = {"is_instance_valid", "is_nan", "is_inf", "is_finite", "is_zero_approx", "is_equal_approx",
              "is_same", "bool"}
NONNUM_CTORS = {"Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i", "Color", "Array",
                "Dictionary", "Rect2", "Rect2i", "Transform3D", "Basis", "Quaternion", "AABB", "PackedStringArray"}
STR_ATTRS = {"name", "text", "resource_path", "resource_name", "scene_file_path"}
VEC_ATTRS = {"position", "global_position", "origin", "rotation", "global_rotation", "basis", "transform",
             "global_transform", "velocity", "linear_velocity", "scale"}


# ---------------------------------------------------------------- tokenizer
TOK_RE = re.compile(r"""
	(?P<nl>\n) |
	(?P<ws>[ \t\r]+|\\\n) |
	(?P<comment>\#[^\n]*) |
	(?P<str>(?:[r&^]|r&|&r)?(?:\"\"\"(?:\\.|[^\\])*?\"\"\"|'''(?:\\.|[^\\])*?'''|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')) |
	(?P<num>0x[0-9a-fA-F_]+|0b[01_]+|(?:\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:[eE][-+]?\d+)?) |
	(?P<name>[A-Za-z_]\w*) |
	(?P<op>\*\*=|<<=|>>=|\*\*|==|!=|<=|>=|&&|\|\||<<|>>|->|:=|\+=|-=|\*=|/=|%=|&=|\|=|\^=|[-+*/%<>=!&|^~.,:;()\[\]{}@$?])
""", re.X | re.S)


class Tok:
	__slots__ = ("k", "v", "line", "depth")

	def __init__(self, k, v, line, depth):
		self.k, self.v, self.line, self.depth = k, v, line, depth

	def __repr__(self):
		return f"{self.k}:{self.v!r}"


def tokenize(src):
	toks, line, depth, i = [], 1, 0, 0
	while i < len(src):
		m = TOK_RE.match(src, i)
		if m is None:
			i += 1
			continue
		k = m.lastgroup
		v = m.group(k)
		if k == "op" and v in "([{":
			toks.append(Tok(k, v, line, depth))
			depth += 1
		elif k == "op" and v in ")]}":
			depth = max(0, depth - 1)
			toks.append(Tok(k, v, line, depth))
		elif k == "nl":
			if depth == 0:
				toks.append(Tok("nl", v, line, depth))
		elif k not in ("ws", "comment"):
			toks.append(Tok(k, v, line, depth))
		line += v.count("\n")
		i = m.end()
	return toks


def str_value(v):
	v = v.lstrip("r&^")
	for q in ('"""', "'''", '"', "'"):
		if v.startswith(q) and v.endswith(q) and len(v) >= 2 * len(q):
			return v[len(q):-len(q)]
	return v


SPEC_RE = re.compile(r"%([-+0-9.*]*)([A-Za-z%]?)")


def specs_of(fmt):
	"""The conversion chars, in order; '*' widths count as their own numeric slot ('*')."""
	out = []
	for m in SPEC_RE.finditer(fmt):
		flags, conv = m.group(1), m.group(2)
		if conv == "%" and flags == "":
			continue
		out.extend("*" * flags.count("*"))
		out.append(conv or "?")
	return out


# ---------------------------------------------------------------- expressions
def postfix_end(toks, j):
	"""Index after one unary/postfix expression starting at toks[j] (what '%' binds to on its right)."""
	n = len(toks)
	while j < n and toks[j].k == "op" and toks[j].v in ("-", "+", "!", "~"):
		j += 1
	if j < n and toks[j].k == "name" and toks[j].v == "not":
		j += 1
	if j >= n:
		return j
	if toks[j].k == "op" and toks[j].v in "([{":
		j = match_close(toks, j) + 1
	else:
		j += 1
	while j < n:
		t = toks[j]
		if t.k == "op" and t.v == "." and j + 1 < n and toks[j + 1].k == "name":
			j += 2
		elif t.k == "op" and t.v in "([" :
			j = match_close(toks, j) + 1
		else:
			break
	return j


def match_close(toks, j):
	d0 = toks[j].depth
	pair = {"(": ")", "[": "]", "{": "}"}[toks[j].v]
	k = j + 1
	while k < len(toks):
		if toks[k].k == "op" and toks[k].v == pair and toks[k].depth == d0:
			return k
		k += 1
	return len(toks) - 1


def split_args(toks, a, b):
	"""toks[a:b] is the inside of [...]: split at its own commas."""
	out, cur = [], []
	if a >= b:
		return out
	d0 = toks[a].depth
	for t in toks[a:b]:
		if t.k == "op" and t.v == "," and t.depth == d0:
			out.append(cur)
			cur = []
		else:
			cur.append(t)
	if cur:
		out.append(cur)
	return out


def text_of(ts):
	s = ""
	for t in ts:
		if s and (t.k in ("name", "num", "str") and (s[-1].isalnum() or s[-1] in "_\"'")):
			s += " "
		s += t.v
	return s


# ---------------------------------------------------------------- types known in a file
FUNC_RE = re.compile(r"^(\s*)(?:static\s+)?func\s+(\w+)\s*\(([^)]*)\)\s*(?:->\s*([\w.]+))?", re.M)
VAR_RE = re.compile(r"^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?(?:var|const)\s+(\w+)\s*(?::\s*([\w.]+))?\s*(:?=)?\s*(.*)$")


def _close_paren(s, i):
	"""Index of the ')' / ']' / '}' closing s[i], skipping strings; -1 if none."""
	pair = {"(": ")", "[": "]", "{": "}"}[s[i]]
	d, q, k = 0, None, i
	while k < len(s):
		c = s[k]
		if q:
			if c == "\\":
				k += 2
				continue
			if c == q:
				q = None
		elif c in "\"'":
			q = c
		elif c in "([{":
			d += 1
		elif c in ")]}":
			d -= 1
			if d == 0:
				return k if c == pair else -1
		k += 1
	return -1


def _rest(s, k):
	r = s[k:].strip()
	return "" if r.startswith("#") else r


def infer_literal(rhs):
	"""The type of a `:=` right-hand side when it is plainly one thing; None when unsure."""
	rhs = rhs.strip()
	if not rhs:
		return None
	m = re.match(r'^(?:&|\^)?"(?:\\.|[^"\\])*"', rhs) or re.match(r"^'(?:\\.|[^'\\])*'", rhs)
	if m:
		r = _rest(rhs, m.end())
		if r == "" or r[0] in "%+":
			return "StringName" if rhs[0] == "&" else "NodePath" if rhs[0] == "^" else "String"
		return None
	if re.match(r"^(true|false)\s*(#.*)?$", rhs):
		return "bool"
	if re.match(r"^-?[\d.][\d_.eE]*\s*(#.*)?$", rhs):
		return "float" if re.match(r"^-?\d*\.\d|^-?\d+e", rhs) else "int"
	m = re.match(r"^(\w+)\(", rhs)
	if m:
		e = _close_paren(rhs, m.end() - 1)
		if e < 0 or _rest(rhs, e + 1) != "":
			return None
		f = m.group(1)
		if f in ("str", "String"):
			return "String"
		if f in ("int", "float", "bool"):
			return f
		if f in NONNUM_CTORS:
			return f
		return None
	if rhs[0] in "[{":
		e = _close_paren(rhs, 0)
		if e >= 0 and _rest(rhs, e + 1) == "":
			return "Array" if rhs[0] == "[" else "Dictionary"
	return None


def _indent(ln):
	return len(ln) - len(ln.lstrip("\t "))


class FileTypes:
	"""Declared types, scope-aware enough: class level, function params, and locals (a local holds from its
	line to the end of its block; an untyped local hides an outer typed one). Return types of this file's funcs."""

	def __init__(self, src):
		self.lines = src.split("\n")
		self.cls = {}
		self.cls_all = {}  # member name -> {types} (inner classes' members too; "?" untyped)
		self.ret = {}
		self.funcs = []   # [start, end, {param: type}]
		self.locals = {}  # name -> [(line, end_line, type or None)]
		cur = None        # [start, end, {param: type}, indent of its func line]
		pending = []      # locals waiting for their block end: (name, line, indent, type)
		nl = len(self.lines)
		for i, ln in enumerate(self.lines, 1):
			st = ln.strip()
			if not st or st.startswith("#"):
				continue
			ind = _indent(ln)
			keep = []
			for (nm, l0, i0, t) in pending:
				if ind < i0:
					self.locals.setdefault(nm, []).append((l0, i - 1, t))
				else:
					keep.append((nm, l0, i0, t))
			pending = keep
			if cur and ind <= cur[3]:
				cur[1] = i - 1
				cur = None
			fm = FUNC_RE.match(ln)
			if fm:
				if fm.group(4):
					self.ret[fm.group(2)] = fm.group(4)
				cur = [i, nl, {}, ind]
				self.funcs.append(cur)
				for q in fm.group(3).split(","):
					pm = re.match(r"\s*(\w+)\s*(?::\s*([\w.]+))?\s*(:?=)?\s*(.*)", q)
					if pm and pm.group(1):
						cur[2][pm.group(1)] = pm.group(2) or (infer_literal(pm.group(4)) if pm.group(3) == ":=" else None)
				continue
			# a lambda's params hide outer names on its line and in its body
			for lm in re.finditer(r"\bfunc\s*\w*\s*\(([^)]*)\)", ln):
				for q in lm.group(1).split(","):
					pm = re.match(r"\s*(\w+)\s*(?::\s*([\w.]+))?", q)
					if pm and pm.group(1):
						pending.append((pm.group(1), i, ind + 1, pm.group(2)))
						self.locals.setdefault(pm.group(1), []).append((i, i, pm.group(2)))
			vm = VAR_RE.match(ln)
			if vm:
				t = vm.group(3) or (infer_literal(vm.group(5)) if vm.group(4) == ":=" else None)
				if cur is None:
					self.cls_all.setdefault(vm.group(2), set()).add(t or "?")
					if t:
						self.cls[vm.group(2)] = t
				else:
					pending.append((vm.group(2), i, ind, t))
				continue
			fm2 = re.match(r"^(\s+)for\s+(\w+)\s*(?::\s*(\w+))?\s+in\b", ln)
			if fm2 and cur:
				pending.append((fm2.group(2), i, ind + 1, fm2.group(3)))
				self.locals.setdefault(fm2.group(2), []).append((i, i, fm2.group(3)))
		for (nm, l0, i0, t) in pending:
			self.locals.setdefault(nm, []).append((l0, nl, t))

	def type_of(self, name, line):
		best = None
		for (l0, l1, t) in self.locals.get(name, ()):
			if l0 <= line <= l1 and (best is None or l0 > best[0]):
				best = (l0, t)
		if best is not None:
			return best[1]
		best = None
		for f in self.funcs:
			if f[0] <= line <= f[1] and f[3] >= (best[3] if best else -1) and name in f[2]:
				best = f
		if best is not None:
			return best[2][name]
		return self.cls.get(name)


GLOBAL_RET = {}   # method name -> return type, when every script that defines it agrees
GLOBAL_PROP = {}  # property name -> type, when every script that declares it agrees


def build_globals(paths):
	rets, props = {}, {}
	for p in paths:
		try:
			src = open(p, encoding="utf-8").read().replace("\r\n", "\n")
		except (OSError, UnicodeDecodeError):
			continue
		for m in FUNC_RE.finditer(src):
			rets.setdefault(m.group(2), set()).add(m.group(4) or "?")
		for k, ts in FileTypes(src).cls_all.items():
			props.setdefault(k, set()).update(ts)
	for k, s in rets.items():
		if len(s) == 1 and "?" not in s:
			GLOBAL_RET[k] = next(iter(s))
	for k, s in props.items():
		if len(s) == 1 and "?" not in s:
			GLOBAL_PROP[k] = next(iter(s))


# ---------------------------------------------------------------- one argument
def top_level(ts):
	if not ts:
		return []
	d0 = min(t.depth for t in ts)
	return [t for t in ts if t.depth == d0 and not (t.k == "op" and t.v in ")]}")]


def classify(ts, conv, ft, line):
	"""-> (level, why) with level 'BAD' / 'MAYBE' / None."""
	if not ts:
		return None, ""
	src = text_of(ts)
	top = top_level(ts)
	first = ts[0]
	# A ternary at the top: check both branches.
	names_top = [t.v for t in top if t.k == "name"]
	if "if" in names_top and "else" in names_top:
		i_if = next(i for i, t in enumerate(ts) if t.k == "name" and t.v == "if" and t.depth == top[0].depth)
		i_else = next(i for i, t in enumerate(ts) if t.k == "name" and t.v == "else" and t.depth == top[0].depth)
		a = classify(ts[:i_if], conv, ft, line)
		b = classify(ts[i_else + 1:], conv, ft, line)
		for r in (a, b):
			if r[0] == "BAD":
				return r
		for r in (a, b):
			if r[0] == "MAYBE":
				return r
		return None, ""
	# Booleans.
	for t in top:
		if t.k == "op" and t.v in ("==", "!=", "<", ">", "<=", ">=", "&&", "||", "!"):
			return "BAD", f"'{src}' is a bool"
		if t.k == "name" and t.v in ("and", "or", "not", "in", "is", "true", "false"):
			return "BAD", f"'{src}' is a bool"
	if first.k == "name" and first.v == "null" and len(ts) == 1:
		return "BAD", "null"
	# Text.
	if first.k == "str" and len(ts) == 1:
		if conv == "c" and len(str_value(first.v)) == 1:
			return None, ""
		return "BAD", f"text {src}"
	if first.k == "str":
		return "BAD", f"text {src}"
	ops_top = [t.v for t in top if t.k == "op"]
	if "%" in ops_top and any(t.k == "str" for t in top):
		return "BAD", f"'{src}' is a formatted text"
	if "+" in ops_top and any(t.k == "str" for t in top):
		return "BAD", f"'{src}' is text"
	# Arithmetic at the top level: a number unless an operand is plainly text (handled above).
	if any(v in ("+", "-", "*", "/", "%", "**") for v in ops_top[1:] if v) and not (len(ops_top) and ops_top[0] in "-+" and len(ops_top) == 1 and top[0].v in "-+"):
		arith = True
	else:
		arith = False
	# Leading call / constructor.
	if first.k == "name" and len(ts) > 1 and ts[1].k == "op" and ts[1].v == "(" and match_close(ts, 1) == len(ts) - 1:
		f = first.v
		if f in ("int", "float", "roundi", "floori", "ceili", "absi", "absf", "abs", "round", "floor", "ceil",
				 "clampi", "clampf", "clamp", "mini", "maxi", "minf", "maxf", "min", "max", "snappedf", "snappedi",
				 "sqrt", "pow", "lerpf", "lerp", "len", "sign", "signi", "signf", "posmod", "fposmod", "randi",
				 "randf", "randi_range", "randf_range", "wrapi", "wrapf", "remap", "deg_to_rad", "rad_to_deg",
				 "inverse_lerp", "move_toward", "hash", "ord", "fmod", "exp", "log", "sin", "cos", "atan2"):
			return None, ""
		if f in STR_FUNCS:
			return "BAD", f"'{src}' is text"
		if f in BOOL_FUNCS:
			return "BAD", f"'{src}' is a bool"
		if f in NONNUM_CTORS:
			return "BAD", f"'{src}' is a {f}"
		rt = ft.ret.get(f) or GLOBAL_RET.get(f)
		if rt in NON_NUM_TYPES:
			return "BAD", f"{f}() returns {rt}"
		return None, ""
	if arith:
		return None, ""
	# Postfix chains: look at the last link.
	last = ts[-1]
	if last.k == "op" and last.v == ")":
		o = None
		d = last.depth
		for k in range(len(ts) - 2, -1, -1):
			if ts[k].k == "op" and ts[k].v == "(" and ts[k].depth == d:
				o = k
				break
		if o is not None and o >= 1 and ts[o - 1].k == "name":
			meth = ts[o - 1].v
			dotted = o >= 2 and ts[o - 2].k == "op" and ts[o - 2].v == "."
			inner = split_args(ts, o + 1, len(ts) - 1)
			if dotted and meth in STR_METHODS:
				return "BAD", f"'{src}' is text (.{meth}())"
			if dotted and (meth in BOOL_METHODS or meth.startswith("is_") or meth.startswith("has_")):
				return "BAD", f"'{src}' is a bool (.{meth}())"
			if meth in ("get", "get_meta", "get_value", "get_setting") and dotted or meth == "get_meta":
				need = 2 if meth in ("get", "get_meta") else 3 if meth == "get_value" else 2
				if len(inner) < need:
					return "MAYBE", f"'{src}' is null when the key is missing (no default)"
				dflt = inner[need - 1]
				if dflt and dflt[0].k == "str":
					return "MAYBE", f"'{src}' has a text default"
				if dflt and len(dflt) == 1 and dflt[0].k == "name" and dflt[0].v in ("null", "true", "false"):
					return "MAYBE", f"'{src}' defaults to {dflt[0].v}"
				return None, ""
			rt = (ft.ret.get(meth) if not dotted else None) or GLOBAL_RET.get(meth)
			if rt in NON_NUM_TYPES:
				return "BAD", f"{meth}() returns {rt}"
			if meth.startswith("is_") or meth.startswith("has_"):
				return "MAYBE", f"'{src}' looks like a bool"
		return None, ""
	if last.k == "name":
		dotted = len(ts) >= 2 and ts[-2].k == "op" and ts[-2].v == "."
		if not dotted and len(ts) == 1:
			if last.v in ("true", "false"):
				return "BAD", f"'{src}' is a bool"
			t = ft.type_of(last.v, line)
			if t in NON_NUM_TYPES:
				return "BAD", f"'{src}' is declared {t}"
			return None, ""
		if dotted:
			if last.v in STR_ATTRS:
				return "MAYBE", f"'{src}' is usually text (.{last.v})"
			if last.v in VEC_ATTRS:
				return "MAYBE", f"'{src}' is usually a vector (.{last.v})"
			if len(ts) == 3 and ts[0].k == "name" and ts[0].v == "self":
				t = ft.type_of(last.v, line) or GLOBAL_PROP.get(last.v)
			else:
				t = GLOBAL_PROP.get(last.v)
			if t in NON_NUM_TYPES:
				return "MAYBE", f"'{src}': .{last.v} is declared {t} in the scripts"
	return None, ""


# ---------------------------------------------------------------- one file
def lint_file(path, show_maybe):
	try:
		src = open(path, encoding="utf-8").read().replace("\r\n", "\n")
	except (OSError, UnicodeDecodeError):
		return []
	toks = tokenize(src)
	ft = FileTypes(src)
	consts = {}
	for m in re.finditer(r'^\s*const\s+(\w+)\s*(?::\s*String)?\s*:?=\s*("(?:\\.|[^"\\\n])*")\s*$', src, re.M):
		consts[m.group(1)] = str_value(m.group(2))
	lines = src.split("\n")
	out = []
	n = len(toks)
	for i, t in enumerate(toks):
		if not (t.k == "op" and t.v == "%") or i == 0 or i + 1 >= n:
			continue
		left = toks[i - 1]
		fmt = None
		if left.k == "str":
			fmt = str_value(left.v)
		elif left.k == "op" and left.v == ")" and i >= 4:
			o = None
			for k in range(i - 2, -1, -1):
				if toks[k].k == "op" and toks[k].v == "(" and toks[k].depth == left.depth:
					o = k
					break
			if o is not None and o >= 1 and toks[o - 1].k == "name" and toks[o - 1].v in ("tr", "TranslationServer.translate") and toks[o + 1].k == "str":
				fmt = str_value(toks[o + 1].v)
		elif left.k == "name" and left.v in consts:
			fmt = consts[left.v]
		if fmt is None:
			continue
		specs = specs_of(fmt)
		if not specs:
			continue
		ln = left.line
		if "fmt-ok" in lines[ln - 1] or "fmt-ok" in lines[t.line - 1]:
			continue
		r = toks[i + 1]
		end = postfix_end(toks, i + 1)
		if r.k == "op" and r.v == "[" and end == match_close(toks, i + 1) + 1:
			args = split_args(toks, i + 2, end - 1)
			if len(args) != len(specs) and "?" not in specs:
				out.append(("BAD", path, ln, f"{len(specs)} format slots, {len(args)} values: {fmt!r}"))
		else:
			args = [toks[i + 1:end]]
			if len(specs) > 1:
				continue  # one value for several slots: an Array variable, can't see inside
		bad_conv = [c for c in specs if c not in "doxXfcsv*"]
		if bad_conv:
			out.append(("BAD", path, ln, f"unsupported format character {bad_conv[0]!r} in {fmt!r}"))
		for conv, a in zip(specs, args):
			if conv not in NUMERIC and conv != "*":
				continue
			lvl, why = classify(a, conv, ft, a[0].line if a else ln)
			if lvl == "BAD" or (lvl == "MAYBE" and show_maybe):
				out.append((lvl, path, a[0].line if a else ln, f"%{conv} <- {why}   [{fmt!r}]"))
	return out


def main(argv):
	show_maybe = "--maybe" in argv
	files = [a for a in argv if not a.startswith("--")]
	all_gd = []
	for d, _, fs in os.walk(os.path.join(ROOT, "scripts")):
		for f in fs:
			if f.endswith(".gd"):
				all_gd.append(os.path.join(d, f))
	all_gd.sort()
	build_globals(all_gd)
	targets = [os.path.abspath(f) for f in files] if files else all_gd
	res = []
	for p in targets:
		res.extend(lint_file(p, show_maybe))
	nbad = 0
	for lvl, p, ln, msg in res:
		rel = os.path.relpath(p, ROOT).replace("\\", "/")
		print(f"FMT {lvl} {rel}:{ln}: {msg}")
		nbad += lvl == "BAD"
	nmaybe = sum(1 for r in res if r[0] == "MAYBE")
	tail = f", {nmaybe} maybe" if show_maybe else ""
	print(f"FMT LINT {'PASS' if nbad == 0 else 'FAIL'}: {len(targets)} scripts, {nbad} bad{tail}")
	return 1 if nbad else 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
