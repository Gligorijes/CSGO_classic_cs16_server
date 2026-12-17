#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Strip the trailing "chrome" / "gchrome" bodypart from CS:GO HD GoldSrc viewmodel
MDL models (knives). That bodypart is an additive duplicate of the weapon mesh
(flags FLATSHADE|CHROME|ADDITIVE) which always renders on top of the skin and
causes the "glossy" look that ruins knife skins.

What it does per .mdl:
  - checks ident "IDST", version 10, reads numboparts (header offset 204) and
    bodypartindex (offset 208);
  - bodyparts on disk are 76 bytes (name[64] + nummodels + base + modelindex);
  - if the LAST bodypart name is chrome/gchrome (contains "chrome"):
      * decrements numbodyparts (BP0..BP2 keep their base values untouched),
      * zeroes the removed bodypart entry,
      * appends PADDING zero bytes and increments header.length (offset 72) by
        the same amount - GoldSrc clients verify only file size from the server
        resource list, so a size change forces re-download of the updated model
        through FastDL;
  - idempotent: files already without chrome bodypart are skipped.

Usage:
  python tools/strip_chrome_bodypart.py [files or dirs...]
  (default: hlds/cstrike/models/csgo_hd/knife/*.mdl)
"""
import glob
import os
import struct
import sys

PADDING = 16
BODYPART_SIZE = 76
OFF_LENGTH = 72
OFF_NUMBODYPARTS = 204
OFF_BODYPARTINDEX = 208


def strip_file(path):
    data = bytearray(open(path, "rb").read())
    if data[0:4] != b"IDST":
        return "skip (not IDST)"
    version, = struct.unpack_from("<i", data, 4)
    if version != 10:
        return "skip (version %d)" % version

    length, = struct.unpack_from("<i", data, OFF_LENGTH)
    numbp, bpidx = struct.unpack_from("<ii", data, OFF_NUMBODYPARTS)
    if numbp < 2:
        return "skip (numbodyparts=%d)" % numbp

    names = []
    for b in range(numbp):
        base = bpidx + b * BODYPART_SIZE
        nm = data[base:base + 64].split(b"\0")[0].decode("latin1")
        names.append(nm)

    last = names[-1].lower()
    if "chrome" not in last:
        return "skip (last bodypart=%r, not chrome)" % names[-1]

    # decrement bodyparts count and zero the removed (last) entry
    struct.pack_into("<i", data, OFF_NUMBODYPARTS, numbp - 1)
    base = bpidx + (numbp - 1) * BODYPART_SIZE
    data[base:base + BODYPART_SIZE] = b"\0" * BODYPART_SIZE

    # append padding and update header length so file size differs from cached old version
    data.extend(b"\0" * PADDING)
    struct.pack_into("<i", data, OFF_LENGTH, (length if length else len(data) - PADDING) + PADDING)

    with open(path, "wb") as f:
        f.write(data)
    return "stripped %r (bodyparts %d -> %d, size %d -> %d)" % (names[-1], numbp, numbp - 1, len(data) - PADDING, len(data))


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    targets = sys.argv[1:]
    if not targets:
        targets = [os.path.join(root, "hlds", "cstrike", "models", "csgo_hd", "knife")]

    files = []
    for t in targets:
        if os.path.isdir(t):
            files.extend(sorted(glob.glob(os.path.join(t, "*.mdl"))))
        else:
            files.append(t)

    for p in files:
        res = strip_file(p)
        print("%-28s %s" % (os.path.basename(p), res))


if __name__ == "__main__":
    main()
