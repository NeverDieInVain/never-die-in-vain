"""Hub camera model shared by the solve and the bake / overlay scripts.

World (Godot convention): X east, Y up, Z south; the floor is Y = 0. Units: metres (the solve works in tile
units first and is rescaled). Camera: Godot Camera3D convention (looks along its local -Z, local +Y up), at C,
rotated by Euler YXZ (yaw, pitch, roll) like Godot's Node3D.rotation. Image: pixels of hub.png, x right,
y down; pixel centres at integer + 0.5. A pinhole with focal length f (px) and principal point (cx, cy) (px):
the principal point is far outside the picture: a shift-lens (Godot: PROJECTION_FRUSTUM with frustum_offset).
"""
import numpy as np


def rot(yaw, pitch, roll):
    cy_, sy = np.cos(yaw), np.sin(yaw)
    cp, sp = np.cos(pitch), np.sin(pitch)
    cr, sr = np.cos(roll), np.sin(roll)
    Ry = np.array([[cy_, 0, sy], [0, 1, 0], [-sy, 0, cy_]])
    Rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    Rz = np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
    return Ry @ Rx @ Rz  # Godot YXZ euler: R = Ry * Rx * Rz


class Cam:
    def __init__(self, f, cx, cy, yaw, pitch, roll, C):
        self.f, self.cx, self.cy = float(f), float(cx), float(cy)
        self.yaw, self.pitch, self.roll = float(yaw), float(pitch), float(roll)
        self.C = np.asarray(C, float)
        self.R = rot(yaw, pitch, roll)

    def to_cam(self, P):
        P = np.atleast_2d(np.asarray(P, float))
        return (P - self.C) @ self.R  # rows: R^T (P - C)

    def project(self, P):
        pc = self.to_cam(P)
        z = -pc[:, 2]
        return np.c_[self.cx + self.f * pc[:, 0] / z, self.cy - self.f * pc[:, 1] / z]

    def depth(self, P):
        return -self.to_cam(P)[:, 2]

    def ray(self, x, y):
        """World-space direction through pixel (x, y)."""
        d = np.c_[(np.asarray(x, float) - self.cx) / self.f, -(np.asarray(y, float) - self.cy) / self.f, -np.ones(np.size(x))]
        return d @ self.R.T

    def unproject_plane(self, x, y, n, d0):
        """Pixel -> the point on the plane n.P = d0."""
        r = self.ray(x, y)
        t = (d0 - self.C @ n) / (r @ n)
        return self.C + r * t[:, None]

    def as_dict(self):
        return {"f": self.f, "cx": self.cx, "cy": self.cy, "yaw": self.yaw, "pitch": self.pitch, "roll": self.roll,
                "C": self.C.tolist()}

    @staticmethod
    def from_dict(d):
        return Cam(d["f"], d["cx"], d["cy"], d["yaw"], d["pitch"], d["roll"], d["C"])
