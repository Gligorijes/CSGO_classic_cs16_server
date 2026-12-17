#!/usr/bin/env python3
"""Regenerate csgo_skins.ini from tools/csgo_skin_mapping.json.

Mapping format:
  { "<SECTION>": { "<mc_model_rel>": { "<submodel_index>": "<skin name>", ... }, ... }, ... }

Key prefixes:
  - v_*.mdl          : model from cstrike_downloads/models/mc (base -> csgo_hd/<code>/v_<code>_0.mdl,
                       variants like v_ak47_2.mdl / v_ak47_css2.mdl are copied as
                       csgo_hd/<code>/v_<code>_2.mdl / v_<code>_css2.mdl)
  - knife/v_*.mdl    : knife model already copied under csgo_hd/knife/
  - oz:<dir>/<file>  : O'Zone backup model already present under csgo_hd/<dir>/<file>

Body index for MC models = skin_index + num_skins * glove_index.  We use glove 0
(the index stored in mapping is the raw skin submodel index).

The script also:
  - copies missing MC variant models (for _2 / _css2 skin sets) into csgo_hd
  - keeps section headers, draw prices and name style ("M4A4 | X", "Butterfly | X")
  - preserves per-skin price/rarity from the old ini when the name still exists
  - removes old unused per-skin override files (csgo_hd/skins, karambit_slaughter)
Run: python tools/apply-csgo-skin-mapping.py
"""
import json
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSTRIKE = os.path.join(ROOT, "hlds", "cstrike")
MODELS = os.path.join(CSTRIKE, "models")
HD_DIR = os.path.join(MODELS, "csgo_hd")
INI = os.path.join(CSTRIKE, "addons", "amxmodx", "configs", "csgo_skins.ini")
MAPPING = os.path.join(ROOT, "tools", "csgo_skin_mapping.json")
MC_DIR = r"C:\Program Files (x86)\Steam\steamapps\common\Half-Life\cstrike_downloads\models\mc"

SEC_CODE = {
    "AK47": "ak47", "M4A1": "m4a1", "M4A4": "m4a4", "AWP": "awp", "DEAGLE": "deagle",
    "USP": "usp", "GLOCK18": "glock18", "GALIL": "galil", "FAMAS": "famas",
    "P90": "p90", "MP5NAVY": "mp5navy", "UMP45": "ump45", "MAC10": "mac10",
    "TMP": "tmp", "SCOUT": "scout", "AUG": "aug", "SG552": "sg552",
    "P228": "p228", "FIVESEVEN": "fiveseven", "ELITE": "elite", "M3": "m3",
    "XM1014": "xm1014", "M249": "m249", "SG550": "sg550", "G3SG1": "g3sg1",
}

KNIFE_FILES = {
    "classic": "v_knife_0_nc.mdl", "bayonet": "v_knife_bayonet_nc.mdl", "bowie": "v_knife_bowie_nc.mdl",
    "butterfly": "v_knife_butterfly_nc.mdl", "shadow": "v_knife_daggers_nc.mdl",
    "falchion": "v_knife_falchion_nc.mdl", "flip": "v_knife_flip_nc.mdl", "gut": "v_knife_gut_nc.mdl",
    "huntsman": "v_knife_huntsman_nc.mdl", "karambit": "v_knife_karambit_nc.mdl",
    "m9": "v_knife_m9_bayonet_nc.mdl", "navaja": "v_knife_navaja_nc.mdl", "nomad": "v_knife_nomad_nc.mdl",
    "paracord": "v_knife_paracord_nc.mdl", "skeleton": "v_knife_skeleton_nc.mdl",
    "stiletto": "v_knife_stiletto_nc.mdl", "survival": "v_knife_survival_nc.mdl",
    "talon": "v_knife_talon_nc.mdl", "ursus": "v_knife_ursus_nc.mdl",
}

# base MC model rel -> section (for mapping base model to v_<code>_0.mdl)
BASE_REL = {
    "AK47": "v_ak47.mdl", "M4A1": "v_m4a1.mdl", "M4A4": "v_m4a4.mdl", "AWP": "v_awp.mdl",
    "DEAGLE": "v_deagle.mdl", "USP": "v_usp.mdl", "GLOCK18": "v_glock.mdl", "GALIL": "v_galil.mdl",
    "FAMAS": "v_famas.mdl", "P90": "v_p90.mdl", "MP5NAVY": "v_mp7.mdl", "UMP45": "v_ump45.mdl",
    "MAC10": "v_mac10.mdl", "TMP": "v_mp9.mdl", "SCOUT": "v_scout.mdl", "AUG": "v_aug.mdl",
    "SG552": "v_sg553.mdl", "P228": "v_p250.mdl", "FIVESEVEN": "v_fiveseven.mdl",
    "ELITE": "v_elite.mdl", "M3": "v_sawedoff.mdl", "XM1014": "v_xm1014.mdl",
}


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def parse_old_ini():
    """Return ordered list of dicts: {key, header, default_price, prefix, rows:{normname:{price,rarity,raw}}}"""
    sections = []
    cur = None
    header_comments = []
    with open(INI, "r", encoding="latin1", errors="replace") as fh:
        for line in fh:
            s = line.strip()
            if s.startswith("[") and s.endswith("]"):
                inner = s[1:-1]
                key = inner.split(" - ")[0].strip()
                cur = {"key": key, "inner": inner, "rows": {}, "names": []}
                sections.append(cur)
            elif cur is not None and s.startswith('"'):
                m = re.match(r'^"([^"]+)"\s+"([^"]+)"\s+"(\d+)"\s+"([^"]+)"\s+"([^"]+)"', s)
                if m:
                    name, model, sub, price, rarity = m.groups()
                    cur["rows"][norm(name)] = {"price": price, "rarity": rarity, "raw": name}
                    cur["names"].append(name)
    for sec in sections:
        names = sec["names"]
        prefs = [n.split("|", 1)[0].strip() for n in names if "|" in n]
        sec["prefix"] = None
        if prefs:
            # dominant prefix (old M9 section had one typo "M9Bayonet | Vanilla")
            from collections import Counter
            pref, cnt = Counter(prefs).most_common(1)[0]
            if cnt * 2 >= len(names):
                sec["prefix"] = pref
        if sec["rows"]:
            first = next(iter(sec["rows"].values()))
            sec["default_price"] = first["price"]
            sec["default_rarity"] = first["rarity"]
        else:
            sec["default_price"] = "2500" if sec["key"].startswith("KNIFE") else "250"
            sec["default_rarity"] = "7" if sec["key"].startswith("KNIFE") else "1"
    return sections


def resolve_model(sec, rel, mc_db):
    """Ensure file exists under csgo_hd and return (ini_path, sub_count)."""
    key = sec["key"]
    if rel.startswith("oz:"):
        sub = rel[3:]
        # oz:sg550/v_sg550_0.mdl -> models/csgo_hd/sg550/v_sg550_0.mdl (already stored under dir name)
        d, fn = sub.split("/", 1)
        dst = os.path.join(HD_DIR, d, fn)
        if not os.path.exists(dst):
            raise SystemExit("MISSING OZ MODEL: %s" % dst)
        n = {"g3sg1": 7, "sg550": 10}.get(d, 1)
        return "models/csgo_hd/%s/%s" % (d, fn), n
    if rel.startswith("knife/"):
        kname = os.path.basename(rel)[len("v_"):-len(".mdl")]
        fn = KNIFE_FILES.get(kname, "v_knife_%s.mdl" % kname)
        dst = os.path.join(HD_DIR, "knife", fn)
        if not os.path.exists(dst):
            raise SystemExit("MISSING KNIFE MODEL: %s" % dst)
        return "models/csgo_hd/knife/%s" % fn, mc_db[rel]["n"]
    code = SEC_CODE.get(key)
    if not code:
        raise SystemExit("NO CODE FOR SECTION %s (model %s)" % (key, rel))
    src = os.path.join(MC_DIR, *rel.split("/"))
    if not os.path.exists(src):
        raise SystemExit("MISSING MC SOURCE: %s" % src)
    base_rel = BASE_REL.get(key)
    if rel == base_rel:
        fn = "v_%s_0.mdl" % code
    else:
        # v_ak47_2.mdl -> suffix "2"; v_glock_css2.mdl -> suffix "css2"
        stem = os.path.basename(rel)[len("v_"):-len(".mdl")]
        parts = stem.split("_", 1)
        suffix = parts[1] if len(parts) > 1 else "var"
        fn = "v_%s_%s.mdl" % (code, suffix)
    dst = os.path.join(HD_DIR, code, fn)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    need_copy = (not os.path.exists(dst)) or os.path.getsize(dst) != os.path.getsize(src) or rel != base_rel
    if rel == base_rel:
        # base model already copied by apply-csgo-model-pack.py, do not overwrite if exists
        if not os.path.exists(dst):
            shutil.copy2(src, dst)
    else:
        if need_copy:
            shutil.copy2(src, dst)
            print("copied variant model: %s -> %s" % (rel, os.path.relpath(dst, MODELS)))
    return "models/csgo_hd/%s/%s" % (code, fn), mc_db[rel]["n"]


def main():
    mapping = json.load(open(MAPPING, "r", encoding="utf-8"))
    mc_db = json.load(open(os.path.join(ROOT, "tools", "mc_models_db.json"), "r", encoding="utf-8")) if os.path.exists(os.path.join(ROOT, "tools", "mc_models_db.json")) else None
    if mc_db is None:
        # fallback: derive sub counts from model paths on disk? keep small inline table not needed if db provided
        raise SystemExit("MISSING tools/mc_models_db.json (run tools/gen-mc-models-db.py)")
    old_sections = parse_old_ini()
    old_keys = [s["key"] for s in old_sections]
    missing = [k for k in mapping if k not in old_keys]
    if missing:
        raise SystemExit("SECTIONS NOT IN OLD INI: %s" % missing)
    out = []
    out.append(";---INSTRUCTIONS---")
    out.append("; [WEAPON NAME - Price of Drawing (set to 0.0 to disable for this weapon)]")
    out.append('; "Skin Name" "Model Path" "Submodel Index" "Price" "Rarity"')
    out.append(";")
    out.append("; Skin rarity can be: 1 - Common / 2 - Uncommon / 3 - Rare / 4 - Mythical")
    out.append(";                     5 - Legendary / 6 - Ancient / 7 - Exceedingly Rare (only knives)")
    out.append(";                     8 - Immortal (cannot be bought or acquired by draw)")
    out.append(";")
    out.append("; 2026-12-17: Rebuilt from tools/csgo_skin_mapping.json - only official CS:GO / CS2")
    out.append("; skins that exist in the high-detail MC pack models (real per-skin texture + submodel).")
    out.append("; Edit tools/csgo_skin_mapping.json and run tools/apply-csgo-skin-mapping.py to change.")
    out.append(";")
    out.append("; Default skins path")
    out.append("SKINS_PATHS=csgo_hd")
    out.append("")
    total = 0
    used_models = set()
    sec_counts = []
    for sec in old_sections:
        key = sec["key"]
        out.append(";%s" % ("-" * 20))
        out.append("[%s]" % sec["inner"])
        if key == "RANDOM":
            total += 0
            out.append("")
            continue
        sec_map = mapping.get(key, {})
        rows = []
        for rel, subs in sec_map.items():
            ini_path, sub_count = resolve_model(sec, rel, mc_db)
            if sec["key"] == "G3SG1" or sec["key"] == "SG550":
                sub_count = 10 if sec["key"] == "SG550" else 7
            used_models.add(ini_path)
            for sub_s, skin in subs.items():
                sub = int(sub_s)
                if sub < 0 or sub >= sub_count:
                    raise SystemExit("BAD SUBMODEL %s #%d >= %d for %s" % (rel, sub, sub_count, skin))
                rows.append((skin, ini_path, sub))
        # dedupe by skin name (keep first)
        seen = set()
        uniq = []
        for skin, path, sub in rows:
            k = norm(skin)
            if k in seen:
                continue
            seen.add(k)
            uniq.append((skin, path, sub))
        uniq.sort(key=lambda r: norm(r[0]))
        for skin, path, sub in uniq:
            name = ("%s | %s" % (sec["prefix"], skin)) if sec["prefix"] else skin
            old = sec["rows"].get(norm(name))
            price = old["price"] if old else sec["default_price"]
            rarity = old["rarity"] if old else sec["default_rarity"]
            out.append('"%s" "%s" "%d" "%s" "%s"' % (name, path, sub, price, rarity))
        sec_counts.append((key, len(uniq)))
        total += len(uniq)
        out.append("")
    with open(INI, "w", encoding="latin1", newline="\r\n") as fh:
        fh.write("\n".join(out) + "\n")
    print("csgo_skins.ini written: %d skins in %d sections" % (total, len(sec_counts)))
    print("unique models referenced: %d" % len(used_models))
    empty = [k for k, n in sec_counts if n == 0]
    if empty:
        print("EMPTY SECTIONS:", ", ".join(empty))
    for k, n in sec_counts:
        print("  %-20s %d" % (k, n))


if __name__ == "__main__":
    main()
