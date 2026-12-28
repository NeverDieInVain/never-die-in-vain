#!/usr/bin/env python
"""A PLAYER'S UPDATE, REHEARSED (the Developer 2026-12-27): an old release with mods on, a translation, an own mission and saves; each
update zip unzipped over it, in order; the game started as a player starts it (no arguments) before and after each one.

  python tools/update_rehearsal.py <folder with the old release unzipped> <update.zip> [<update.zip> ...]

What has to hold after each: the game starts clean on the new version with its patch on; the same mods load and none is refused; the
translation is read; the saves, mods, mission and .po are byte for byte what they were (the game may add to settings.cfg).
APPDATA points at a folder of the rehearsal's own, so nobody's real saves are read or written. Headless. About a minute a start.
"""
import hashlib, os, re, shutil, subprocess, sys, zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GODOT = os.environ.get("GODOT") or os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe")
game, zips = os.path.abspath(sys.argv[1]), [os.path.abspath(z) for z in sys.argv[2:]]
home = os.path.join(os.path.dirname(game), "update_rehearsal")
user = os.path.join(home, "Godot", "app_userdata", "NDIV")
FLAG = os.path.join(user, "mods_starting.flag")
env = dict(os.environ, APPDATA=home)
bad = []


def ok(yes, what):
    print("%s  %s" % ("PASS" if yes else "FAIL", what), flush=True)
    if not yes:
        bad.append(what)


def run(cmd, cwd, t=280):
    p = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, timeout=t)
    return p.returncode, (p.stdout + p.stderr).decode("utf8", "replace")


def mine():
    """What's the player's: path -> hash."""
    out = {}
    for top in [os.path.join(game, "mods"), os.path.join(game, "user-dropbox"), user]:
        for d, ds, fs in os.walk(top):
            ds[:] = [x for x in ds if x not in ("MODDING_KIT", "logs", "crash", "crash_test", "shader_cache", "build_cache", "test_saves", "vulkan", "bugreports")]
            for n in fs:
                p = os.path.join(d, n)
                r = os.path.relpath(p, os.path.dirname(game)).replace("\\", "/")
                if top != user or n in ("pilot.json", "account.json", "settings.cfg") or "/operations/" in r:
                    out[r] = hashlib.md5(open(p, "rb").read()).hexdigest()
    return out


def saves():
    rc, o = run([GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/update_rehearsal.gd"], ROOT)
    if os.path.exists(FLAG):
        os.remove(FLAG)  # (the project's own run of a script: no menu to reach)
    m = re.search(r"REHEARSAL pilot .*", o)
    return m.group(0).strip() if m else "nothing read (exit %d): %s" % (rc, o[-600:])


def start(what):
    """The game as a player starts it. -> its log's lines worth comparing."""
    rc, o = run([os.path.join(game, "NDIV.exe"), "--headless", "--render-thread", "safe", "--audio-driver", "Dummy", "--quit-after", "4000"], game)
    open(os.path.join(home, what + ".log"), "w", encoding="utf8").write(o)
    ver = re.search(r"SESSION \S+\s+(\S+)", o)
    mods = sorted(set(re.findall(r"MODS: loaded (\S+ \S+)", o)))
    lang = re.search(r"LANGUAGE fr: (\d+) texts", o)
    err = [l for l in o.splitlines() if re.search(r"SCRIPT ERROR|Parse Error|PATCH PACK.*(wrong|broken|refused)", l)]
    ok(rc == 0 and not err, "%s: starts and closes clean (exit %d) %s" % (what, rc, err[:3]))
    ok(not os.path.exists(FLAG), "%s: the menu was reached with the mods on (no safe mode next time)" % what)
    ok("CRASH previous session" not in o, "%s: no crash report from the start before" % what)
    return {"version": ver.group(1) if ver else "?", "mods": mods, "lang": int(lang.group(1)) if lang else 0, "log": o}


# --- the old install, lived in ---
if not os.path.isdir(user):
    os.makedirs(os.path.join(user, "operations"))
    for m in ["example_patch", "example_equipment", "example_beta_class"]:
        subprocess.run([sys.executable, os.path.join(ROOT, "tools/make_mod_zip.py"), os.path.join(ROOT, "mods_example", m), os.path.join(game, "mods", m + ".zip")], check=True, capture_output=True, cwd=ROOT)
    shutil.copy(os.path.join(ROOT, "tools/mission_kit/op_examples/takane-intercept.json"), os.path.join(user, "operations", "takane-intercept.json"))
    # (a translation made with the old release's own template: the English with marks on)
    pot = os.path.join(game, "mods", "MODDING_KIT", "ndiv.pot")
    sys.path.insert(0, os.path.join(ROOT, "tools", "localisation"))
    t = open(pot, encoding="utf8").read()
    parts = t.split("\n\n")
    parts[0] = re.sub(r'"Plural-Forms:[^\n]*', lambda _: '"Plural-Forms: nplurals=2; plural=(n > 1);\\\\n"'.replace("\\\\", "\\"), parts[0]).replace("#, fuzzy\n", "")
    for i in range(1, len(parts)):
        a = re.search(r'^msgid ((?:"[^\n]*"\n?)+)', parts[i], re.M)
        if a and "msgid_plural" not in parts[i]:
            parts[i] = re.sub(r'^msgstr ""$', lambda _: "msgstr " + a.group(1).strip(), parts[i], flags=re.M)
    open(os.path.join(game, "user-dropbox", "fr.po"), "w", encoding="utf8", newline="\n").write("\n\n".join(parts))
made = saves()
print("     " + made)
ok("pilot BLOSSOM" in made and "language fr" in made, "the old install's saves")
was = start("0_before")
print("     %s, mods %s, %d texts translated" % (was["version"], was["mods"], was["lang"]))
ok(len(was["mods"]) >= 4 and was["lang"] > 1000, "the old install has its mods and its translation on")
before = mine()
base = os.path.getmtime(os.path.join(game, "NDIV.pck")), os.path.getsize(os.path.join(game, "NDIV.pck"))

for i, z in enumerate(zips, 1):
    names = zipfile.ZipFile(z).namelist()
    print("\n%s: %d files, %.0f MB" % (os.path.basename(z), len(names), os.path.getsize(z) / 1e6))
    ok(not any(n.startswith("user-dropbox/") and not n.endswith("README.txt") for n in names) and "NDIV.pck" not in names, "nothing of the player's and no base pack in it")
    zipfile.ZipFile(z).extractall(game)
    now = mine()
    ok(now == before, "unzipping it touched nothing of the player's: %s" % [k for k in set(now) | set(before) if now.get(k) != before.get(k)])
    r = start("%d_after" % i)
    print("     %s, mods %s, %d texts translated" % (r["version"], r["mods"], r["lang"]))
    ok(r["version"] != was["version"] and r["version"] != "?", "a new version: %s" % r["version"])
    ok("PATCH PACK NDIV_patch.pck on NDIV.pck" in r["log"], "with its patch on")
    ok(r["mods"] == was["mods"], "the same mods load")
    ok(r["lang"] > 1000, "the old translation is still read")
    now = mine()
    diff = [k for k in set(now) | set(before) if now.get(k) != before.get(k)]
    ok(all(k.endswith("settings.cfg") for k in diff), "the saves, mods and mission are as they were (changed: %s)" % diff)
    s = saves()
    ok(s == made, "read back: %s" % s)
    was, before = r, mine()
ok((os.path.getmtime(os.path.join(game, "NDIV.pck")), os.path.getsize(os.path.join(game, "NDIV.pck"))) == base, "the base pack was never touched")
print("\nUPDATE REHEARSAL: %s  (logs: %s)" % ("PASS" if not bad else "FAIL (%d)" % len(bad), home))
sys.exit(1 if bad else 0)
