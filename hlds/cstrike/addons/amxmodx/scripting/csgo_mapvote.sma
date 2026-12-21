// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Map Vote / RTV
//   - say /rtv -> glasanje za sledecu mapu (60% igraca)
//   - automatsko glasanje na kraju mape (event 30)
//   - admin: amx_mapvote (odmah pokrece glasanje)
// ===========================================================================

#include <amxmodx>
#include <amxmisc>

#define PLUGIN  "CS:GO Map Vote"
#define VERSION "1.3"
#define AUTHOR  "Gligorije (custom)"

#define MAP_COUNT 20
#define VOTE_CHOICES 7
#define TASK_VOTE_TIMEOUT 8530
#define TASK_CHANGE_LEVEL 8531

new const g_szMaps[MAP_COUNT][] =
{
    "de_dust2",
    "csgo_mirage",
    "csgo_inferno",
    "csgo_nuke",
    "csgo_dust2",
    "csgo_overpass",
    "csgo_train",
    "csgo_cache",
    "csgo_militia",
    "de_safehouse_csgo",
    "de_vertigo_go",
    "css_train_go",
    "csg_office",
    "csg_office_night",
    "css_dust2winter_go",
    "de_cpl_fire",
    "de_cpl_mill",
    "de_cpl_strike",
    "fy_pool_day_go",
    "awp_india_nav72_go"
};

new g_pEnabled;

new bool:g_bVoteActive;
new bool:g_bEndVote;
new bool:g_bChangeScheduled;
new bool:g_bRtvVoted[MAX_PLAYERS + 1];
new bool:g_bVoteCast[MAX_PLAYERS + 1];
new g_iVoteMenu[MAX_PLAYERS + 1];
new g_iVotes[MAP_COUNT];
new g_iVoteChoices[VOTE_CHOICES];
new g_iVoteChoiceCount;
new g_iVoteCount;
new g_szNextMap[32];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_mapvote_enabled", "1");

    register_clcmd("say /rtv", "CmdRtv");
    register_clcmd("say_team /rtv", "CmdRtv");
    register_clcmd("say rtv", "CmdRtv");
    register_concmd("amx_mapvote", "CmdAdminVote", ADMIN_VOTE, "- pokreni glasanje za sledecu mapu");

    register_event("30", "EvMapEnd", "a");

    server_print("[CS:GO Map Vote] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    g_bVoteActive = false;
    g_bEndVote = false;
    g_bChangeScheduled = false;
    g_iVoteCount = 0;
    g_szNextMap[0] = EOS;

    remove_task(TASK_VOTE_TIMEOUT);
    remove_task(TASK_CHANGE_LEVEL);

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bRtvVoted[i] = false;
        g_bVoteCast[i] = false;
        g_iVoteMenu[i] = 0;
    }

    for (new i = 0; i < MAP_COUNT; i++)
        g_iVotes[i] = 0;
}

public plugin_end()
{
    remove_task(TASK_VOTE_TIMEOUT);
    remove_task(TASK_CHANGE_LEVEL);
}

public client_disconnected(id)
{
    g_bRtvVoted[id] = false;
    g_bVoteCast[id] = false;
    g_iVoteMenu[id] = 0;
}

CountHumans()
{
    new count = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i))
            count++;
    }

    return count;
}

public CmdRtv(id)
{
    if (!get_pcvar_num(g_pEnabled))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Glasanje za mapu je iskljuceno.");
        return PLUGIN_HANDLED;
    }

    if (is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (g_bVoteActive)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Glasanje za mapu je vec u toku - izaberi mapu u meniju!");
        return PLUGIN_HANDLED;
    }

    if (g_bEndVote)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Mapa se vec menja.");
        return PLUGIN_HANDLED;
    }

    if (g_bRtvVoted[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vec si glasao za RTV.");
        return PLUGIN_HANDLED;
    }

    g_bRtvVoted[id] = true;

    new humans = CountHumans();
    new needed = (humans * 3 + 4) / 5; // ~60% (min 1)
    if (needed < 1) needed = 1;

    new votes = 0;
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i) && g_bRtvVoted[i])
            votes++;
    }

    if (votes >= needed)
    {
        for (new i = 1; i <= get_maxplayers(); i++)
            g_bRtvVoted[i] = false;

        StartVote(false);
    }
    else
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3RTV: %d/%d^1 glasova za glasanje za sledecu mapu.", votes, needed);
    }

    return PLUGIN_HANDLED;
}

public CmdAdminVote(id, level, cid)
{
    if (!cmd_access(id, level, cid, 1))
        return PLUGIN_HANDLED;

    if (g_bVoteActive)
    {
        console_print(id, "* Glasanje je vec u toku.");
        return PLUGIN_HANDLED;
    }

    StartVote(false);
    console_print(id, "* Pokrenuto glasanje za sledecu mapu.");

    return PLUGIN_HANDLED;
}

public EvMapEnd()
{
    if (!get_pcvar_num(g_pEnabled))
        return;

    if (g_bVoteActive || g_bChangeScheduled)
        return;

    new humans = CountHumans();

    if (humans <= 0)
    {
        // Nema ljudi - nasumicna mapa iz CS:GO poola
        PickRandomMap();
        ScheduleChangeLevel(2.0);
        return;
    }

    g_bEndVote = true;
    StartVote(true);
}

StartVote(bool:endVote)
{
    if (g_bVoteActive || g_bChangeScheduled)
        return;

    g_bVoteActive = true;
    g_bEndVote = endVote;
    g_iVoteCount = 0;

    for (new i = 0; i < MAP_COUNT; i++)
        g_iVotes[i] = 0;

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bVoteCast[i] = false;
        g_iVoteMenu[i] = 0;
    }

    new currentMap[32];
    get_mapname(currentMap, charsmax(currentMap));

    // Nasumicno izaberi do VOTE_CHOICES mapa iz poola (bez trenutne mape)
    new pool[MAP_COUNT], poolCount = 0;
    for (new i = 0; i < MAP_COUNT; i++)
    {
        if (!equali(g_szMaps[i], currentMap))
            pool[poolCount++] = i;
    }
    g_iVoteChoiceCount = min(VOTE_CHOICES, poolCount);
    for (new c = 0; c < g_iVoteChoiceCount; c++)
    {
        new pick = random(poolCount);
        g_iVoteChoices[c] = pool[pick];
        pool[pick] = pool[--poolCount];
    }

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        new menu = CreateVoteMenu(currentMap);
        g_iVoteMenu[i] = menu;

        if (menu)
            menu_display(i, menu);
    }

    remove_task(TASK_VOTE_TIMEOUT);
    set_task(7.0, "TaskVoteTimeout", TASK_VOTE_TIMEOUT);

    if (!endVote)
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3GLASANJE ZA MAPU^1 - izaberite sledecu mapu u meniju (7 s)!");
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3GLASANJE ZA SLEDECU MAPU^1 - izaberite mapu u meniju (7 s)!");
}

CreateVoteMenu(const currentMap[])
{
    new menu = menu_create("\yCS:GO Map Vote^n\wIzaberite sledecu mapu:", "VoteMenuHandler");
    new num[4];
    new added = 0;

    for (new c = 0; c < g_iVoteChoiceCount; c++)
    {
        new idx = g_iVoteChoices[c];
        if (equali(g_szMaps[idx], currentMap))
            continue;

        num_to_str(idx, num, charsmax(num));
        menu_additem(menu, g_szMaps[idx], num);
        added++;
    }

    if (!added)
    {
        // fallback: ponudi sve mape
        for (new i = 0; i < MAP_COUNT; i++)
        {
            if (equali(g_szMaps[i], currentMap))
                continue;
            num_to_str(i, num, charsmax(num));
            menu_additem(menu, g_szMaps[i], num);
        }
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_NEVER);

    return menu;
}

public VoteMenuHandler(id, menu, item)
{
    if (!g_bVoteActive || !is_user_connected(id))
    {
        if (g_iVoteMenu[id] == menu) g_iVoteMenu[id] = 0;
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    if (item < 0)
        return PLUGIN_HANDLED; // ne dozvoljavamo izlaz bez glasa

    if (g_bVoteCast[id])
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[4], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);

    new idx = str_to_num(data);
    if (idx < 0 || idx >= MAP_COUNT)
    {
        menu_destroy(menu);
        if (g_iVoteMenu[id] == menu) g_iVoteMenu[id] = 0;
        return PLUGIN_HANDLED;
    }

    g_bVoteCast[id] = true;
    g_iVotes[idx]++;
    g_iVoteCount++;

    menu_destroy(menu);
    if (g_iVoteMenu[id] == menu) g_iVoteMenu[id] = 0;

    new uname[32];
    get_user_name(id, uname, charsmax(uname));
    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je glasao za ^3%s^1.", uname, g_szMaps[idx]);

    // Ako su svi glasali, zavrsi odmah
    new remaining = 0;
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i) && !g_bVoteCast[i])
            remaining++;
    }

    if (remaining <= 0)
        FinishVote();

    return PLUGIN_HANDLED;
}

public TaskVoteTimeout(taskid)
{
    if (g_bVoteActive)
        FinishVote();
}

FinishVote()
{
    if (!g_bVoteActive)
        return;

    g_bVoteActive = false;
    remove_task(TASK_VOTE_TIMEOUT);

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        if (g_iVoteMenu[i])
        {
            menu_cancel(i);
            menu_destroy(g_iVoteMenu[i]);
            g_iVoteMenu[i] = 0;
        }
    }

    new currentMap[32];
    get_mapname(currentMap, charsmax(currentMap));

    new best = -1, bestVotes = 0, tieCount = 0;

    for (new c = 0; c < g_iVoteChoiceCount; c++)
    {
        new i = g_iVoteChoices[c];
        if (equali(g_szMaps[i], currentMap))
            continue;

        if (g_iVotes[i] > bestVotes)
        {
            bestVotes = g_iVotes[i];
            best = i;
            tieCount = 1;
        }
        else if (g_iVotes[i] == bestVotes && bestVotes > 0)
        {
            tieCount++;

            if (random(tieCount) == 0)
                best = i;
        }
    }

    if (best < 0 || bestVotes <= 0)
    {
        // niko nije glasao - nasumicna mapa
        PickRandomMap();
    }
    else
    {
        copy(g_szNextMap, charsmax(g_szNextMap), g_szMaps[best]);
    }

    set_cvar_string("nextmap", g_szNextMap);
    set_cvar_string("amx_nextmap", g_szNextMap);

    client_print_color(0, print_chat, "^4[CS:GO]^1 Sledeca mapa je ^3%s^1!", g_szNextMap);
    ScheduleChangeLevel(g_bEndVote ? 1.0 : 2.0);
}

PickRandomMap()
{
    new currentMap[32];
    get_mapname(currentMap, charsmax(currentMap));

    new candidates[MAP_COUNT];
    new count = 0;

    for (new i = 0; i < MAP_COUNT; i++)
    {
        if (!equali(g_szMaps[i], currentMap))
            candidates[count++] = i;
    }

    if (count <= 0)
    {
        copy(g_szNextMap, charsmax(g_szNextMap), g_szMaps[random(MAP_COUNT)]);
        return;
    }

    copy(g_szNextMap, charsmax(g_szNextMap), g_szMaps[candidates[random(count)]]);
}

ScheduleChangeLevel(Float:delay)
{
    if (g_bChangeScheduled)
        return;

    g_bChangeScheduled = true;
    set_task(delay, "TaskChangeLevel", TASK_CHANGE_LEVEL);
}

public TaskChangeLevel()
{
    if (!g_szNextMap[0])
        return;

    engine_changelevel(g_szNextMap);
}
