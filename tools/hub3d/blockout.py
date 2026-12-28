"""The blockout toolkit for a painted room (tools/hub3d, docs/hub3d_room_pipeline.md): solids lifted from picture
measurements through the room's solved camera (hubcam.py), collected in SOLIDS, written by write().

Every solid is a hexahedron in metres (X east, Y up, Z south; the camera at (0, H, D) looking north), stored as its 8
corners: bottom (x0 z0, x1 z0, x1 z1, x0 z1) then top in the same order (z0 = north / back, z1 = south / front).

  front(name, group, xl, xr, y_fb, y_ft, y_bt, base=0, ray=True)
        a solid seen front-on: its south face spans columns xl..xr from y_fb (its bottom edge, standing at height
        `base`) up to y_ft; its top face runs back to y_bt.
        ray=True  (furniture: the painters draw it without the room's convergence) the east and west faces lie along
                  the camera's rays, so the solid's outline is the image rectangle;
        ray=False (architecture: drawn converging) a true axis-aligned box: the camera makes it lean.
  front_h(...)  front() with the top's height given instead of its row.  raybox / box / hexa: lower level.
  side_wall(...)  a north-south wall from its cap's two edge lines (two image points each) and its face's foot line.
  slab(...)  a platform (a stair tread, an apron) from its top's rows and its lip.
  P(name, set, ...)  a loose PROP (front() grown MARGIN px, prop=, set=): its own object, texture and shadow.
  wall_panel(name, ...)  a flat prop hung on a frontal wall plane (a poster, a clock).
  floors / void: write(floors=[(name, (x0, z0), (x1, z1))...]) - the walkable floor rectangles at Y = 0 - and a void
  quad far behind everything (made by write()).
"""
import json, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubcam as C

SOLIDS = []


def hexa(name, group, corners, **kw):
    SOLIDS.append(dict(name=name, group=group, corners=[[float(v) for v in c] for c in corners], **kw))
    return SOLIDS[-1]


def box(name, group, mn, mx, **kw):
    (x0, y0, z0), (x1, y1, z1) = np.minimum(mn, mx), np.maximum(mn, mx)
    return hexa(name, group, [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
                              (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], **kw)


def raybox(name, group, xl, xr, d_f, d_b, Y0, Y1, **kw):
    """A solid between depths d_f (front) and d_b (back), heights Y0..Y1, whose sides follow the rays of the
    image columns xl and xr."""
    zf, zb = C.D - d_f, C.D - d_b
    xlf, xrf, xlb, xrb = C.X_at(xl, d_f), C.X_at(xr, d_f), C.X_at(xl, d_b), C.X_at(xr, d_b)
    return hexa(name, group, [(xlb, Y0, zb), (xrb, Y0, zb), (xrf, Y0, zf), (xlf, Y0, zf),
                              (xlb, Y1, zb), (xrb, Y1, zb), (xrf, Y1, zf), (xlf, Y1, zf)], **kw)


def front(name, group, xl, xr, y_fb, y_ft, y_bt, base=0.0, ray=True, **kw):
    d_f = C.depth_at(y_fb, base)
    top = C.Y_at(y_ft, d_f)
    d_b = C.depth_at(y_bt, top)
    if ray:
        return raybox(name, group, xl, xr, d_f, d_b, base, top, **kw)
    return box(name, group, [C.X_at(xl, d_f), base, C.D - d_b], [C.X_at(xr, d_f), top, C.D - d_f], **kw)


def front_h(name, group, xl, xr, y_fb, Ytop, y_bt, base=0.0, ray=True, **kw):
    """front() with the top's height given instead of its front edge's row."""
    d_f = C.depth_at(y_fb, base)
    return front(name, group, xl, xr, y_fb, C.CY + C.F * (C.H - Ytop) / d_f, y_bt, base, ray, **kw)


def zrow(y, Y):
    """World Z of the point at height Y seen at image row y."""
    return C.D - C.depth_at(y, Y)


def wline(p, q, Y):
    """A world line at height Y through the image points p and q: returns X(Z)."""
    P, Q = C.on_height(p[0], p[1], Y), C.on_height(q[0], q[1], Y)
    k = (Q[0] - P[0]) / (Q[2] - P[2]) if abs(Q[2] - P[2]) > 1e-9 else 0.0
    return lambda Z: P[0] + k * (Z - P[2])


def side_wall(name, group, Y, outer, inner, inner_floor, Zn, Zs, **kw):
    """A north-south wall: its top (height Y) between the image lines `outer` and `inner` (two points each), its
    room-side face down to the floor line `inner_floor` (vertical if that is None), from Zn (north) to Zs."""
    fo, fi = wline(*outer, Y), wline(*inner, Y)
    fb = wline(*inner_floor, 0.0) if inner_floor is not None else fi
    xo_n, xo_s, xi_n, xi_s, xb_n, xb_s = fo(Zn), fo(Zs), fi(Zn), fi(Zs), fb(Zn), fb(Zs)
    if xo_n < xi_n:  # the west wall: outer is west
        return hexa(name, group, [(xo_n, 0, Zn), (xb_n, 0, Zn), (xb_s, 0, Zs), (xo_s, 0, Zs),
                                  (xo_n, Y, Zn), (xi_n, Y, Zn), (xi_s, Y, Zs), (xo_s, Y, Zs)], **kw)
    return hexa(name, group, [(xb_n, 0, Zn), (xo_n, 0, Zn), (xo_s, 0, Zs), (xb_s, 0, Zs),
                              (xi_n, Y, Zn), (xo_n, Y, Zn), (xo_s, Y, Zs), (xi_s, Y, Zs)], **kw)


def on_slope(x, y, Yn, Zn, s):
    """Image point -> the world point on the sloped surface Y = Yn + s (Z - Zn) (a side wall's cap that falls from
    the north wall's height to a low south wall's)."""
    a, k = Yn - s * Zn, (y - C.CY) / C.F
    d = (a + s * C.D - C.H) / (s - k)
    return np.array([C.X_at(x, d), C.H - k * d, C.D - d])


def side_wall_sloped(name, group, Yn, Ys, outer, inner, inner_floor, Zn, Zs, **kw):
    """side_wall() for a cut-away room: the cap falls linearly from height Yn at Zn (the north wall's) to Ys at Zs
    (a low south wall's), its two edges still exactly on the painted lines `outer` and `inner` (a 3D line on the
    sloped cap projects to the painted line); the room-side face's foot on `inner_floor` (Y = 0)."""
    s = (Ys - Yn) / (Zs - Zn)

    def line(pq):
        P, Q = on_slope(pq[0][0], pq[0][1], Yn, Zn, s), on_slope(pq[1][0], pq[1][1], Yn, Zn, s)
        k = (Q[0] - P[0]) / (Q[2] - P[2])
        return lambda Z: P[0] + k * (Z - P[2])
    fo, fi = line(outer), line(inner)
    fb = wline(*inner_floor, 0.0) if inner_floor is not None else fi
    xo_n, xo_s, xi_n, xi_s, xb_n, xb_s = fo(Zn), fo(Zs), fi(Zn), fi(Zs), fb(Zn), fb(Zs)
    if xo_n < xi_n:
        return hexa(name, group, [(xo_n, 0, Zn), (xb_n, 0, Zn), (xb_s, 0, Zs), (xo_s, 0, Zs),
                                  (xo_n, Yn, Zn), (xi_n, Yn, Zn), (xi_s, Ys, Zs), (xo_s, Ys, Zs)], **kw)
    return hexa(name, group, [(xb_n, 0, Zn), (xo_n, 0, Zn), (xo_s, 0, Zs), (xb_s, 0, Zs),
                              (xi_n, Yn, Zn), (xo_n, Yn, Zn), (xo_s, Ys, Zs), (xi_s, Ys, Zs)], **kw)


def top_of(s):
    return max(c[1] for c in s["corners"])


def front_d(s):
    return C.D - max(c[2] for c in s["corners"])


def slab(name, group, xl, xr, y_back, y_ft, y_fb, Ytop, ray=True, **kw):
    """A platform whose top (at Ytop) spans y_back..y_ft and whose front lip runs down to y_fb."""
    d_f = C.depth_at(y_ft, Ytop)
    bot = C.Y_at(y_fb, d_f)
    d_b = C.depth_at(y_back, Ytop)
    if ray:
        return raybox(name, group, xl, xr, d_f, d_b, bot, Ytop, **kw)
    return box(name, group, [C.X_at(xl, d_f), bot, C.D - d_b], [C.X_at(xr, d_f), Ytop, C.D - d_f], **kw)


MARGIN = 4.0  # px: each prop's solid is grown this much round its measured outline, so the painted outline, its
              # highlights and soft edges are the prop's own pixels (the alpha trims the rest)


def P(name, setname, xl, xr, y_fb, y_ft, y_bt, **kw):
    return front(name, "props", xl - MARGIN, xr + MARGIN, y_fb + MARGIN * 0.5, y_ft, y_bt - MARGIN, prop=name, set=setname, **kw)


def wall_panel(name, xl, xr, y_top, y_bot, Z_wall, thick=0.04):
    """A flat thing hung on the frontal wall plane Z_wall: its image rectangle lifted onto the plane, standing
    `thick` proud of it."""
    d = C.D - Z_wall
    return hexa(name, "props", [(C.X_at(xl, d), C.Y_at(y_bot, d), Z_wall), (C.X_at(xr, d), C.Y_at(y_bot, d), Z_wall),
                                (C.X_at(xr, d), C.Y_at(y_bot, d), Z_wall + thick), (C.X_at(xl, d), C.Y_at(y_bot, d), Z_wall + thick),
                                (C.X_at(xl, d), C.Y_at(y_top, d), Z_wall), (C.X_at(xr, d), C.Y_at(y_top, d), Z_wall),
                                (C.X_at(xr, d), C.Y_at(y_top, d), Z_wall + thick), (C.X_at(xl, d), C.Y_at(y_top, d), Z_wall + thick)],
                prop=name, set=name, wall=True)


def void(Z=-40.0):
    """One frontal quad far behind (north of) everything: every ray that misses the room ends on it; parallel to the
    picture, its texture is the picture itself, texel for pixel."""
    W, Hh = C.CAM["image"]
    return {"Z": Z, "corners": [list(C.on_z(0, Hh, Z)), list(C.on_z(W, Hh, Z)), list(C.on_z(W, 0, Z)), list(C.on_z(0, 0, Z))]}


def write(floors, levels=None):
    """src/layout.json: the camera, every solid, the floor rectangles [(name, (x0, z0), (x1, z1))], the void."""
    out = {"camera": C.CAM, "solids": SOLIDS,
           "floors": [{"name": n, "min": [a[0], 0.0, a[1]], "max": [b[0], 0.0, b[1]]} for n, a, b in floors],
           "void": void(), "levels": levels or {}}
    os.makedirs(C.SRC, exist_ok=True)
    json.dump(out, open(os.path.join(C.SRC, "layout.json"), "w"), indent=1)
    for s in SOLIDS:
        c = np.array(s["corners"])
        print("%-22s %-8s min %s max %s" % (s["name"], s["group"], np.round(c.min(0), 2), np.round(c.max(0), 2)))
