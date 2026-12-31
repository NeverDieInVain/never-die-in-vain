#!/usr/bin/env python
"""scripts/start_check.gd in a tiny game of its own (~20 s, headless, touches nothing of the game): the release engine with no
override.cfg, with one whose extra autoload is missing (still starts), with one that puts a file that's there in Mods' place
(starts, its file used), and with one whose file isn't there (NDIV-A4: says so and closes, override.cfg as it was).
python tools/start_check_test.py [engine.exe]   Prints START CHECK TEST: PASS / FAIL."""
import os, re, shutil, subprocess, sys, tempfile

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GODOT = os.environ.get("GODOT", os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"))
ENGINE = sys.argv[1] if len(sys.argv) > 1 else re.search(r'custom_template/release="(.*?)"', open("export_presets.cfg", encoding="utf8").read())[1]
AUTO = re.search(r"\[autoload\]\s*(.*?)\s*\n\[", open("project.godot", encoding="utf8").read(), re.S)[1].split("\n")
T = tempfile.mkdtemp(prefix="start_check_")
P, G = os.path.join(T, "p"), os.path.join(T, "g")
os.makedirs(os.path.join(P, "scripts")); os.makedirs(os.path.join(G, "Mod"))
bad = []


def ok(yes, what, more=""):
    print("  %s  %s%s" % ("ok  " if yes else "FAIL", what, "" if yes else "\n" + more[-900:]))
    if not yes:
        bad.append(what)


def put(folder, name, text):
    with open(os.path.join(folder, name), "w", encoding="utf8", newline="\n") as f:
        f.write(text)


def run(what, override, want, never):
    cfg = os.path.join(G, "override.cfg")
    if override:
        put(G, "override.cfg", override)
    r = subprocess.run([os.path.join(G, "T.exe"), "--headless", "--audio-driver", "Dummy", "--quit-after", "5"], capture_output=True, text=True, errors="replace", timeout=60)
    out = r.stdout + r.stderr
    ok(want in out and never not in out, what, "(exit %s)\n%s" % (r.returncode, out))
    if override:
        ok(open(cfg, encoding="utf8").read() == override, "  override.cfg as it was")


# the game's own list: this check first, and OURS names the rest
names = [a.split("=")[0] for a in AUTO]
ours = re.findall(r'"(\w+)"', re.search(r"const OURS := \[(.*?)\]", open("scripts/start_check.gd", encoding="utf8").read())[1])
ok(names[0] == "StartCheck" and names[1:] == ours, "project.godot's autoloads: StartCheck first, the rest in OURS", str(names))

shutil.copy("scripts/start_check.gd", os.path.join(P, "scripts"))
put(P, "scripts/mods.gd", 'extends Node\nvar who := "OUR MODS"\n')
put(P, "m.gd", 'extends Node\nfunc _ready():\n\tprint("GAME STARTED ", Mods.who)\n')
put(P, "m.tscn", '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://m.gd" id="1"]\n[node name="M" type="Node"]\nscript = ExtResource("1")\n')
put(P, "project.godot", 'config_version=5\n[application]\nconfig/name="start_check"\nrun/main_scene="res://m.tscn"\nconfig/features=PackedStringArray("4.7")\n[autoload]\nStartCheck="*res://scripts/start_check.gd"\nMods="*res://scripts/mods.gd"\n')
put(P, "export_presets.cfg", '[preset.0]\nname="W"\nplatform="Windows Desktop"\nrunnable=true\nexport_filter="all_resources"\ninclude_filter=""\nexclude_filter=""\nexport_path=""\nseed=5\nencrypt_pck=false\nencrypt_directory=false\nscript_export_mode=2\n[preset.0.options]\nbinary_format/architecture="x86_64"\n')
for a in (["--import"], ["--export-pack", "W", os.path.join(G, "T.pck")]):
    subprocess.run([GODOT, "--headless", "--audio-driver", "Dummy", "--path", P, *a], capture_output=True, timeout=120)
shutil.copy(ENGINE, os.path.join(G, "T.exe"))
put(G, "Mod/there.gd", 'extends Node\nvar who := "THE MOD\'S"\n')

run("no override.cfg: starts", "", "GAME STARTED OUR MODS", "START CHECK")
run("an extra autoload that's missing: starts", '[autoload]\n\nExtra="*res://Mod/gone.gd"\n', "GAME STARTED OUR MODS", "START CHECK")
run("Mods replaced by a file that's there: starts with it", '[autoload]\n\nMods="*res://Mod/there.gd"\n', "GAME STARTED THE MOD'S", "START CHECK")
run("Mods replaced by a file that isn't: says so, closes", '[autoload]\n\nExtra="*res://Mod/gone2.gd"\nMods="*res://Mod/gone.gd"\n', "START CHECK: the game can't start, override.cfg asks for files that aren't there: res://Mod/gone.gd", "GAME STARTED")
shutil.rmtree(T, ignore_errors=True)
print("START CHECK TEST: %s" % ("PASS" if not bad else "FAIL (%s)" % "; ".join(bad)))
sys.exit(1 if bad else 0)
