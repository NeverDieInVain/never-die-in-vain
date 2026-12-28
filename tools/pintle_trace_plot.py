"""Plots FpArms --pintletrace CSVs (the pylon guns' deploy from the seat vs the machine's own, and a jammed gun
while the hull turns). Headless runs have no renderer: these numbers stand in for frames.

  python tools/pintle_trace_plot.py <deploy.csv> <jammed.csv> <out_dir> <prefix>

writes <out_dir>/<prefix>_deploy.png and <out_dir>/<prefix>_jammed_turn.png.
"""
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

INK = "#1f2430"
C_SEAT = "#2a6fdb"
C_MACH = "#d9822b"
C_AUX = "#5b8c5a"


def rows(path, t0, t1):
    return [r for r in csv.DictReader(open(path)) if t0 <= float(r["t"]) <= t1]


def col(rs, k):
    return [float(r[k]) for r in rs]


def style(ax, title, ylab):
    ax.set_title(title, fontsize=10, color=INK, loc="left")
    ax.set_ylabel(ylab, fontsize=9, color=INK)
    ax.grid(True, color="#e3e5ea", linewidth=0.6)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    ax.tick_params(labelsize=8)


def deploy_plot(path, out, prefix):
    rs = rows(path, 2.9, 4.6)
    t = col(rs, "t")
    fig, axs = plt.subplots(3, 1, figsize=(9, 9), sharex=True)
    fig.suptitle("%s: pylon gun deploy (ac57), cockpit copy vs the machine's own (third person)" % prefix, fontsize=11, color=INK)
    ax = axs[0]
    ax.plot(t, [-z for z in col(rs, "fa_z")], color=C_SEAT, label="cockpit gun: forward of the eye (m, view frame)")
    ax.axhline(0.0, color="#888", linewidth=0.8, linestyle=":")
    ax.text(t[0], 0.15, "behind the eye below this line (out of view)", fontsize=7, color="#666")
    m0 = col(rs, "mm_z")[-1]
    ax.plot(t, [-(z - m0) for z in col(rs, "mm_z")], color=C_MACH, label="machine gun: forward travel vs its deployed spot (m, model frame)")
    style(ax, "Forward travel", "m")
    ax.legend(fontsize=7, loc="lower right")
    ax = axs[1]
    ax.plot(t, col(rs, "fa_fold"), color=C_SEAT, label="cockpit gun pitch (deg, view frame; +-180 = pointing back)")
    ax.plot(t, col(rs, "mm_pitch"), color=C_MACH, label="machine gun pitch (deg, model frame)")
    style(ax, "Gun pitch through the fold", "deg")
    ax.legend(fontsize=7, loc="upper right")
    ax = axs[2]
    ax.plot(t, col(rs, "dep_fp"), color=C_SEAT, label="cockpit servo")
    ax.plot(t, col(rs, "dep_m"), color=C_MACH, linestyle="--", label="machine servo")
    ax.plot(t, col(rs, "rail_on"), color=C_AUX, label="cockpit plate / rail copies shown")
    style(ax, "Servo and the rail copies", "0..1")
    ax.set_xlabel("seconds into the run (deploy at 3.0 s)", fontsize=9)
    ax.legend(fontsize=7, loc="lower right")
    fig.tight_layout()
    fig.savefig(os.path.join(out, "%s_deploy.png" % prefix), dpi=110)
    plt.close(fig)


def jammed_plot(path, out, prefix):
    rs = rows(path, 17.0, 19.0)
    t = col(rs, "t")
    fig, axs = plt.subplots(3, 1, figsize=(9, 8), sharex=True)
    fig.suptitle("%s: jammed right pylon gun while the hull turns (cockpit, 144 fps)" % prefix, fontsize=11, color=INK)
    ax = axs[0]
    ax.plot(t, col(rs, "poff_p"), color=C_MACH, label="jam offset from Weapons (pitch, deg)")
    ax.plot(t, col(rs, "fa_pitch"), color=C_SEAT, label="cockpit gun pitch as drawn (deg)")
    style(ax, "Pitch", "deg")
    ax.legend(fontsize=7)
    ax = axs[1]
    ax.plot(t, col(rs, "poff_y"), color=C_MACH, label="jam offset from Weapons (yaw, deg)")
    ax.plot(t, col(rs, "fa_yaw"), color=C_SEAT, label="cockpit gun yaw as drawn (deg)")
    style(ax, "Yaw", "deg")
    ax.legend(fontsize=7)
    ax = axs[2]
    ax.plot(t, col(rs, "body_yaw"), color=INK, label="hull heading (deg)")
    style(ax, "The turn", "deg")
    ax.set_xlabel("seconds", fontsize=9)
    ax.legend(fontsize=7)
    fig.tight_layout()
    fig.savefig(os.path.join(out, "%s_jammed_turn.png" % prefix), dpi=110)
    plt.close(fig)


if __name__ == "__main__":
    deploy_csv, jam_csv, out_dir, pre = sys.argv[1:5]
    os.makedirs(out_dir, exist_ok=True)
    deploy_plot(deploy_csv, out_dir, pre)
    jammed_plot(jam_csv, out_dir, pre)
