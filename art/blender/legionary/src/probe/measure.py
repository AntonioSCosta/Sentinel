"""Measure joint positions on the CC0 realistic male body (base mesh only)."""
import bpy
import numpy as np


def collect(obj):
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    co4 = np.hstack([co, np.ones((len(co), 1))])
    co = (co4 @ mw.T)[:, :3]
    ev.to_mesh_clear()
    return co


def band_mean(pts, zmin, zmax):
    m = (pts[:, 2] >= zmin) & (pts[:, 2] < zmax)
    return pts[m].mean(axis=0) if m.any() else None


def main():
    body = bpy.data.objects["GEO-body_male_realistic"]
    v = collect(body)
    lo, hi = v.min(axis=0), v.max(axis=0)
    print("BOUNDS lo %s hi %s height %.3f" % (np.round(lo, 3), np.round(hi, 3), hi[2] - lo[2]))

    for side, sign in (("L", 1), ("R", -1)):
        arm = v[(v[:, 0] * sign > 0.16) & (v[:, 2] > 0.6) & (v[:, 2] < 1.5)]
        print("ARM", side, "n", len(arm), "zrange %.3f %.3f" % (arm[:, 2].min(), arm[:, 2].max()))
        zs = arm[:, 2]
        for frac, name in ((0.95, "top"), (0.75, "upper"), (0.55, "elbowish"), (0.35, "fore"), (0.10, "low"), (0.02, "tip")):
            sel = arm[zs >= zs.min() + frac * (zs.max() - zs.min())]
            if len(sel):
                print("   %-9s n=%4d centroid %s  xspread %.3f" % (
                    name, len(sel), np.round(sel.mean(axis=0), 3),
                    sel[:, 0].max() - sel[:, 0].min()))
        leg = v[(v[:, 0] * sign > 0.035) & (v[:, 2] < 0.95) & (v[:, 2] > 0.02)]
        zs = leg[:, 2]
        for frac, name in ((0.95, "hip"), (0.55, "kneeish"), (0.12, "ankle")):
            sel = leg[zs >= zs.min() + frac * (zs.max() - zs.min())]
            if len(sel):
                print("   leg %-8s n=%4d centroid %s" % (name, len(sel), np.round(sel.mean(axis=0), 3)))
    head = v[v[:, 2] > 1.55]
    print("HEAD top centroid %s maxz %.3f" % (np.round(head.mean(axis=0), 3), v[:, 2].max()))
    print("CROTCH minz of inner torso", np.round(v[(np.abs(v[:, 0]) < 0.06) & (v[:, 2] < 1.0)][:, 2].min(), 3))


main()
