#!/usr/bin/env python3
"""Build the high-detail CS:GO model pack (models/csgo_hd) for our server.

Primary source: cstrike_downloads/models/mc  (CS:GO viewmodels with real CS:GO
gloves/animations, 5-11 MB each, 13-38 embedded textures, all knives + nades):
  - ak47, aug, awp, deagle, elite, famas, fiveseven, galil, glock18, m4a1, m4a4,
    mac10, p90, scout, sg552 (=sg553), ump45, usp, xm1014
  - p228 (=p250), tmp (=mp9), mp5navy (=mp7), m3 (=sawedoff)
  - all 19 knife types, grenades (he/fb/smoke/c4), molotov, zeus
Missing in mc: g3sg1, sg550, m249 -> high-detail defaults from the old O'Zone
backup (backups/models-old-csgo_v2_skins).
Extra high-detail per-skin models (ntex >= 12): skinuri/csgoskins1.

The script also:
  - moves old low-poly models/csgo_x to backups/models-old-csgo_x-lowpoly
  - rewrites csgo_skins.ini (SKINS_PATHS=csgo_hd, all skins body 0)
  - copies MC nades/molotov/zeus models to csgo_hd/
  - copies CS:GO player agents to unique names models/player/csgohd_<slot>/
Run: python tools/apply-csgo-model-pack.py
"""
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSTRIKE = os.path.join(ROOT, "hlds", "cstrike")
MODELS = os.path.join(CSTRIKE, "models")
INI = os.path.join(CSTRIKE, "addons", "amxmodx", "configs", "csgo_skins.ini")
BAK = os.path.join(ROOT, "backups")
DLM = r"C:\Program Files (x86)\Steam\steamapps\common\Half-Life\cstrike_downloads\models"
OLD_OZONE = os.path.join(BAK, "models-old-csgo_v2_skins")
NEW_DIR = os.path.join(MODELS, "csgo_hd")


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def mc(rel):
    return os.path.join(DLM, "mc", *rel.split("/"))


def oz(rel):
    return os.path.join(OLD_OZONE, *rel.split("/"))


def dl(rel):
    return os.path.join(DLM, *rel.split("/"))


# weaponName[7] -> source .mdl
DEFAULTS = {
    "ak47": mc("v_ak47.mdl"),
    "aug": mc("v_aug.mdl"),
    "awp": mc("v_awp.mdl"),
    "deagle": mc("v_deagle.mdl"),
    "elite": mc("v_elite.mdl"),
    "famas": mc("v_famas.mdl"),
    "fiveseven": mc("v_fiveseven.mdl"),
    "galil": mc("v_galil.mdl"),
    "glock18": mc("v_glock.mdl"),
    "m4a1": mc("v_m4a1.mdl"),
    "m4a4": mc("v_m4a4.mdl"),
    "mac10": mc("v_mac10.mdl"),
    "p90": mc("v_p90.mdl"),
    "scout": mc("v_scout.mdl"),
    "sg552": mc("v_sg553.mdl"),
    "ump45": mc("v_ump45.mdl"),
    "usp": mc("v_usp.mdl"),
    "xm1014": mc("v_xm1014.mdl"),
    "p228": mc("v_p250.mdl"),
    "tmp": mc("v_mp9.mdl"),
    "mp5navy": mc("v_mp7.mdl"),
    "m3": mc("v_sawedoff.mdl"),
    "g3sg1": oz("g3sg1/v_g3sg1_0.mdl"),
    "sg550": oz("sg550/v_sg550_0.mdl"),
    "m249": oz("m249/v_m249_0.mdl"),
    "knife": mc("knife/v_classic.mdl"),
}

SEC = {
    "AK47": "ak47", "M4A1": "m4a1", "M4A4": "m4a4", "AWP": "awp", "DEAGLE": "deagle",
    "USP": "usp", "GLOCK18": "glock18", "GALIL": "galil", "FAMAS": "famas",
    "P90": "p90", "MP5NAVY": "mp5navy", "UMP45": "ump45", "MAC10": "mac10",
    "TMP": "tmp", "SCOUT": "scout", "AUG": "aug", "SG552": "sg552",
    "P228": "p228", "FIVESEVEN": "fiveseven", "ELITE": "elite", "M3": "m3",
    "XM1014": "xm1014", "M249": "m249", "SG550": "sg550", "G3SG1": "g3sg1",
}

# knife section -> mc knife model name
KNIVES = {
    "KNIFE": "v_classic.mdl",
    "KNIFE_BAYONET": "v_bayonet.mdl",
    "KNIFE_BOWIE": "v_bowie.mdl",
    "KNIFE_BUTTERFLY": "v_butterfly.mdl",
    "KNIFE_DAGGERS": "v_shadow.mdl",
    "KNIFE_FALCHION": "v_falchion.mdl",
    "KNIFE_FLIP": "v_flip.mdl",
    "KNIFE_GUT": "v_gut.mdl",
    "KNIFE_HUNTSMAN": "v_huntsman.mdl",
    "KNIFE_KARAMBIT": "v_karambit.mdl",
    "KNIFE_M9_BAYONET": "v_m9.mdl",
    "KNIFE_NAVAJA": "v_navaja.mdl",
    "KNIFE_NOMAD": "v_nomad.mdl",
    "KNIFE_PARACORD": "v_paracord.mdl",
    "KNIFE_SKELETON": "v_skeleton.mdl",
    "KNIFE_STILETTO": "v_stiletto.mdl",
    "KNIFE_SURVIVAL": "v_survival.mdl",
    "KNIFE_TALON": "v_talon.mdl",
    "KNIFE_URSUS": "v_ursus.mdl",
}

# high-detail standalone per-skin models (ntex >= 12, >= 1.3 MB)
SKIN_OVERRIDES = {
    ("AK47", "fireserpent"): dl("csgoskins1/v_ak47_serpent.mdl"),
    ("M4A1", "mechaindustries"): dl("csgoskins1/v_m4a1mecha.mdl"),
    ("AWP", "asiimov"): dl("skinuri/awp/v_awp_asimov.mdl"),
    ("AWP", "dragonlore"): dl("skinuri/awp/v_awp_dragonlore.mdl"),
    ("AWP", "medusa"): dl("csgoskins1/v_awpmedusa.mdl"),
    ("AWP", "elitebuild"): dl("csgoskins1/v_awpelite.mdl"),
    ("AWP", "phobos"): dl("csgoskins1/v_awpphobo.mdl"),
    ("USP", "cyrex"): dl("skinuri/usp/v_usp_cyrex.mdl"),
    ("USP", "killconfirmed"): dl("skinuri/usp/v_usp_killconfirmed.mdl"),
    ("USP", "orion"): dl("skinuri/usp/v_usp_orion.mdl"),
    ("SCOUT", "dragonfire"): dl("skinuri/scout/v_scout_dragonfire.mdl"),
    ("KNIFE_KARAMBIT", "slaughter"): dl("skinuri/knife/v_karambit_slaughter.mdl"),
}

# CS:GO player agents -> unique client paths (old stock names are not re-downloaded by CS 1.6)
PLAYER_MODELS = {
    "gsg9": "ct_goldvip/ct_goldvip.mdl",
    "gign": "ct_silvervip/ct_silvervip.mdl",
    "sas": "st6_ricksaw/st6_ricksaw.mdl",
    "urban": "farlow_swat/farlow_swat.mdl",
    "vip": "ct_admin/ct_admin.mdl",
    "arctic": "bloody_darryl/bloody_darryl.mdl",
    "guerilla": "cs2_crasswater/cs2_crasswater.mdl",
    "leet": "miami_darryl/miami_darryl.mdl",
    "terror": "balkan_romanov/balkan_romanov.mdl",
}


def ensure_parent(p):
    os.makedirs(os.path.dirname(p), exist_ok=True)


def cp(src, dst):
    if not os.path.exists(src):
        raise SystemExit("MISSING SOURCE: " + src)
    ensure_parent(dst)
    shutil.copy2(src, dst)


def main():
    os.makedirs(BAK, exist_ok=True)
    # 0) move old low-poly csgo_x away
    old_x = os.path.join(MODELS, "csgo_x")
    if os.path.isdir(old_x):
        dst_bak = os.path.join(BAK, "models-old-csgo_x-lowpoly")
        if os.path.isdir(dst_bak):
            shutil.rmtree(dst_bak)
        shutil.move(old_x, dst_bak)
        print("old models/csgo_x moved to backups/models-old-csgo_x-lowpoly")
    if os.path.isdir(NEW_DIR):
        shutil.rmtree(NEW_DIR)
    os.makedirs(NEW_DIR)

    # 1) defaults
    for wpn, src in DEFAULTS.items():
        cp(src, os.path.join(NEW_DIR, wpn, "v_%s_0.mdl" % wpn))

    # 2) knives (all in csgo_hd/knife)
    for sec, fname in KNIVES.items():
        if sec == "KNIFE":
            cp(mc("knife/" + fname), os.path.join(NEW_DIR, "knife", "v_knife_0.mdl"))
        else:
            out = "v_knife_%s.mdl" % sec[len("KNIFE_"):].lower()
            cp(mc("knife/" + fname), os.path.join(NEW_DIR, "knife", out))

    # 3) rewrite csgo_skins.ini
    with open(INI, "r", encoding="latin1", errors="replace") as fh:
        lines = fh.read().splitlines()
    out_lines = []
    cur = None
    stats = {"override": 0, "default": 0, "knife": 0}
    for ln in lines:
        s = ln.strip()
        if s.startswith("SKINS_PATHS="):
            out_lines.append("SKINS_PATHS=csgo_hd")
            continue
        if s.startswith("["):
            cur = s.strip("[]").split(" - ")[0].strip()
            out_lines.append(ln)
            continue
        if not cur or cur == "RANDOM" or not s.startswith('"'):
            out_lines.append(ln)
            continue
        m = re.match(r'^"([^"]+)"\s+"([^"]+)"\s+"(\d+)"\s+"([^"]+)"\s+"([^"]+)"\s*$', s)
        if not m:
            out_lines.append(ln)
            continue
        name, _old, _body, price, rarity = m.groups()
        skin = name.split("|", 1)[1].strip() if "|" in name else name
        sn = norm(skin)
        if cur in KNIVES:
            ov = SKIN_OVERRIDES.get((cur, sn))
            if ov:
                fn = "v_knife_%s_%s.mdl" % (cur[len("KNIFE_"):].lower() if cur != "KNIFE" else "default", sn)
                cp(ov, os.path.join(NEW_DIR, "knife", fn))
                model = "models/csgo_hd/knife/" + fn
                stats["override"] += 1
            else:
                if cur == "KNIFE":
                    model = "models/csgo_hd/knife/v_knife_0.mdl"
                else:
                    model = "models/csgo_hd/knife/v_knife_%s.mdl" % cur[len("KNIFE_"):].lower()
                stats["knife"] += 1
            out_lines.append('"%s" "%s" "0" "%s" "%s"' % (name, model, price, rarity))
            continue
        code = SEC.get(cur)
        if not code:
            out_lines.append(ln)
            continue
        ov = SKIN_OVERRIDES.get((cur, sn))
        if ov:
            base = os.path.splitext(os.path.basename(ov))[0]
            fn = "%s__%s.mdl" % (code, base)
            cp(ov, os.path.join(NEW_DIR, "skins", fn))
            model = "models/csgo_hd/skins/" + fn
            stats["override"] += 1
        else:
            model = "models/csgo_hd/%s/v_%s_0.mdl" % (code, code)
            stats["default"] += 1
        out_lines.append('"%s" "%s" "0" "%s" "%s"' % (name, model, price, rarity))
    with open(INI, "w", encoding="latin1", newline="\r\n") as fh:
        fh.write("\n".join(out_lines) + "\n")

    # 4) nades / molotov / zeus models
    cp(mc("grenades/v_he.mdl"), os.path.join(NEW_DIR, "nades", "v_he.mdl"))
    cp(mc("grenades/v_fb.mdl"), os.path.join(NEW_DIR, "nades", "v_fb.mdl"))
    cp(mc("grenades/v_smoke.mdl"), os.path.join(NEW_DIR, "nades", "v_smoke.mdl"))
    cp(mc("grenades/v_c4.mdl"), os.path.join(NEW_DIR, "nades", "v_c4.mdl"))
    for f in ("v_molotov.mdl", "p_molotov.mdl", "w_molotov.mdl", "w_broken_molotov.mdl"):
        cp(mc(f), os.path.join(NEW_DIR, "molotov", f))
    cp(mc("v_zeus.mdl"), os.path.join(NEW_DIR, "zeus", "v_zeus.mdl"))
    for f in ("p_zeus.mdl", "w_zeus.mdl"):
        src = os.path.join(MODELS, "csgo_v2_models", "zeus", f)
        if not os.path.exists(src):
            src = dl("zeus/" + f)
        cp(src, os.path.join(NEW_DIR, "zeus", f))

    # 5) player agents to unique names
    for slot, rel in PLAYER_MODELS.items():
        src = os.path.join(DLM, "player", *rel.split("/"))
        dst = os.path.join(MODELS, "player", "csgohd_" + slot, "csgohd_" + slot + ".mdl")
        cp(src, dst)

    # 6) validate all model paths referenced by csgo_skins.ini
    refs = set()
    for ln in out_lines:
        m = re.match(r'^"([^"]+)"\s+"([^"]+)"', ln)
        if m and m.group(2).startswith("models/"):
            refs.add(m.group(2))
    defaults = {"models/csgo_hd/%s/v_%s_0.mdl" % (w, w) for w in DEFAULTS}
    missing = [r for r in (refs | defaults) if not os.path.exists(os.path.join(CSTRIKE, *r.split("/")))]
    if missing:
        raise SystemExit("MISSING MODELS: %s" % missing[:10])
    total_files = sum(len(fn) for _, _, fn in os.walk(NEW_DIR))
    total_mb = sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fn in os.walk(NEW_DIR) for f in fn) / 1048576
    print("skins: overrides=%d default=%d knife=%d" % (stats["override"], stats["default"], stats["knife"]))
    print("csgo_hd: %d files, %.1f MB; unique referenced models=%d" % (total_files, total_mb, len(refs | defaults)))


if __name__ == "__main__":
    main()
