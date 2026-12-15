#!/usr/bin/env python3
"""Patch aimbotz.bsp (kalil-camera/aimbotz-training-cs16) for ReHLDS 3.15 + Steam CS 1.6 client.

Problems in the original map:
  1. worldspawn has `"wad" ";"` -> engine cannot find textures `sky`, `glassblue1`
     and `aaatrigger` (miptex stubs have offsets[0] == 0, expected from WAD).
     For `sky` texinfo flags get reset to 0 when the texture is missing, so
     ReHLDS CalcSurfaceExtents rejects 162 sky faces (extents 640..1152 > 512).
  2. Three `cha2` faces (406, 662, 680) have huge texture extents / lightmaps
     (> 324 luxels) -> vanilla CS 1.6 client aborts with
     "lightmap for texture cha2 too large ... cannot exceed 324".

Fix:
  - worldspawn `"wad" ";"` -> `"wad" "halflife.wad"` (standard WAD, present on
    server and on every CS 1.6 client; provides sky/glassblue1/aaatrigger).
  - Scale the U (s) texture vector of the single-face texinfos 79, 330, 860, 861
    around the face centre so the server extents <= 512 and client lightmap
    luxels <= 324.

Usage:
    python tools/patch-aimbotz-bsp.py path/to/original/aimbotz.bsp path/to/aimbotz.bsp
After patching, clear the client cache:
    .../Half-Life/cstrike_downloads/maps/aimbotz.bsp
"""
import math
import struct
import sys

MAX_SERVER_EXTENT = 512
MAX_CLIENT_LUXELS = 324
TARGET_LUXELS = 300

# (face index, texinfo index) - each texinfo is used only by that one face
PATCH_FACES = [(406, 79), (680, 330), (661, 860), (662, 861)]


def main(src, dst):
    b = bytearray(open(src, "rb").read())
    assert b[:4] == b"\x1e\x00\x00\x00", "not a BSP v30 (mapversion 220) file"

    lumps = [list(struct.unpack_from("<ii", b, 4 + i * 8)) for i in range(15)]

    # --- 1) worldspawn wad key (+ shift all later lumps) ---
    eo, el = lumps[0]
    ent = bytes(b[eo:eo + el])
    old_wad = b'"wad" ";"'
    new_wad = b'"wad" "halflife.wad"'
    assert ent.count(old_wad) == 1, "unexpected worldspawn wad key"
    delta = len(new_wad) - len(old_wad)
    new_ent = ent.replace(old_wad, new_wad)
    nb = bytearray(b[:eo]) + bytearray(new_ent) + bytearray(b[eo + el:])
    new_lumps = [(o, l + delta) if i == 0 else (o + delta, l)
                 for i, (o, l) in enumerate(lumps)]
    for i, (o, l) in enumerate(new_lumps):
        struct.pack_into("<ii", nb, 4 + i * 8, o, l)

    tex_off = new_lumps[6][0]
    faces_off = new_lumps[7][0]
    verts_off = new_lumps[3][0]
    edges_off = new_lumps[12][0]
    sedges_off = new_lumps[13][0]
    txt_off = new_lumps[2][0]

    surfedges = struct.unpack_from("<%di" % (new_lumps[13][1] // 4), nb, sedges_off)
    edges = [struct.unpack_from("<HH", nb, edges_off + i * 4)
             for i in range(new_lumps[12][1] // 4)]

    def vpos(vi):
        return struct.unpack_from("<3f", nb, verts_off + vi * 12)

    def get_ti(ti):
        o = tex_off + ti * 40
        vals = list(struct.unpack_from("<8f", nb, o))
        mip, flags = struct.unpack_from("<ii", nb, o + 32)
        return vals, mip, flags

    def set_ti(ti, vals):
        o = tex_off + ti * 40
        struct.pack_into("<8f", nb, o, *vals)

    def face_ti_pts(fi):
        planenum, side, firstedge, numedges, ti, s0, s1, s2, s3, lightofs = \
            struct.unpack_from("<hhihh4bi", nb, faces_off + fi * 20)
        pts = []
        for k in range(numedges):
            e = surfedges[firstedge + k]
            vi = edges[e][0] if e >= 0 else edges[-e][1]
            pts.append(vpos(vi))
        return ti, pts

    def calc_ext(vals, pts):
        mins = [1e9, 1e9]
        maxs = [-1e9, -1e9]
        for v in pts:
            for j in range(2):
                val = (v[0] * vals[j * 4] + v[1] * vals[j * 4 + 1] +
                       v[2] * vals[j * 4 + 2] + vals[j * 4 + 3])
                if val < mins[j]:
                    mins[j] = val
                if val > maxs[j]:
                    maxs[j] = val
        bmin = [math.floor(mins[j] / 16) for j in range(2)]
        bmax = [math.ceil(maxs[j] / 16) for j in range(2)]
        ext = [(bmax[j] - bmin[j]) * 16 for j in range(2)]
        lux = [(ext[j] // 16) + 1 for j in range(2)]
        return ext, lux

    # --- 2) scale s-vector of the 4 single-face texinfos ---
    for fi, ti in PATCH_FACES:
        ti2, pts = face_ti_pts(fi)
        assert ti2 == ti, "texinfo mismatch for face %d" % fi
        vals, mip, flags = get_ti(ti)
        ext, lux = calc_ext(vals, pts)
        if max(ext) <= MAX_SERVER_EXTENT and lux[0] * lux[1] <= TARGET_LUXELS:
            print("face %d ti %d already ok (%s, lux %s)" % (fi, ti, ext, lux))
            continue
        v0, v3 = vals[0], vals[3]
        ss = [p[0] * v0 + v3 for p in pts]
        sc = (min(ss) + max(ss)) / 2.0
        xc = (sc - v3) / v0
        k = 0.90
        while k > 0.05:
            nv = list(vals)
            nv[0] = k * v0
            nv[3] = sc - nv[0] * xc
            e2, l2 = calc_ext(nv, pts)
            if max(e2) <= MAX_SERVER_EXTENT and l2[0] * l2[1] <= TARGET_LUXELS:
                set_ti(ti, nv)
                print("face %d ti %d: ext %s lux %s -> k=%.2f ext %s lux %s" %
                      (fi, ti, ext, lux, k, e2, l2))
                break
            k -= 0.02
        else:
            raise SystemExit("could not fit face %d" % fi)

    # --- 3) validation ---
    n_miptex = struct.unpack_from("<i", nb, txt_off)[0]
    miptex = []
    for i in range(n_miptex):
        off = struct.unpack_from("<i", nb, txt_off + 4 + i * 4)[0]
        base = txt_off + off
        miptex.append(nb[base:base + 16].split(b"\0")[0].decode("latin1"))
    bad = []
    for fi in range(new_lumps[7][1] // 20):
        ti, pts = face_ti_pts(fi)
        vals, mip, flags = get_ti(ti)
        if flags & 1:
            continue
        ext, lux = calc_ext(vals, pts)
        if max(ext) > MAX_SERVER_EXTENT or lux[0] * lux[1] > MAX_CLIENT_LUXELS:
            bad.append((fi, miptex[mip], ext, lux))
    assert not bad, "still invalid faces: %s" % bad

    open(dst, "wb").write(nb)
    print("written %s (%d bytes, %+d)" % (dst, len(nb), delta))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
