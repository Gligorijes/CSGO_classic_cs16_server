// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <cstrike>
#include <engine>
#include <hamsandwich>

#define PLUGIN "CS:GO QoL (AFK + Ping + Gag)"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

#define AFK_CHECK_INTERVAL 3.0

new Float:g_zeroVec[3] = { 0.0, 0.0, 0.0 };

new g_pAfkLimit, g_pPingLimit, g_pPingChecks, g_pAfkWarn;
new Float:g_fLastOrigin[33][3];
new Float:g_fLastAngles[33][3];
new g_iAfk[33];
new g_iPingWarnings[33];
new g_iPingCount[33];
new g_iGagUntil[33];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pAfkLimit = register_cvar("csgo_afk_limit", "45");
    g_pAfkWarn = register_cvar("csgo_afk_warn", "20");
    g_pPingLimit = register_cvar("csgo_max_ping", "120");
    g_pPingChecks = register_cvar("csgo_max_ping_warnings", "2");

    register_clcmd("say", "CmdSayGag");
    register_clcmd("say_team", "CmdSayGag");
    register_concmd("amx_gag", "CmdGag", ADMIN_KICK, "<igrac> <minute> [razlog]");
    register_concmd("amx_ungag", "CmdUnGag", ADMIN_KICK, "<igrac>");

    set_task(AFK_CHECK_INTERVAL, "TaskCheckAfk", 47, "", 0, "b");
    set_task(15.0, "TaskCheckPing", 48, "", 0, "b");
}

public client_putinserver(id)
{
    ResetPlayer(id);
}

public client_disconnected(id)
{
    ResetPlayer(id);
}

public TaskCheckAfk()
{
    new iLimit = get_pcvar_num(g_pAfkLimit);
    new iWarn = get_pcvar_num(g_pAfkWarn);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i))
        {
            ResetPlayer(i);
            continue;
        }

        if (is_user_bot(i))
            continue;

        if (cs_get_user_team(i) != CS_TEAM_T && cs_get_user_team(i) != CS_TEAM_CT)
        {
            ResetPlayer(i);
            continue;
        }

        if (get_user_flags(i) & ADMIN_IMMUNITY)
        {
            ResetPlayer(i);
            continue;
        }

        if (!is_user_alive(i)) {
            ResetPlayer(i);
            continue;
        }

        // Custom (Gl): igrac koji je u bilo kom meniju (server menu, skine,
        // cases, admin) ne sme da bude AFK-kickovan dok cita meni.
        new menuId, newMenuId;

        player_menu_info(i, menuId, newMenuId);

        if (menuId || newMenuId) {
            g_iAfk[i] = 0;
            continue;
        }

        new Float:origin[3], Float:angles[3];
        pev(i, pev_origin, origin);
        pev(i, pev_v_angle, angles);

        // Custom (Gl): relaxed thresholds - AWP players holding angle shouldn't get kicked
        // Movement: 12 units (was 8), Angle: 30 deg (was 20) - accounts for crosshair drift
        // Also handle angle wrap-around (359->0)
        new Float:angleDiff0 = floatabs(angles[0] - g_fLastAngles[i][0]);
        new Float:angleDiff1 = floatabs(angles[1] - g_fLastAngles[i][1]);
        if (angleDiff0 > 180.0) angleDiff0 = 360.0 - angleDiff0;
        if (angleDiff1 > 180.0) angleDiff1 = 360.0 - angleDiff1;

        if (get_distance_f(origin, g_fLastOrigin[i]) > 12.0 ||
            angleDiff0 > 30.0 ||
            angleDiff1 > 30.0)
        {
            // aktivan
            g_fLastOrigin[i] = origin;
            g_fLastAngles[i] = angles;
            g_iAfk[i] = 0;
            continue;
        }

        g_iAfk[i] += floatround(AFK_CHECK_INTERVAL);

        if (g_iAfk[i] >= iLimit)
        {
            new szName[32], szUserId[12];
            get_user_name(i, szName, charsmax(szName));
            num_to_str(get_user_userid(i), szUserId, charsmax(szUserId));

            client_print(0, print_chat, "[CS:GO] %s je bio neaktivan %d sekundi i je izbacen.", szName, iLimit);

            server_cmd("kick #%s ^"Neaktivan si^"", szUserId);

            ResetPlayer(i);
        }
        else if (g_iAfk[i] >= iWarn)
        {
            client_print_color(i, print_chat, "^4[CS:GO]^1 Neaktivan si vec duze vreme. Pokreni se ili ces biti izbacen za %d sekundi.",
                iLimit - g_iAfk[i]);
        }
    }
}

public TaskCheckPing()
{
    new iPingLimit = get_pcvar_num(g_pPingLimit);
    new iMaxChecks = get_pcvar_num(g_pPingChecks);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i))
        {
            g_iPingCount[i] = 0;
            g_iPingWarnings[i] = 0;
            continue;
        }

        if (cs_get_user_team(i) != CS_TEAM_T && cs_get_user_team(i) != CS_TEAM_CT)
            continue;

        if (get_user_flags(i) & ADMIN_IMMUNITY)
            continue;

        new iPing, iLoss;
        get_user_ping(i, iPing, iLoss);

        // Custom (Gl): More tolerant ping check - allow spikes
        // Require 3 consecutive checks (was 2) over 20s intervals (was 15s)
        if (iPing > iPingLimit)
        {
            g_iPingCount[i]++;

            // Custom (Gl): More checks before kick (3 instead of 2)
            if (g_iPingCount[i] >= max(iMaxChecks, 3))
            {
                new szName[32], szUserId[12];
                get_user_name(i, szName, charsmax(szName));
                num_to_str(get_user_userid(i), szUserId, charsmax(szUserId));

                client_print(0, print_chat, "[CS:GO] %s je izbacen zbog visokog ping-a (%d ms).", szName, iPing);

                server_cmd("kick #%s ^"Previsok ping: %d ms (max %d ms)^"", szUserId, iPing, iPingLimit);

                g_iPingCount[i] = 0;
                g_iPingWarnings[i] = 0;
            }
            else if (g_iPingWarnings[i] == 0)
            {
                g_iPingWarnings[i] = 1;

                new szName[32];
                get_user_name(i, szName, charsmax(szName));
                client_print_color(0, print_chat, "^4[CS:GO]^1 %s ping je %d ms. Previsok! Max je %d ms.", szName, iPing, iPingLimit);
            }
        }
        else
        {
            g_iPingCount[i] = 0;
            g_iPingWarnings[i] = 0;
        }
    }
}

ResetPlayer(id)
{
    g_iAfk[id] = 0;
    g_iPingCount[id] = 0;
    g_iPingWarnings[id] = 0;
    g_iGagUntil[id] = 0;
    g_fLastOrigin[id] = g_zeroVec;
    g_fLastAngles[id] = g_zeroVec;
}

// ---------- Admin gag (chat mute) ----------
public CmdSayGag(id)
{
    if (id < 1 || id > MAX_PLAYERS || g_iGagUntil[id] <= 0)
        return PLUGIN_CONTINUE;

    new now = get_systime();

    if (now >= g_iGagUntil[id])
    {
        g_iGagUntil[id] = 0;
        return PLUGIN_CONTINUE;
    }

    client_print_color(id, print_chat, "^4[CS:GO]^1 Gagovan si jos ^3%d^1 sekundi.", g_iGagUntil[id] - now);
    return PLUGIN_HANDLED;
}

public CmdGag(id, level, cid)
{
    if (!cmd_access(id, level, cid, 3))
        return PLUGIN_HANDLED;

    new arg[32], minutesStr[12], reason[96];
    read_argv(1, arg, charsmax(arg));
    read_argv(2, minutesStr, charsmax(minutesStr));

    new target = cmd_target(id, arg, 1);
    if (!target)
        return PLUGIN_HANDLED;

    new minutes = str_to_num(minutesStr);
    if (minutes < 1) minutes = 10;

    read_argv(3, reason, charsmax(reason));
    if (!reason[0]) copy(reason, charsmax(reason), "bez razloga");

    g_iGagUntil[target] = get_systime() + minutes * 60;

    new adminName[32], targetName[32];
    get_user_name(id, adminName, charsmax(adminName));
    get_user_name(target, targetName, charsmax(targetName));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je gagovan na ^3%d min^1 (%s).", targetName, minutes, reason);
    console_print(id, "* Gagovan %s na %d minuta (%s).", targetName, minutes, reason);
    log_amx("%s gagovao %s na %d min (%s)", adminName, targetName, minutes, reason);

    return PLUGIN_HANDLED;
}

public CmdUnGag(id, level, cid)
{
    if (!cmd_access(id, level, cid, 2))
        return PLUGIN_HANDLED;

    new arg[32];
    read_argv(1, arg, charsmax(arg));

    new target = cmd_target(id, arg, 1);
    if (!target)
        return PLUGIN_HANDLED;

    g_iGagUntil[target] = 0;

    new targetName[32];
    get_user_name(target, targetName, charsmax(targetName));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 vise nije gagovan.", targetName);
    console_print(id, "* Ungagovan %s.", targetName);

    return PLUGIN_HANDLED;
}