#!/usr/bin/env python3
"""Build our new CS:GO viewmodel/skin pack (models/csgo_x) from the packs the
client downloaded from the reference servers (cstrike_downloads/models):

  - csgoclassyv2 / csgoclassy : CSGO Classy (Covert network) viewmodels + knives
  - skinuri / csgoskins1 / csgotest2 / CSGOGF : extra per-skin viewmodels
  - AZ_CSGO/domyslne          : CS:GO default viewmodels for weapons missing in Classy
  - csgo_default              : CS:GO default CT knife

Rewrites csgo_skins.ini:
  SKINS_PATHS=csgo_x
  every skin line -> standalone model file (submodel 0) when a matching source model
  exists, otherwise the weapon's new CS:GO default model (also submodel 0).
  This replaces the old multi-submodel O'Zone models (csgo_v2_skins) which
  overlapped/glitched on newer CS 1.6 clients.

Also replaces:
  - models/player/<slot>/<slot>.mdl with CS:GO agent models from downloads/models/player
  - root models/w_*.mdl (world/dropped weapons) with CS:GO world models
    (csgo_v2_models w_* + AZ_CSGO/c4new w_c4/w_flashbang/w_hegrenade/w_smokegrenade)

Run: python tools/apply-csgo-model-pack.py
"""
import os
import re
import shutil
import collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSTRIKE = os.path.join(ROOT, "hlds", "cstrike")
MODELS = os.path.join(CSTRIKE, "models")
INI = os.path.join(CSTRIKE, "addons", "amxmodx", "configs", "csgo_skins.ini")
BAK = os.path.join(ROOT, "backups")
DLM = r"C:\Program Files (x86)\Steam\steamapps\common\Half-Life\cstrike_downloads\models"
NEW_DIR = os.path.join(MODELS, "csgo_x")

SEC = {
    "AK47": "ak47", "M4A1": "m4a1", "M4A4": "m4a4", "AWP": "awp", "DEAGLE": "deagle",
    "USP": "usp", "GLOCK18": "glock18", "GALIL": "galil", "FAMAS": "famas",
    "P90": "p90", "MP5NAVY": "mp5navy", "UMP45": "ump45", "MAC10": "mac10",
    "TMP": "tmp", "SCOUT": "scout", "AUG": "aug", "SG552": "sg552",
    "P228": "p228", "FIVESEVEN": "fiveseven", "ELITE": "elite", "M3": "m3",
    "XM1014": "xm1014", "M249": "m249", "SG550": "sg550", "G3SG1": "g3sg1",
}
CLSV2_TOK = {
    "ak47": "ak47", "awp": "awp", "m4a1": "m4a1", "m4a4": "m4a4", "deagle": "deagle",
    "usp": "usp", "glock": "glock18", "famas": "famas", "galil": "galil",
    "fiveseven": "fiveseven", "elite": "elite", "m249": "m249", "mac": "mac10",
    "p90": "p90", "scout": "scout", "sg552": "sg552", "ump45": "ump45",
    "xm": "xm1014", "aug": "aug",
}
# defaults: weaponName[7] -> source path relative to DLM
DEFAULTS = {
    "ak47": "csgoclassyv2/v_ak47_0.mdl",
    "aug": "csgoclassyv2/v_aug_0.mdl",
    "awp": "csgoclassyv2/v_awp_0.mdl",
    "deagle": "csgoclassyv2/v_deagle_0.mdl",
    "elite": "csgoclassyv2/v_elite_0.mdl",
    "famas": "csgoclassyv2/v_famas_0.mdl",
    "fiveseven": "csgoclassyv2/v_fiveseven_0.mdl",
    "galil": "csgoclassyv2/v_galil_0.mdl",
    "glock18": "csgoclassyv2/v_glock_0.mdl",
    "m249": "csgoclassyv2/v_m249_0.mdl",
    "m4a1": "csgoclassyv2/v_m4a1_0.mdl",
    "mac10": "csgoclassyv2/v_mac_0.mdl",
    "p90": "csgoclassyv2/v_p90_0.mdl",
    "scout": "csgoclassyv2/v_scout_0.mdl",
    "sg552": "csgoclassyv2/v_sg552_0.mdl",
    "ump45": "csgoclassyv2/v_ump45_0.mdl",
    "usp": "csgoclassyv2/v_usp_0.mdl",
    "xm1014": "csgoclassyv2/v_xm_0.mdl",
    # Classy v2 nema ova oruzja -> AZ_CSGO default CS:GO viewmodels
    "g3sg1": "AZ_CSGO/domyslne/v_g3sg1.mdl",
    "sg550": "AZ_CSGO/domyslne/v_sg550.mdl",
    "tmp": "AZ_CSGO/domyslne/v_tmp.mdl",
    "mp5navy": "AZ_CSGO/domyslne/v_mp5navy.mdl",
    "p228": "AZ_CSGO/domyslne/v_p228.mdl",
    "m3": "AZ_CSGO/domyslne/v_m3.mdl",
    "knife": "csgo_default/v_knife_ct.mdl",
}
# knife sections: section -> explicit source or dict skin->source (default model used if missing)
KNIVES = {
    "KNIFE": {},
    "KNIFE_BAYONET": {"*": "csgoclassyv2/v_bayonet_1.mdl"},
    "KNIFE_BOWIE": {"*": "csgoclassyv2/v_bowie_2.mdl"},
    "KNIFE_BUTTERFLY": {"*": "csgoclassyv2/v_butterfly_1.mdl"},
    "KNIFE_DAGGERS": {},
    "KNIFE_FALCHION": {},
    "KNIFE_FLIP": {"*": "csgoclassyv2/v_flip_fade.mdl", "fade": "csgoclassyv2/v_flip_fade.mdl",
                   "lore": "csgoclassyv2/v_flip_lore.mdl", "slaughter": "csgoclassyv2/v_flip_slaughter.mdl",
                   "autotronic": "csgoclassyv2/v_flip_autotronic.mdl"},
    "KNIFE_GUT": {"*": "csgoclassyv2/v_gut_lore.mdl", "lore": "csgoclassyv2/v_gut_lore.mdl",
                  "autotronic": "csgoclassyv2/v_gut_auto.mdl"},
    "KNIFE_HUNTSMAN": {"*": "csgoclassyv2/v_huntsman_2.mdl"},
    "KNIFE_KARAMBIT": {"*": "csgoclassyv2/v_karambit_1.mdl"},
    "KNIFE_M9_BAYONET": {"*": "csgoclassyv2/v_m9_1.mdl"},
    "KNIFE_NAVAJA": {"*": "csgoclassyv2/v_navaja_2.mdl"},
    "KNIFE_NOMAD": {"*": "csgoclassyv2/v_nomad_1.mdl"},
    "KNIFE_PARACORD": {"*": "csgoclassyv2/v_paracord_1.mdl"},
    "KNIFE_SKELETON": {"*": "csgoclassyv2/v_skeleton_1.mdl"},
    "KNIFE_STILETTO": {"*": "csgoclassyv2/v_stiletto_2.mdl"},
    "KNIFE_SURVIVAL": {},
    "KNIFE_TALON": {"*": "csgoclassyv2/v_talon_2.mdl"},
    "KNIFE_URSUS": {"*": "csgoclassyv2/v_ursus_2.mdl"},
}

# player slots -> CS:GO agent model from downloads/models/player
PLAYER_MODELS = {
    "ct": {
        "gsg9": "ct_goldvip/ct_goldvip.mdl",     # internal gsg9
        "gign": "ct_silvervip/ct_silvervip.mdl", # internal gign
        "sas": "st6_ricksaw/st6_ricksaw.mdl",    # SEAL Team 6
        "urban": "farlow_swat/farlow_swat.mdl",
        "vip": "ct_admin/ct_admin.mdl",
    },
    "t": {
        "arctic": "bloody_darryl/bloody_darryl.mdl",
        "guerilla": "cs2_crasswater/cs2_crasswater.mdl",
        "leet": "miami_darryl/miami_darryl.mdl",
        "terror": "balkan_romanov/balkan_romanov.mdl",
    },
}
# stock root viewmodels (grenades/C4/knife) -> CS:GO models from downloads
ROOT_V_MODELS = {
    "v_hegrenade.mdl": "AZ_CSGO/domyslne/v_hegrenade.mdl",
    "v_flashbang.mdl": "AZ_CSGO/domyslne/v_flashbang.mdl",
    "v_smokegrenade.mdl": "AZ_CSGO/domyslne/v_smokegrenade.mdl",
    "v_c4.mdl": "AZ_CSGO/c4new/v_c4.mdl",
    "v_knife.mdl": "csgo_default/v_knife_ct.mdl",
}
# world models: root name -> source (relative to MODELS)
WORLD_MODELS = {
    "w_ak47.mdl": "csgo_v2_models/ak47/w_ak47.mdl",
    "w_aug.mdl": "csgo_v2_models/aug/w_aug.mdl",
    "w_awp.mdl": "csgo_v2_models/awp/w_awp.mdl",
    "w_deagle.mdl": "csgo_v2_models/deagle/w_deagle.mdl",
    "w_elite.mdl": "csgo_v2_models/elite/w_elite.mdl",
    "w_famas.mdl": "csgo_v2_models/famas/w_famas.mdl",
    "w_fiveseven.mdl": "csgo_v2_models/fiveseven/w_fiveseven.mdl",
    "w_g3sg1.mdl": "csgo_v2_models/g3sg1/w_g3sg1.mdl",
    "w_galil.mdl": "csgo_v2_models/galil/w_galil.mdl",
    "w_glock18.mdl": "csgo_v2_models/glock18/w_glock18.mdl",
    "w_m249.mdl": "csgo_v2_models/m249/w_m249.mdl",
    "w_m3.mdl": "csgo_v2_models/m3/w_m3.mdl",
    "w_m4a1.mdl": "csgo_v2_models/m4a1/w_m4a1.mdl",
    "w_mac10.mdl": "csgo_v2_models/mac10/w_mac10.mdl",
    "w_mp5.mdl": "csgo_v2_models/mp5navy/w_mp5navy.mdl",
    "w_p228.mdl": "csgo_v2_models/p228/w_p228.mdl",
    "w_p90.mdl": "csgo_v2_models/p90/w_p90.mdl",
    "w_scout.mdl": "csgo_v2_models/scout/w_scout.mdl",
    "w_sg550.mdl": "csgo_v2_models/sg550/w_sg550.mdl",
    "w_sg552.mdl": "csgo_v2_models/sg552/w_sg552.mdl",
    "w_tmp.mdl": "csgo_v2_models/tmp/w_tmp.mdl",
    "w_ump45.mdl": "csgo_v2_models/ump45/w_ump45.mdl",
    "w_usp.mdl": "csgo_v2_models/usp/w_usp.mdl",
    "w_xm1014.mdl": "csgo_v2_models/xm1014/w_xm1014.mdl",
    "w_knife.mdl": "csgo_v2_models/knife/w_knife.mdl",
    # grenades/C4: CS:GO world models from AZ_CSGO/c4new
    "w_c4.mdl": "AZ_CSGO/c4new/w_c4.mdl",
    "w_flashbang.mdl": "AZ_CSGO/c4new/w_flashbang.mdl",
    "w_hegrenade.mdl": "AZ_CSGO/c4new/w_hegrenade.mdl",
    "w_smokegrenade.mdl": "AZ_CSGO/c4new/w_smokegrenade.mdl",
}


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def ensure_parent(p):
    os.makedirs(os.path.dirname(p), exist_ok=True)


def copy_with_backup(src, dst, backup_rel):
    if not os.path.exists(src):
        raise SystemExit("missing source: " + src)
    if os.path.exists(dst):
        b = os.path.join(BAK, backup_rel, os.path.basename(dst))
        if not os.path.exists(b):
            ensure_parent(b)
            shutil.copy2(dst, b)
    ensure_parent(dst)
    shutil.copy2(src, dst)


def build_pool():
    """code -> {suffix_norm: (prio, src_path, label)}"""
    raw = collections.defaultdict(list)

    def add(code, suffix, path, prio, label):
        if not os.path.exists(path):
            return
        raw[code].append((norm(suffix), prio, path, label))

    # 1) csgoclassyv2
    d = os.path.join(DLM, "csgoclassyv2")
    for f in sorted(os.listdir(d)):
        if not f.endswith(".mdl"):
            continue
        m = re.match(r"v_([a-z0-9]+?)_(.+)\.mdl$", f)
        if not m:
            continue
        tok, suf = m.group(1), m.group(2)
        if tok in CLSV2_TOK and suf != "0":
            add(CLSV2_TOK[tok], suf, os.path.join(d, f), 1, "csgoclassyv2/" + f)
    # 2) csgoclassy explicit gun models
    d = os.path.join(DLM, "csgoclassy")
    explicit = {
        "v_elite_dualing.mdl": ("elite", "dualing"),
        "v_p250_seeyalater.mdl": ("p228", "seeyalater"),
        "v_p250_supernova.mdl": ("p228", "supernova"),
        "v_mac_discotech.mdl": ("mac10", "discotech"),
    }
    for f, (code, suf) in explicit.items():
        add(code, suf, os.path.join(d, f), 3, "csgoclassy/" + f)
    # 3) generic packs: scan v_<weapon>_<suffix>.mdl
    gen = [("skinuri", 2), ("csgoskins1", 4), ("csgotest2", 5), ("CSGOGF", 6), ("csgotest", 7)]
    tokens = sorted(set(["glock18", "mp5navy", "mac10", "xm1014", "sg553", "ssg", "dual"] +
                        list(CLSV2_TOK.keys())), key=len, reverse=True)
    for rel, prio in gen:
        root = os.path.join(DLM, rel)
        if not os.path.isdir(root):
            continue
        for dp, dn, fn in os.walk(root):
            for f in fn:
                if not f.lower().endswith(".mdl") or not f.startswith("v_"):
                    continue
                rest = f[2:-4]
                for tok in tokens:
                    if not rest.startswith(tok):
                        continue
                    after = rest[len(tok):]
                    if after.startswith("_"):
                        after = after[1:]
                    if not after:
                        continue
                    code = CLSV2_TOK.get(tok)
                    if not code:
                        continue
                    add(code, after, os.path.join(dp, f), prio,
                        rel + "/" + os.path.relpath(os.path.join(dp, f), root).replace("\\", "/"))
                    break
    # normalize suffix aliases and pick best priority per suffix
    suf_alias = {"asimov": "asiimov"}
    pool = {}
    for code, items in raw.items():
        best = {}
        for suf, prio, path, label in items:
            s = suf_alias.get(suf, suf)
            if s not in best or (prio, len(path)) < (best[s][0], len(best[s][2])):
                best[s] = (prio, label, path)
        pool[code] = best
    return pool


def match_skin(code, skin, cands):
    sk = norm(skin)
    if sk in cands:
        return sk
    best = None
    for cs in cands:
        if len(cs) < 3:
            continue
        if sk.startswith(cs) or sk.endswith(cs) or cs.startswith(sk):
            if best is None or len(cs) > len(best):
                best = cs
    # generic packs sometimes append "new" / "2" (e.g. v_deagle_dragonlore_new.mdl)
    if best is None:
        for cs in cands:
            for suf2 in ("new", "new2", "2", "new1", "1"):
                if cs == sk + suf2:
                    return cs
    return best


def main():
    pool = build_pool()
    os.makedirs(BAK, exist_ok=True)
    ini_bak = os.path.join(BAK, "csgo_skins-pre-csgo-model-swap.ini")
    if os.path.exists(INI) and not os.path.exists(ini_bak):
        shutil.copy2(INI, ini_bak)

    # 1) defaults -> models/csgo_x/<wpn>/v_<wpn>_0.mdl
    os.makedirs(NEW_DIR, exist_ok=True)
    for wpn, rel in DEFAULTS.items():
        src = os.path.join(DLM, *rel.split("/"))
        dst = os.path.join(NEW_DIR, wpn, "v_%s_0.mdl" % wpn)
        if not os.path.exists(src):
            raise SystemExit("missing default model " + src)
        ensure_parent(dst)
        shutil.copy2(src, dst)

    # 2) copy skin/knife models to models/csgo_x/skins/<code>__<basename>.mdl
    skin_dest = {}  # dest relative model path -> src path

    def register_skin_model(code, src):
        base = os.path.splitext(os.path.basename(src))[0]
        rel = "csgo_x/skins/%s__%s.mdl" % (code, base)
        if rel not in skin_dest:
            skin_dest[rel] = src
        return "models/" + rel

    out = []
    stats = collections.Counter()
    unmatched = collections.Counter()
    with open(INI, "r", encoding="latin1", errors="replace") as fh:
        lines = fh.read().splitlines()
    cur = None
    for ln in lines:
        s = ln.strip()
        if s.startswith("SKINS_PATHS="):
            out.append("SKINS_PATHS=csgo_x")
            continue
        if s.startswith("["):
            cur = s.strip("[]").split(" - ")[0].strip()
            out.append(ln)
            continue
        if not cur or not s.startswith('"'):
            out.append(ln)
            continue
        if cur == "RANDOM":
            out.append(ln)
            continue
        m = re.match(r'^"([^"]+)"\s+"([^"]+)"\s+"(\d+)"\s+"([^"]+)"\s+"([^"]+)"\s*$', s)
        if not m:
            out.append(ln)
            continue
        name, oldmodel, oldbody, price, rarity = m.groups()
        skin_part = name.split("|", 1)[1].strip() if "|" in name else name
        if cur in KNIVES:
            spec = KNIVES[cur]
            rel = spec.get(norm(skin_part)) or spec.get("*")
            if rel:
                src = os.path.join(DLM, *rel.split("/"))
                if os.path.exists(src):
                    model = register_skin_model("knife", src)
                    stats[cur] += 1
                else:
                    model = "models/csgo_x/knife/v_knife_0.mdl"
                    unmatched[cur] += 1
            else:
                model = "models/csgo_x/knife/v_knife_0.mdl"
                unmatched[cur] += 1
            out.append('"%s" "%s" "0" "%s" "%s"' % (name, model, price, rarity))
            continue
        code = SEC.get(cur)
        if not code:
            out.append(ln)
            continue
        cands = pool.get(code, {})
        suf = match_skin(code, skin_part, cands)
        if suf:
            prio, label, src = cands[suf]
            model = register_skin_model(code, src)
            stats[cur] += 1
        else:
            if code == "m4a4":
                model = "models/csgo_x/m4a1/v_m4a1_0.mdl"
            else:
                model = "models/csgo_x/%s/v_%s_0.mdl" % (code, code)
            unmatched[cur] += 1
        out.append('"%s" "%s" "0" "%s" "%s"' % (name, model, price, rarity))

    # write skin models
    for rel, src in skin_dest.items():
        dst = os.path.join(MODELS, *rel.split("/"))
        ensure_parent(dst)
        shutil.copy2(src, dst)

    # write rewritten ini
    with open(INI, "w", encoding="latin1", newline="\r\n") as fh:
        fh.write("\n".join(out) + "\n")

    # validate all referenced models exist and count unique models
    refs = set()
    for ln in out:
        m = re.match(r'^"([^"]+)"\s+"([^"]+)"', ln)
        if m and m.group(2).startswith("models/"):
            refs.add(m.group(2))
    missing = [r for r in refs if not os.path.exists(os.path.join(CSTRIKE, *r.split("/")))]
    defaults = {"models/csgo_x/%s/v_%s_0.mdl" % (w, w) for w in DEFAULTS}
    print("skins matched to dedicated models: %d, fallback to default: %d" %
          (sum(stats.values()), sum(unmatched.values())))
    print("unique skin models: %d, unique default models: %d, refs total: %d" %
          (len(skin_dest), len(defaults), len(refs | defaults)))
    if missing:
        raise SystemExit("MISSING MODELS: %s" % missing[:10])
    for sec in list(KNIVES.keys()) + list(SEC.keys()):
        tot = stats[sec] + unmatched[sec]
        if tot:
            print("  %-18s dedicated %2d / %2d" % (sec, stats[sec], tot))

    # 3) player models
    for team, slots in PLAYER_MODELS.items():
        for slot, rel in slots.items():
            src = os.path.join(DLM, "player", *rel.split("/"))
            dst = os.path.join(MODELS, "player", slot, slot + ".mdl")
            copy_with_backup(src, dst, "models-player-old")
            print("player", slot, "<-", rel, os.path.getsize(src))

    # 4) world models (root w_*.mdl)
    for name, rel in WORLD_MODELS.items():
        # AZ_CSGO/C4 world models dolaze iz klijentskih downloada, ostali iz naseg csgo_v2_models
        base = DLM if rel.startswith("AZ_CSGO/") else MODELS
        src = os.path.join(base, *rel.split("/"))
        dst = os.path.join(MODELS, name)
        copy_with_backup(src, dst, "models-root-w-old")
    print("world models replaced:", len(WORLD_MODELS))

    # 5) stock root viewmodels for grenades / C4 / knife
    for name, rel in ROOT_V_MODELS.items():
        src = os.path.join(DLM, *rel.split("/"))
        dst = os.path.join(MODELS, name)
        copy_with_backup(src, dst, "models-root-v-old")
    # 5b) svi ostali stock root v_<weapon>.mdl -> novi CS:GO defaulti iz csgo_x
    root_v_map = {
        "v_ak47.mdl": "ak47", "v_aug.mdl": "aug", "v_awp.mdl": "awp", "v_deagle.mdl": "deagle",
        "v_elite.mdl": "elite", "v_famas.mdl": "famas", "v_fiveseven.mdl": "fiveseven",
        "v_g3sg1.mdl": "g3sg1", "v_galil.mdl": "galil", "v_glock18.mdl": "glock18",
        "v_m249.mdl": "m249", "v_m3.mdl": "m3", "v_m4a1.mdl": "m4a1", "v_mac10.mdl": "mac10",
        "v_mp5.mdl": "mp5navy", "v_p228.mdl": "p228", "v_p90.mdl": "p90", "v_scout.mdl": "scout",
        "v_sg550.mdl": "sg550", "v_sg552.mdl": "sg552", "v_tmp.mdl": "tmp", "v_ump45.mdl": "ump45",
        "v_usp.mdl": "usp", "v_xm1014.mdl": "xm1014",
    }
    for name, wpn in root_v_map.items():
        src = os.path.join(NEW_DIR, wpn, "v_%s_0.mdl" % wpn)
        dst = os.path.join(MODELS, name)
        copy_with_backup(src, dst, "models-root-v-old")
    print("root v_ models replaced:", len(ROOT_V_MODELS) + len(root_v_map))


if __name__ == "__main__":
    main()
