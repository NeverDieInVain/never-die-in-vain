#!/usr/bin/env python
"""The patch pack on a tiny project of its own (~30 s, headless, touches nothing of the game): the release engine with a base
pack alone, with a patch (a file changed, one added, one removed, a new class, a new version number), with a patch for another
pack, with one cut short and with a base cut short.  python tools/patch_pack_test.py   Prints PATCH PACK TEST: PASS / FAIL."""
import os, re, shutil, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import patch_pack

GODOT = os.environ.get("GODOT", os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"))
ENGINE = re.search(r'custom_template/release="(.*?)"', open("export_presets.cfg", encoding="utf8").read())[1]
if len(sys.argv) > 1:
    ENGINE = sys.argv[1]
T = tempfile.mkdtemp(prefix="patch_pack_")
P, G = os.path.join(T, "p"), os.path.join(T, "g")
os.makedirs(P); os.makedirs(G)
bad = []


def put(name, text):
    with open(os.path.join(P, name), "w", encoding="utf8", newline="\n") as f:
        f.write(text)


def godot(*a):
    r = subprocess.run([GODOT, "--headless", "--audio-driver", "Dummy", "--path", P, *a], capture_output=True, text=True, errors="replace", timeout=120)
    return r.stdout + r.stderr


def project(ver, main):
    put("project.godot", 'config_version=5\n[application]\nconfig/name="pp"\nconfig/version="%s"\nrun/main_scene="res://m.tscn"\nconfig/features=PackedStringArray("4.7")\n' % ver)
    put("m.gd", main)


def run(what, want, code, folder=G):
    r = subprocess.run([os.path.join(folder, "T.exe"), "--headless", "--audio-driver", "Dummy", "--quit-after", "5"], capture_output=True, text=True, errors="replace", timeout=60)
    out = r.stdout + r.stderr
    good = want in out and (r.returncode == 0) == (code == 0)
    print("  %s  %s%s" % ("ok  " if good else "FAIL", what, "" if good else "  (exit %s)\n%s" % (r.returncode, out[-900:])))
    if not good:
        bad.append(what)


SHOW = 'extends Node\nfunc _ready():\n\tprint("GOT ", ProjectSettings.get_setting("application/config/version"), " ", FileAccess.get_file_as_string("res://a.txt"), " ", FileAccess.file_exists("res://old.txt"), " ", FileAccess.file_exists("res://new.txt"), " ", %s)\n'
put("export_presets.cfg", '[preset.0]\nname="W"\nplatform="Windows Desktop"\nrunnable=true\nexport_filter="all_resources"\ninclude_filter="*.txt"\nexclude_filter=""\nexport_path=""\nseed=5\nencrypt_pck=false\nencrypt_directory=false\nscript_export_mode=2\n[preset.0.options]\nbinary_format/architecture="x86_64"\n')
put("m.tscn", '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://m.gd" id="1"]\n[node name="M" type="Node"]\nscript = ExtResource("1")\n')
put("a.txt", "one"); put("old.txt", "x")
project("1", SHOW % '"-"')
godot("--import")
base, patch = os.path.join(G, "T.pck"), os.path.join(G, "T_patch.pck")
log = godot("--export-pack", "W", base)
assert os.path.exists(base), log[-1500:]
shutil.copy(ENGINE, os.path.join(G, "T.exe"))
run("the base alone", "GOT 1 one true false -", 0)
put("a.txt", "two"); put("new.txt", "x"); os.remove(os.path.join(P, "old.txt"))
put("k.gd", "class_name NewKind\nstatic func hi(): return \"class\"\n")
project("2", SHOW % "NewKind.hi()")
godot("--import")
log = godot("--export-patch", "W", patch, "--patches", base)
assert os.path.exists(patch), log[-1500:]
SAYS = "T_patch.pck doesn't belong to the T.pck beside it"
run("a patch without a stamp is refused", SAYS, 1)
patch_pack.stamp(patch, base)
run("base + patch: changed, removed, added, new class, version", "GOT 2 two false true class", 0)
whole = open(patch, "rb").read()
open(patch, "wb").write(whole[:-200])
run("a patch cut short is refused", SAYS, 1)
open(patch, "wb").write(whole[:-1] + (b"0" if whole[-1:] != b"0" else b"1"))
run("a patch for another pack is refused", SAYS, 1)
open(patch, "wb").write(whole)
b = open(base, "rb").read()
open(base, "wb").write(b + b"\0")
run("a base of another length is refused", SAYS, 1)
open(base, "wb").write(b)
run("and back: base + patch", "GOT 2 two false true class", 0)
shutil.rmtree(T, ignore_errors=True)
print("PATCH PACK TEST: %s" % ("FAIL: %s" % bad if bad else "PASS"))
sys.exit(1 if bad else 0)
