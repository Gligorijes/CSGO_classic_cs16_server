// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream author: hellmonja (CS:GO Grenade Callouts v1.0)
// Ported / rewritten for AMXX 1.10 + nas server:
//   - CS:GO radio glasovi za flash / HE / smoke / Molotov (radio/grenades/*.wav)
//   - srpske poruke u chatu (configs/grenade_callouts.ini, 12 linija: 3 po tipu)
//   - Molotov prepoznat preko csgo_was_molotov_throw() native-a (csgo_molotov)
//   - samo za zive saigrace u istom timu; podrazumevano bez bot spama
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <cstrike>

native csgo_was_molotov_throw(id);

#define PLUGIN  "CS:GO Grenade Callouts"
#define VERSION "2.0"
#define AUTHOR  "hellmonja & Gligorije (custom)"

#define NUM_TYPES  4    // 0=flash, 1=HE, 2=smoke, 3=molotov
#define NUM_SOUNDS 3

new const g_szRadioSounds[2][NUM_TYPES][NUM_SOUNDS][] =
{
    // CT
    {
        {
            "radio/grenades/ct_flashbang01.wav",
            "radio/grenades/ct_flashbang02.wav",
            "radio/grenades/ct_flashbang03.wav"
        },
        {
            "radio/grenades/ct_grenade01.wav",
            "radio/grenades/ct_grenade02.wav",
            "radio/grenades/ct_grenade03.wav"
        },
        {
            "radio/grenades/ct_smoke01.wav",
            "radio/grenades/ct_smoke02.wav",
            "radio/grenades/ct_smoke03.wav"
        },
        {
            "radio/grenades/ct_molotov01.wav",
            "radio/grenades/ct_molotov02.wav",
            "radio/grenades/ct_molotov03.wav"
        }
    },
    // T
    {
        {
            "radio/grenades/t_flashbang01.wav",
            "radio/grenades/t_flashbang02.wav",
            "radio/grenades/t_flashbang03.wav"
        },
        {
            "radio/grenades/t_grenade01.wav",
            "radio/grenades/t_grenade02.wav",
            "radio/grenades/t_grenade03.wav"
        },
        {
            "radio/grenades/t_smoke01.wav",
            "radio/grenades/t_smoke02.wav",
            "radio/grenades/t_smoke03.wav"
        },
        {
            "radio/grenades/t_molotov01.wav",
            "radio/grenades/t_molotov02.wav",
            "radio/grenades/t_molotov04.wav"
        }
    }
};

new g_szCallout[NUM_TYPES][NUM_SOUNDS][96];

new g_pEnabled;
new g_pBots;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_callouts_enabled", "1");
    g_pBots = register_cvar("csgo_callouts_bots", "0");

    SetDefaultCallouts();
    LoadCalloutsConfig();

    server_print("[CS:GO Callouts] v%s loaded (CT/T radio glasovi: flash/HE/smoke/Molotov)", VERSION);
}

public plugin_precache()
{
    for (new team = 0; team < 2; team++)
    {
        for (new type = 0; type < NUM_TYPES; type++)
        {
            for (new snd = 0; snd < NUM_SOUNDS; snd++)
                precache_sound(g_szRadioSounds[team][type][snd]);
        }
    }
}

stock SetDefaultCallouts()
{
    // 0 = flash
    copy(g_szCallout[0][0], charsmax(g_szCallout[][]), "Bacam flashbang!");
    copy(g_szCallout[0][1], charsmax(g_szCallout[][]), "Flashbang ide!");
    copy(g_szCallout[0][2], charsmax(g_szCallout[][]), "Pokrivam flashbangom!");

    // 1 = HE
    copy(g_szCallout[1][0], charsmax(g_szCallout[][]), "Granata!");
    copy(g_szCallout[1][1], charsmax(g_szCallout[][]), "Bacam granatu!");
    copy(g_szCallout[1][2], charsmax(g_szCallout[][]), "Granata ide!");

    // 2 = smoke
    copy(g_szCallout[2][0], charsmax(g_szCallout[][]), "Dimna!");
    copy(g_szCallout[2][1], charsmax(g_szCallout[][]), "Bacam dimnu!");
    copy(g_szCallout[2][2], charsmax(g_szCallout[][]), "Pokrivam dimnom!");

    // 3 = molotov
    copy(g_szCallout[3][0], charsmax(g_szCallout[][]), "Molotov!");
    copy(g_szCallout[3][1], charsmax(g_szCallout[][]), "Bacam Molotov!");
    copy(g_szCallout[3][2], charsmax(g_szCallout[][]), "Zapaljiv teren!");
}

stock LoadCalloutsConfig()
{
    new szFile[128];
    get_configsdir(szFile, charsmax(szFile));
    add(szFile, charsmax(szFile), "/grenade_callouts.ini");

    if (!file_exists(szFile))
        return;

    new f = fopen(szFile, "rt");

    if (!f)
        return;

    new szLine[128];
    new type = 0, variant = 0;

    while (!feof(f) && type < NUM_TYPES)
    {
        fgets(f, szLine, charsmax(szLine));
        trim(szLine);

        if (!szLine[0] || szLine[0] == ';' || (szLine[0] == '/' && szLine[1] == '/'))
            continue;

        copy(g_szCallout[type][variant], charsmax(g_szCallout[][]), szLine);

        variant++;
        if (variant >= NUM_SOUNDS)
        {
            variant = 0;
            type++;
        }
    }

    fclose(f);
}

public grenade_throw(id, grenadeEnt, wpnid)
{
    if (!get_pcvar_num(g_pEnabled))
        return;

    if (!is_user_connected(id) || !is_user_alive(id) || is_user_hltv(id))
        return;

    if (is_user_bot(id) && !get_pcvar_num(g_pBots))
        return;

    new type;

    switch (wpnid)
    {
        case CSW_FLASHBANG:
            type = 0;
        case CSW_SMOKEGRENADE:
            type = 2;
        case CSW_HEGRENADE:
            type = csgo_was_molotov_throw(id) ? 3 : 1;
        default:
            return;
    }

    new isCT = (cs_get_user_team(id) == CS_TEAM_CT) ? 1 : 0;
    new variant = random_num(0, NUM_SOUNDS - 1);
    new szName[32];
    get_user_name(id, szName, charsmax(szName));

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !is_user_alive(i) || is_user_hltv(i))
            continue;

        if ((cs_get_user_team(i) == CS_TEAM_CT) != (isCT == 1))
            continue;

        client_cmd(i, "spk ^"%s^"", g_szRadioSounds[isCT][type][variant]);
        client_print_color(i, print_chat, "^4[RADIO]^1 ^3%s^1: %s", szName, g_szCallout[type][variant]);
    }
}
