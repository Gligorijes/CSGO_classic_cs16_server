// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// CS:GO MVP Rewards - MVP runde (realan igrac sa najvise fragova u rundi)
// dobija 1 CS:GO Weapon Case na kraju runde. Isti kriterijum kao MVP muzika:
// botovi/HLTV nikad ne dobijaju, TK se ne racuna.
// ===========================================================================

#include <amxmodx>
#include <cstrike>
#include <csgomod>

#define PLUGIN  "CS:GO MVP Rewards"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

new g_iRoundKills[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    register_cvar("csgo_mvp_round_case", "1");

    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");
    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEnd", 2, "0=World triggered", "1=Round_End");
}

public client_disconnected(id)
{
    if (id >= 1 && id <= MAX_PLAYERS)
        g_iRoundKills[id] = 0;
}

public EvRoundStart()
{
    for (new i = 0; i <= MAX_PLAYERS; i++)
        g_iRoundKills[i] = 0;
}

public EvDeathMsg()
{
    new killer = read_data(1);
    new victim = read_data(2);

    if (killer < 1 || killer > MAX_PLAYERS || killer == victim)
        return;

    if (!is_user_connected(killer) || is_user_bot(killer) || is_user_hltv(killer))
        return;

    if (victim >= 1 && victim <= MAX_PLAYERS && is_user_connected(victim) && get_user_team(killer) == get_user_team(victim))
        return;

    g_iRoundKills[killer]++;
}

public EvRoundEnd()
{
    if (!get_cvar_num("csgo_mvp_round_case"))
        return;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return;

    new mvp = 0, mvpKills = 0;

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (g_iRoundKills[i] > mvpKills)
        {
            mvp = i;
            mvpKills = g_iRoundKills[i];
        }
    }

    if (!mvp || mvpKills <= 0)
        return;

    if (!csgo_can_reward(mvp))
        return;

    csgo_give_case(mvp, 0, 1);

    new name[32];
    get_user_name(mvp, name, charsmax(name));

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_hltv(i))
            client_print_color(i, print_chat, "^4[CS:GO]^1 MVP runde: ^3%s^1 (%d kill%s) - nagrada ^3+1 kutija^1!", name, mvpKills, mvpKills == 1 ? "" : "a");
    }
}
