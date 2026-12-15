#!/usr/bin/env python3
"""Replace our server's stock CS 1.6 sounds with CS:GO sounds taken from the
client's cstrike_downloads packs (csgor / csgom / CSGO / covert).

Sources (client cstrike_downloads/sound):
  - csgor/player/*      -> sound/player/*   (footsteps, pain, death, hit flesh/helmet, headshot)
  - csgor/<weapon>.wav  -> sound/weapons/<stock fire sound>.wav (CS:GO gunshots)
  - csgom/weapons/*     -> grenade explosions / bounce hits
  - CSGO/C4_Beep_*.wav  -> sound/weapons/c4_beep1..5.wav
  - covert/             -> copied whole to sound/covert/ (hitmarkers, roundstart, molotov, ...)
  - covert/weapons/*deploy + covert/molotov/* -> deploy & molotov sounds

Original files are backed up (once) to backups/sound-pre-csgo-swap/.
Usage: python tools/apply-csgo-sound-pack.py
"""
import os
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRV_SOUND = os.path.join(ROOT, "hlds", "cstrike", "sound")
DL_SOUND = r"C:\Program Files (x86)\Steam\steamapps\common\Half-Life\cstrike_downloads\sound"
BACKUP = os.path.join(ROOT, "backups", "sound-pre-csgo-swap")

WEAPONS = "weapons/%s"

# stock file (relative to sound/) <- source (relative to cstrike_downloads/sound/)
MAP = {
    # --- gunshots (csgor CS:GO fire sounds) ---
    "weapons/ak47-1.wav": "csgor/ak47.wav",
    "weapons/ak47-2.wav": "csgor/ak47.wav",
    "weapons/aug-1.wav": "csgor/aug.wav",
    "weapons/awp1.wav": "csgor/awp.wav",
    "weapons/deagle-1.wav": "csgor/deagle.wav",
    "weapons/deagle-2.wav": "csgor/deagle.wav",
    "weapons/elite_fire.wav": "csgor/elite_fire.wav",
    "weapons/famas-1.wav": "csgor/famas-1.wav",
    "weapons/famas-2.wav": "csgor/famas-1.wav",
    "weapons/famas-burst.wav": "csgor/famas-1.wav",
    "weapons/fiveseven-1.wav": "csgor/fiveseven.wav",
    "weapons/g3sg1-1.wav": "csgor/g3sg1.wav",
    "weapons/galil-1.wav": "csgor/galil.wav",
    "weapons/galil-2.wav": "csgor/galil.wav",
    "weapons/glock18-1.wav": "csgor/glock18-1.wav",
    "weapons/glock18-2.wav": "csgor/glock18-2.wav",
    "weapons/m249-1.wav": "csgor/m249.wav",
    "weapons/m249-2.wav": "csgor/m249.wav",
    "weapons/m3-1.wav": "csgor/m3.wav",
    "weapons/xm1014-1.wav": "csgor/xm1014.wav",
    "weapons/m4a1-1.wav": "csgor/m4a1.wav",
    "weapons/m4a1_unsil-1.wav": "csgor/m4a1_unsil.wav",
    "weapons/m4a1_unsil-2.wav": "csgor/m4a1_unsil.wav",
    "weapons/mac10-1.wav": "csgor/mac10.wav",
    "weapons/mp5-1.wav": "csgor/mp5.wav",
    "weapons/mp5-2.wav": "csgor/mp5.wav",
    "weapons/p90-1.wav": "csgor/p90.wav",
    "weapons/p228-1.wav": "csgor/p228.wav",
    "weapons/scout_fire-1.wav": "csgor/scout_fire.wav",
    "weapons/sg550-1.wav": "csgor/sg550.wav",
    "weapons/sg552-1.wav": "csgor/sg552.wav",
    "weapons/sg552-2.wav": "csgor/sg552.wav",
    "weapons/tmp-1.wav": "csgor/tmp.wav",
    "weapons/tmp-2.wav": "csgor/tmp.wav",
    "weapons/ump45-1.wav": "csgor/ump45.wav",
    "weapons/usp1.wav": "csgor/usp.wav",
    "weapons/usp_unsil-1.wav": "csgor/usp_unsil.wav",
    "weapons/dryfire_pistol.wav": "csgor/dryfire_pistol.wav",
    "weapons/dryfire_rifle.wav": "csgor/dryfire_rifle.wav",
    # --- grenades ---
    "weapons/hegrenade-1.wav": "csgom/weapons/he_explode2.wav",
    "weapons/hegrenade-2.wav": "csgom/weapons/he_explode2.wav",
    "weapons/flashbang-1.wav": "CSGO/FlashBanG_Explode_1.wav",
    "weapons/flashbang-2.wav": "CSGO/FlashBanG_Explode_1.wav",
    "weapons/grenade_hit1.wav": "csgom/weapons/grenade_hit1.wav",
    "weapons/grenade_hit2.wav": "csgom/weapons/grenade_hit1.wav",
    "weapons/grenade_hit3.wav": "csgom/weapons/grenade_hit1.wav",
    "weapons/he_bounce-1.wav": "csgom/weapons/grenade_hit1.wav",
    # --- C4 ---
    "weapons/c4_beep1.wav": "CSGO/C4_Beep_1.wav",
    "weapons/c4_beep2.wav": "CSGO/C4_Beep_2.wav",
    "weapons/c4_beep3.wav": "CSGO/C4_Beep_3.wav",
    "weapons/c4_beep4.wav": "CSGO/C4_Beep_4.wav",
    "weapons/c4_beep5.wav": "CSGO/C4_Beep_5.wav",
    "weapons/c4_plant.wav": "csgor/bomb_planting.wav",
    # --- deploy ---
    "weapons/awp_deploy.wav": "covert/weapons/default_deploy.wav",
    "weapons/m4a1_deploy.wav": "covert/weapons/default_deploy.wav",
    "weapons/de_deploy.wav": "covert/weapons/pistol_deploy.wav",
    "weapons/elite_deploy.wav": "covert/weapons/pistol_deploy.wav",
    # --- molotov (covert) ---
    "weapons/molotov_draw.wav": "covert/molotov/molotov_draw.wav",
    "weapons/molotov_explode.wav": "covert/molotov/molotov_explode.wav",
    "weapons/molotov_extinguish.wav": "covert/molotov/molotov_extinguish.wav",
    "weapons/molotov_fire.wav": "covert/molotov/molotov_fire.wav",
    "weapons/molotov_pinpull.wav": "covert/molotov/molotov_pinpull.wav",
    "weapons/molotov_throw.wav": "covert/molotov/molotov_throw.wav",
}


def ensure_parent(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)


def backup(dst):
    rel = os.path.relpath(dst, SRV_SOUND)
    b = os.path.join(BACKUP, rel)
    if os.path.exists(dst) and not os.path.exists(b):
        ensure_parent(b)
        shutil.copy2(dst, b)


def main():
    n = 0
    for target, src_rel in MAP.items():
        src = os.path.join(DL_SOUND, *src_rel.split("/"))
        dst = os.path.join(SRV_SOUND, *target.split("/"))
        if not os.path.exists(src):
            print("MISSING SOURCE", src_rel)
            continue
        backup(dst)
        ensure_parent(dst)
        shutil.copy2(src, dst)
        n += 1
    # player sounds (full CS:GO footsteps / pain / death / hit flesh / headshots)
    p_src = os.path.join(DL_SOUND, "csgor", "player")
    p_dst = os.path.join(SRV_SOUND, "player")
    pn = 0
    for f in sorted(os.listdir(p_src)):
        if not f.lower().endswith(".wav"):
            continue
        s = os.path.join(p_src, f)
        d = os.path.join(p_dst, f)
        backup(d)
        shutil.copy2(s, d)
        pn += 1
    # covert pack (hitmarkers, roundstart, etc.)
    c_src = os.path.join(DL_SOUND, "covert")
    c_dst = os.path.join(SRV_SOUND, "covert")
    cn = 0
    for dp, dn, fn in os.walk(c_src):
        for f in fn:
            s = os.path.join(dp, f)
            rel = os.path.relpath(s, c_src)
            d = os.path.join(c_dst, rel)
            ensure_parent(d)
            shutil.copy2(s, d)
            cn += 1
    print("weapons/misc replaced: %d, player replaced: %d, covert copied: %d" % (n, pn, cn))


if __name__ == "__main__":
    main()
