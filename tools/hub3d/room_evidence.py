"""A converted room's evidence (docs/media/rooms3d/<room>/), from the live game (windowed, short, at 1900,600):

  1. the live lounge posed in the room (LoungeHub3DTest.shots with --hub3d-room=<room>: its test_spots.json), the
     3D room's own picture saved 1:1 -> compared with the target: live_sbs.png (target | 3D), live_diff_x8.png,
     live_crops.png, summary.json (exact / within 4 levels / mean abs, worst blocks);
  2. the same poses with --lobby2d -> lounge_<spot>_2d_3d_diff.png (2D lounge | 3D lounge | diff x8);
  3. the clean shell (src/shell.png) -> clean_shell.png;
  4. with --movie: a run round the room with real input (--lounge-test-runaround, its test_spots.json "path"),
     recorded at 30 fps -> run_around.avi (convert to mp4 with ffmpeg when present).

usage: HUB3D_ROOM=<room> python tools/hub3d/room_evidence.py [--movie] [--no-shots]
"""
import json, os, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hubcam as C

OUT = os.path.join(C.ROOT, "docs", "media", "rooms3d", C.ROOM)
TMP = os.path.join(C.SRC, "live")
py = sys.executable
os.makedirs(OUT, exist_ok=True)
folder = os.path.basename(C.HUB3D.rstrip("/\\"))
if "--no-shots" not in sys.argv:
    for tag, extra in (("3d", []), ("2d", ["--lobby2d"])):
        d = os.path.join(TMP, tag)
        os.makedirs(d, exist_ok=True)
        subprocess.run([py, os.path.join(HERE, "run_lounge.py"), os.path.join(d, "log.txt"), "--quit-after", "3000", "--",
                        "--lounge-test-hub3dshots=" + d.replace("\\", "/"), "--hub3d-room=" + folder] + extra, check=True)
    d3 = os.path.join(TMP, "3d")
    subprocess.run([py, os.path.join(HERE, "compare.py"), os.path.join(d3, "hub3d_room_1to1.png"), OUT, "--label", "live"],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run([py, os.path.join(HERE, "live_compare.py"), d3, os.path.join(TMP, "2d"), OUT], check=True,
                   stdout=subprocess.DEVNULL)
    st = json.load(open(os.path.join(OUT, "live_stats.json")))
    print("%s: live 1:1 vs target: exact %.3f %%, within 4: %.4f %%, max %d" % (C.ROOM, st["exact_pct"], st["within4_pct"], st["max"]))
shutil.copy(os.path.join(C.SRC, "shell.png"), os.path.join(OUT, "clean_shell.png"))
if "--movie" in sys.argv:
    avi = os.path.join(OUT, "run_around.avi")
    subprocess.run([py, os.path.join(HERE, "run_lounge.py"), os.path.join(TMP, "run.txt"), "--movie", avi, "--quit-after", "900",
                    "--", "--lounge-test-runaround=" + TMP.replace("\\", "/"), "--hub3d-room=" + folder], check=True)
    ff = shutil.which("ffmpeg")
    if ff and os.path.exists(avi):
        mp4 = avi[:-4] + ".mp4"
        subprocess.run([ff, "-y", "-loglevel", "error", "-i", avi, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "23", mp4], check=True)
        os.remove(avi)
    print(open(os.path.join(TMP, "run.txt"), errors="replace").read()[-600:])
