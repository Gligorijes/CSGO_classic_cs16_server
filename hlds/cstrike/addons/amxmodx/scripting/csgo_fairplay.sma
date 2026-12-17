// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Fair Play / Anti-Toxicity
//   - /mute <igrac> + /mute meni (licni chat mute, pamti se preko nVault-a)
//   - amx_gag / amx_ungag + admin /kazni <igrac> meni (gag, slay, kick, ban)
//   - istorija kazni u MySQL tabeli csgo_punishments
//   - chat spam filter (rate limit, ponavljanje, caps)
//   - team damage / team kill detekcija (slay + kick)
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <cstrike>
#include <fakemeta>
#include <hamsandwich>
#include <fun>
#include <nvault>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN  "CS:GO Fair Play"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_SQL_INIT 8620
#define TASK_UNMUTE_REFRESH 8621

new g_pEnabled;
new g_pSpamFilter;
new g_pTeamDamage;

new g_iGagUntil[MAX_PLAYERS + 1];

// Personal mute (per receiver): list "|STEAM_x:y:z|..."
new g_szMuted[MAX_PLAYERS + 1][512];
new bool:g_bMuteLoaded[MAX_PLAYERS + 1];
new g_vaultMutes;
new g_iMuteMenu[MAX_PLAYERS + 1];

// Spam filter
new Float:g_fLastSay[MAX_PLAYERS + 1];
new g_szLastMsg[MAX_PLAYERS + 1][192];
new g_iFloodCount[MAX_PLAYERS + 1];

// Punish menu
new g_iPunishTarget[MAX_PLAYERS + 1];
new g_iPunishTargetUid[MAX_PLAYERS + 1];
new g_iPunishMenu[MAX_PLAYERS + 1];

// Team damage / TK
new Float:g_fTeamDamage[MAX_PLAYERS + 1];
new g_iTkCount[MAX_PLAYERS + 1];

new bool:g_bPunishTableReady;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_fairplay_enabled", "1");
    g_pSpamFilter = register_cvar("csgo_fairplay_spamfilter", "1");
    g_pTeamDamage = register_cvar("csgo_fairplay_teamdamage", "1");

    g_vaultMutes = nvault_open("csgo_mutes");

    register_clcmd("say", "CmdSayFilter");
    register_clcmd("say_team", "CmdSayFilter");

    register_clcmd("say /mute", "CmdMute", 0, "- mute/unmute igraca (chat)");
    register_clcmd("say_team /mute", "CmdMute");
    register_clcmd("say /nemute", "CmdMute");

    register_clcmd("say /kazni", "CmdSayPunish");
    register_clcmd("say_team /kazni", "CmdSayPunish");
    register_clcmd("amx_punish", "CmdPunishConsole", ADMIN_KICK, "<igrac>");

    register_concmd("amx_gag", "CmdGag", ADMIN_KICK, "<igrac> <minute> [razlog]");
    register_concmd("amx_ungag", "CmdUnGag", ADMIN_KICK, "<igrac>");
    register_concmd("csgo_web_punish", "CmdWebPunish", ADMIN_KICK, "<#userid|ime> <akcija> <minute> <admin> [razlog]");

    register_message(get_user_msgid("SayText"), "HookSayText");
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);

    server_print("[CS:GO Fair Play] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_iGagUntil[i] = 0;
        g_fTeamDamage[i] = 0.0;
        g_iTkCount[i] = 0;
        g_iFloodCount[i] = 0;
        g_fLastSay[i] = 0.0;
        g_szLastMsg[i][0] = EOS;
    }

    remove_task(TASK_SQL_INIT);
    set_task(0.8, "SqlInitPunish", TASK_SQL_INIT);
}

public plugin_end()
{
    if (g_vaultMutes != INVALID_HANDLE)
        nvault_close(g_vaultMutes);
}

public client_putinserver(id)
{
    g_iGagUntil[id] = 0;
    g_fTeamDamage[id] = 0.0;
    g_iTkCount[id] = 0;
    g_iFloodCount[id] = 0;
    g_fLastSay[id] = 0.0;
    g_szLastMsg[id][0] = EOS;
    g_iPunishTarget[id] = 0;
    g_iPunishTargetUid[id] = 0;
    g_iMuteMenu[id] = 0;
    g_iPunishMenu[id] = 0;

    g_szMuted[id][0] = EOS;
    g_bMuteLoaded[id] = false;

    if (!is_user_bot(id) && !is_user_hltv(id))
    {
        LoadMutes(id);
        set_task(2.0, "TaskLoadMutesRetry", id + TASK_UNMUTE_REFRESH);
    }
}

public client_authorized(id)
{
    if (!is_user_bot(id) && !is_user_hltv(id) && !g_bMuteLoaded[id])
        LoadMutes(id);
}

public TaskLoadMutesRetry(taskid)
{
    new id = taskid - TASK_UNMUTE_REFRESH;

    if (is_user_connected(id) && !g_bMuteLoaded[id])
        LoadMutes(id);
}

public client_disconnected(id)
{
    SaveMutes(id);

    if (g_iMuteMenu[id])
    {
        menu_destroy(g_iMuteMenu[id]);
        g_iMuteMenu[id] = 0;
    }

    if (g_iPunishMenu[id])
    {
        menu_destroy(g_iPunishMenu[id]);
        g_iPunishMenu[id] = 0;
    }

    g_iGagUntil[id] = 0;
    g_fTeamDamage[id] = 0.0;
    g_iTkCount[id] = 0;
    g_iFloodCount[id] = 0;
    g_szLastMsg[id][0] = EOS;
    g_iPunishTarget[id] = 0;
    g_szMuted[id][0] = EOS;
    g_bMuteLoaded[id] = false;
}

// ---------- nVault mute persistence ----------
GetMuteKey(id, key[], len)
{
    new auth[35];
    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
    {
        key[0] = EOS;
        return;
    }

    formatex(key, len, "a_%s", auth);
}

LoadMutes(id)
{
    if (g_vaultMutes == INVALID_HANDLE)
        return;

    new key[48];

    GetMuteKey(id, key, charsmax(key));

    if (!key[0])
        return;

    if (nvault_get(g_vaultMutes, key, g_szMuted[id], charsmax(g_szMuted[])))
        g_bMuteLoaded[id] = true;
    else
    {
        g_szMuted[id][0] = EOS;
        g_bMuteLoaded[id] = true;
    }
}

SaveMutes(id)
{
    if (g_vaultMutes == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id) || !g_bMuteLoaded[id])
        return;

    new key[48];

    GetMuteKey(id, key, charsmax(key));
    nvault_set(g_vaultMutes, key, g_szMuted[id]);
}

IsMutedBy(receiver, sender)
{
    if (!g_szMuted[receiver][0])
        return false;

    new auth[35], token[48];
    get_user_authid(sender, auth, charsmax(auth));

    if (!auth[0])
        return false;

    formatex(token, charsmax(token), "|%s|", auth);

    return (contain(g_szMuted[receiver], token) != -1);
}

ToggleMute(receiver, target)
{
    new auth[35], token[48];
    get_user_authid(target, auth, charsmax(auth));

    if (!auth[0])
        return -1;

    formatex(token, charsmax(token), "|%s|", auth);

    if (contain(g_szMuted[receiver], token) != -1)
    {
        replace_string(g_szMuted[receiver], charsmax(g_szMuted[]), token, "", true);
        SaveMutes(receiver);
        return 0;
    }

    if (strlen(g_szMuted[receiver]) + strlen(token) >= charsmax(g_szMuted[]))
        return -1;

    add(g_szMuted[receiver], charsmax(g_szMuted[]), token);
    SaveMutes(receiver);
    return 1;
}

// ---------- Personal /mute ----------
public CmdMute(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (!g_bMuteLoaded[id])
        LoadMutes(id);

    new args[64];
    read_args(args, charsmax(args));
    remove_quotes(args);
    trim(args);

    // Ako je pozvan /mute bez argumenata -> meni
    new cmd[16], rest[48];
    parse(args, cmd, charsmax(cmd), rest, charsmax(rest));
    trim(rest);

    // read_args kod "say /mute" vraca "/mute" (bez arg) ili "/mute ime"
    // Ako je arg prazan ili je sam "/mute"/"/nemute", otvori meni.
    if (!rest[0] || equal(rest, "/mute") || equal(rest, "/nemute"))
    {
        ShowMuteMenu(id);
        return PLUGIN_HANDLED;
    }

    // Nadji igraca po delu imena
    new target = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || i == id || is_user_bot(i) || is_user_hltv(i))
            continue;

        new name[32];
        get_user_name(i, name, charsmax(name));

        if (containi(name, rest) != -1)
        {
            target = i;
            break;
        }
    }

    if (!target)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Igrac ^3%s^1 nije nadjen. Koristi /mute za meni.", rest);
        return PLUGIN_HANDLED;
    }

    new res = ToggleMute(id, target);
    new tname[32];
    get_user_name(target, tname, charsmax(tname));

    if (res == 1)
        client_print_color(id, print_chat, "^4[CS:GO]^1 Sada ignorises chat igraca ^3%s^1.", tname);
    else if (res == 0)
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vise ne ignorises chat igraca ^3%s^1.", tname);
    else
        client_print_color(id, print_chat, "^4[CS:GO]^1 Ne mozes vise mute-ovati igraca (lista puna).");

    return PLUGIN_HANDLED;
}

ShowMuteMenu(id)
{
    if (g_iMuteMenu[id])
    {
        menu_destroy(g_iMuteMenu[id]);
        g_iMuteMenu[id] = 0;
    }

    new menu = menu_create("\yMute \d(chat) \w- izaberi igraca:", "MuteMenuHandler");
    new text[96], num[4], name[32];
    new added = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || i == id || is_user_bot(i) || is_user_hltv(i))
            continue;

        get_user_name(i, name, charsmax(name));

        formatex(text, charsmax(text), "%s%s \y[%s]", IsMutedBy(id, i) ? "\r" : "\w", name, IsMutedBy(id, i) ? "MUTED" : "cujes");
        num_to_str(i, num, charsmax(num));
        menu_additem(menu, text, num);
        added++;
    }

    if (!added)
    {
        menu_destroy(menu);
        client_print_color(id, print_chat, "^4[CS:GO]^1 Nema drugih igraca za mute.");
        return;
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
    g_iMuteMenu[id] = menu;
    menu_display(id, menu);
}

public MuteMenuHandler(id, menu, item)
{
    if (g_iMuteMenu[id] == menu)
        g_iMuteMenu[id] = 0;

    if (item == MENU_EXIT || !is_user_connected(id))
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[8], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new target = str_to_num(data);

    if (!is_user_connected(target) || target == id)
    {
        ShowMuteMenu(id);
        return PLUGIN_HANDLED;
    }

    new res = ToggleMute(id, target);
    new tname[32];
    get_user_name(target, tname, charsmax(tname));

    if (res == 1)
        client_print_color(id, print_chat, "^4[CS:GO]^1 Sada ignorises chat igraca ^3%s^1.", tname);
    else if (res == 0)
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vise ne ignorises chat igraca ^3%s^1.", tname);

    ShowMuteMenu(id);

    return PLUGIN_HANDLED;
}

public HookSayText(msgId, msgDest, msgEnt)
{
    new receiver = msgEnt;

    if (receiver < 1 || receiver > MAX_PLAYERS)
        return PLUGIN_CONTINUE;

    new sender = get_msg_arg_int(1);

    if (sender < 1 || sender > MAX_PLAYERS || sender == receiver)
        return PLUGIN_CONTINUE;

    if (IsMutedBy(receiver, sender))
        return PLUGIN_HANDLED;

    return PLUGIN_CONTINUE;
}

// ---------- Gag / spam / say filter ----------
public CmdSayFilter(id)
{
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id))
        return PLUGIN_CONTINUE;

    new now = get_systime();

    // Gag
    if (g_iGagUntil[id] > 0)
    {
        if (now >= g_iGagUntil[id])
        {
            g_iGagUntil[id] = 0;
        }
        else
        {
            client_print_color(id, print_chat, "^4[CS:GO]^1 Gagovan si jos ^3%d^1 sekundi.", g_iGagUntil[id] - now);
            return PLUGIN_HANDLED;
        }
    }

    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pSpamFilter))
        return PLUGIN_CONTINUE;

    if (get_user_flags(id) & ADMIN_IMMUNITY)
        return PLUGIN_CONTINUE;

    new args[192];
    read_args(args, charsmax(args));
    remove_quotes(args);
    trim(args);

    if (!args[0])
        return PLUGIN_CONTINUE;

    // Komande (/mix, /ready...) ne podlezu spam filteru
    if (args[0] == '/' || args[0] == '!')
        return PLUGIN_CONTINUE;

    new Float:gt = get_gametime();

    // Rate limit 0.7s
    if (gt - g_fLastSay[id] < 0.7)
    {
        if (gt - g_fLastSay[id] < 0.25)
        {
            client_print_color(id, print_chat, "^4[CS:GO]^1 Polako sa chatom (spam).");
            return PLUGIN_HANDLED;
        }
    }

    // Ponavljanje iste poruke
    if (equali(args, g_szLastMsg[id]) && gt - g_fLastSay[id] < 3.0)
    {
        g_iFloodCount[id]++;

        if (g_iFloodCount[id] >= 2)
        {
            client_print_color(id, print_chat, "^4[CS:GO]^1 Ne ponavljaj istu poruku (spam).");
            return PLUGIN_HANDLED;
        }
    }
    else
    {
        g_iFloodCount[id] = 0;
    }

    // Preterani CAPS
    new len = strlen(args), caps = 0;

    for (new i = 0; i < len; i++)
    {
        if (args[i] >= 'A' && args[i] <= 'Z')
            caps++;
    }

    if (len >= 12 && caps * 100 / len > 75)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Ne pisi sve velikim slovima (CAPS).");
        return PLUGIN_HANDLED;
    }

    g_fLastSay[id] = gt;
    copy(g_szLastMsg[id], charsmax(g_szLastMsg[]), args);

    return PLUGIN_CONTINUE;
}

// ---------- Punishment SQL table ----------
stock bool:DbExec(const sql[], const context[], bool:logError = true)
{
    new Handle:conn = csgo_db_connection();

    if (conn == Empty_Handle)
        return false;

    new Handle:q = SQL_PrepareQuery(conn, sql);

    if (q == Empty_Handle)
    {
        if (logError) log_to_file("csgo-error.log", "[FairPlay] %s: prepare failed", context);
        return false;
    }

    if (!SQL_Execute(q))
    {
        if (logError)
        {
            new err[256];
            SQL_QueryError(q, err, charsmax(err));
            log_to_file("csgo-error.log", "[FairPlay] %s: %s", context, err);
        }
        SQL_FreeHandle(q);
        return false;
    }

    SQL_FreeHandle(q);
    return true;
}

public SqlInitPunish()
{
    if (csgo_db_connection() == Empty_Handle)
    {
        set_task(2.0, "SqlInitPunish", TASK_SQL_INIT);
        return;
    }

    g_bPunishTableReady = DbExec("CREATE TABLE IF NOT EXISTS `csgo_punishments` (`id` INT NOT NULL AUTO_INCREMENT, `admin_name` VARCHAR(64) NOT NULL DEFAULT '', `admin_steamid` VARCHAR(35) NOT NULL DEFAULT '', `target_name` VARCHAR(64) NOT NULL DEFAULT '', `target_steamid` VARCHAR(35) NOT NULL DEFAULT '', `action` VARCHAR(32) NOT NULL DEFAULT '', `reason` VARCHAR(128) NOT NULL DEFAULT '', `minutes` INT NOT NULL DEFAULT 0, `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `target_steamid` (`target_steamid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", "csgo_punishments create");
}

LogPunishment(adminId, targetId, const action[], const reason[], minutes = 0)
{
    new adminName[64], adminAuth[35];

    if (adminId >= 1 && adminId <= MAX_PLAYERS && is_user_connected(adminId))
    {
        get_user_name(adminId, adminName, charsmax(adminName));
        get_user_authid(adminId, adminAuth, charsmax(adminAuth));
    }
    else
    {
        copy(adminName, charsmax(adminName), "SERVER");
        copy(adminAuth, charsmax(adminAuth), "CONSOLE");
    }

    LogPunishmentBy(adminName, adminAuth, targetId, action, reason, minutes);
}

LogPunishmentBy(const adminName[], const adminAuth[], targetId, const action[], const reason[], minutes = 0)
{
    if (!g_bPunishTableReady)
        return;

    new targetName[64], targetAuth[35];

    if (targetId >= 1 && targetId <= MAX_PLAYERS && is_user_connected(targetId))
    {
        get_user_name(targetId, targetName, charsmax(targetName));
        get_user_authid(targetId, targetAuth, charsmax(targetAuth));
    }
    else
    {
        copy(targetName, charsmax(targetName), "unknown");
        copy(targetAuth, charsmax(targetAuth), "unknown");
    }

    new sAdmin[128], sAdminAuth[64], sTarget[128], sTargetAuth[64], sAction[64], sReason[256];
    mysql_escape_string(adminName, sAdmin, charsmax(sAdmin));
    mysql_escape_string(adminAuth, sAdminAuth, charsmax(sAdminAuth));
    mysql_escape_string(targetName, sTarget, charsmax(sTarget));
    mysql_escape_string(targetAuth, sTargetAuth, charsmax(sTargetAuth));
    mysql_escape_string(action, sAction, charsmax(sAction));
    mysql_escape_string(reason, sReason, charsmax(sReason));

    new query[768];
    formatex(query, charsmax(query), "INSERT INTO `csgo_punishments` (`admin_name`, `admin_steamid`, `target_name`, `target_steamid`, `action`, `reason`, `minutes`, `created`) VALUES (^"%s^", ^"%s^", ^"%s^", ^"%s^", ^"%s^", ^"%s^", '%d', '%d');", sAdmin, sAdminAuth, sTarget, sTargetAuth, sAction, sReason, minutes, get_systime());

    DbExec(query, "punishment log");
}

// ---------- Gag commands ----------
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

    ApplyGag(id, target, minutes, reason);

    return PLUGIN_HANDLED;
}

ApplyGag(adminId, target, minutes, const reason[])
{
    g_iGagUntil[target] = get_systime() + minutes * 60;

    new targetName[32];
    get_user_name(target, targetName, charsmax(targetName));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je gagovan na ^3%d min^1 (%s).", targetName, minutes, reason);
    LogPunishment(adminId, target, "gag", reason, minutes);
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

    return PLUGIN_HANDLED;
}

// ---------- Team damage / TK ----------
public FwdTakeDamage(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (!get_pcvar_num(g_pTeamDamage) || !get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    if (damage <= 0.0 || attacker < 1 || attacker > MAX_PLAYERS || victim < 1 || victim > MAX_PLAYERS || attacker == victim)
        return HAM_IGNORED;

    if (!is_user_connected(attacker) || !is_user_alive(attacker) || is_user_bot(attacker) || is_user_hltv(attacker))
        return HAM_IGNORED;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return HAM_IGNORED;

    new CsTeams:aTeam = cs_get_user_team(attacker);
    new CsTeams:vTeam = cs_get_user_team(victim);

    if (aTeam != vTeam || (aTeam != CS_TEAM_T && aTeam != CS_TEAM_CT))
        return HAM_IGNORED;

    if (get_user_flags(attacker) & ADMIN_IMMUNITY)
        return HAM_IGNORED;

    g_fTeamDamage[attacker] += damage;

    if (g_fTeamDamage[attacker] >= 200.0)
    {
        new name[32];
        get_user_name(attacker, name, charsmax(name));
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je napravio previse stete saigracima - slay!", name);
        LogPunishment(0, attacker, "teamdamage", "previse stete saigracima", 0);
        g_fTeamDamage[attacker] = 0.0;
        user_kill(attacker, 1);
    }

    return HAM_IGNORED;
}

public EvDeathMsg()
{
    if (!get_pcvar_num(g_pTeamDamage) || !get_pcvar_num(g_pEnabled))
        return PLUGIN_CONTINUE;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return PLUGIN_CONTINUE;

    new killer = read_data(1);
    new victim = read_data(2);

    if (killer < 1 || killer > MAX_PLAYERS || victim < 1 || victim > MAX_PLAYERS || killer == victim)
        return PLUGIN_CONTINUE;

    if (!is_user_connected(killer) || is_user_bot(killer) || is_user_hltv(killer))
        return PLUGIN_CONTINUE;

    new CsTeams:kTeam = cs_get_user_team(killer);
    new CsTeams:vTeam = cs_get_user_team(victim);

    if (kTeam != vTeam || (kTeam != CS_TEAM_T && kTeam != CS_TEAM_CT))
        return PLUGIN_CONTINUE;

    if (get_user_flags(killer) & ADMIN_IMMUNITY)
        return PLUGIN_CONTINUE;

    g_iTkCount[killer]++;

    new name[32], uid = get_user_userid(killer);
    get_user_name(killer, name, charsmax(name));

    if (g_iTkCount[killer] == 1)
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je ubio saigraca (teamkill) - slay! Sledeci put kick.", name);
        LogPunishment(0, killer, "teamkill", "ubio saigraca", 0);
        user_kill(killer, 1);
    }
    else
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je ponovo ubio saigraca - kick!", name);
        LogPunishment(0, killer, "teamkill_kick", "ponovljen teamkill", 0);
        server_cmd("kick #%d ^"Ponovljeno ubijanje saigraca^"", uid);
        g_iTkCount[killer] = 0;
    }

    return PLUGIN_CONTINUE;
}

// ---------- Admin punishment menu ----------
FindTargetByName(const pattern[])
{
    new best = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        new name[32];
        get_user_name(i, name, charsmax(name));

        if (equali(name, pattern))
            return i;

        if (containi(name, pattern) != -1 && !best)
            best = i;
    }

    return best;
}

public CmdSayPunish(id)
{
    if (!(get_user_flags(id) & ADMIN_KICK))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas pristup ovoj komandi.");
        return PLUGIN_HANDLED;
    }

    new args[64], targetName[32];
    read_args(args, charsmax(args));
    remove_quotes(args);
    trim(args);

    // "/kazni ime"
    if (args[0] == '/')
    {
        strtok(args, targetName, charsmax(targetName), args, charsmax(args), ' ', 0);
        trim(args);
    }

    if (!args[0])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Koristi: ^3/kazni <igrac>");
        return PLUGIN_HANDLED;
    }

    new target = FindTargetByName(args);

    if (!target)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Igrac ^3%s^1 nije nadjen.", args);
        return PLUGIN_HANDLED;
    }

    ShowPunishMenu(id, target);

    return PLUGIN_HANDLED;
}

public CmdPunishConsole(id, level, cid)
{
    if (!cmd_access(id, level, cid, 2))
        return PLUGIN_HANDLED;

    new arg[32];
    read_argv(1, arg, charsmax(arg));

    new target = cmd_target(id, arg, 1);

    if (!target)
        return PLUGIN_HANDLED;

    client_print_color(id, print_chat, "^4[CS:GO]^1 Koristi in-game ^3/kazni %s^1 za meni kazni.", arg);

    return PLUGIN_HANDLED;
}

ResolveWebTarget(const arg[])
{
    if (!arg[0])
        return 0;

    if (arg[0] == '#')
    {
        new uid = str_to_num(arg[1]);

        for (new i = 1; i <= get_maxplayers(); i++)
        {
            if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
                continue;

            if (get_user_userid(i) == uid)
                return i;
        }

        return 0;
    }

    new partial = 0, name[32];

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        get_user_name(i, name, charsmax(name));

        if (equali(name, arg))
            return i;

        if (containi(name, arg) != -1 && !partial)
            partial = i;
    }

    return partial;
}

public CmdWebPunish(id, level, cid)
{
    if (!cmd_access(id, level, cid, 5))
        return PLUGIN_HANDLED;

    new targetArg[48], action[24], minutesStr[12], adminName[64], reason[128];
    read_argv(1, targetArg, charsmax(targetArg));
    read_argv(2, action, charsmax(action));
    read_argv(3, minutesStr, charsmax(minutesStr));
    read_argv(4, adminName, charsmax(adminName));
    read_argv(5, reason, charsmax(reason));

    remove_quotes(targetArg);
    remove_quotes(action);
    remove_quotes(minutesStr);
    remove_quotes(adminName);
    remove_quotes(reason);
    trim(targetArg);
    trim(action);
    trim(adminName);
    trim(reason);

    if (!adminName[0])
        copy(adminName, charsmax(adminName), "WEB");

    replace_all(adminName, charsmax(adminName), ";", "");
    replace_all(reason, charsmax(reason), ";", ",");

    if (!reason[0])
        copy(reason, charsmax(reason), "web admin");

    new target = ResolveWebTarget(targetArg);

    if (!target)
    {
        console_print(id, "[CS:GO Web] Igrac '%s' nije nadjen.", targetArg);
        return PLUGIN_HANDLED;
    }

    new targetName[32], minutes = str_to_num(minutesStr);
    get_user_name(target, targetName, charsmax(targetName));

    if (equali(action, "gag") || equali(action, "mute"))
    {
        if (minutes < 1)
            minutes = 10;

        g_iGagUntil[target] = get_systime() + minutes * 60;

        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je gagovan na ^3%d min^1 (%s).", targetName, minutes, reason);
        LogPunishmentBy(adminName, "WEB", target, "gag", reason, minutes);
        console_print(id, "[CS:GO Web] Gag %s (%d min) - OK.", targetName, minutes);
    }
    else if (equali(action, "ungag"))
    {
        g_iGagUntil[target] = 0;
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 vise nije gagovan.", targetName);
        LogPunishmentBy(adminName, "WEB", target, "ungag", reason, 0);
        console_print(id, "[CS:GO Web] Ungag %s - OK.", targetName);
    }
    else if (equali(action, "slay"))
    {
        user_kill(target, 1);
        client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je slay-ovao igraca ^3%s^1 (web).", adminName, targetName);
        LogPunishmentBy(adminName, "WEB", target, "slay", reason, 0);
        console_print(id, "[CS:GO Web] Slay %s - OK.", targetName);
    }
    else if (equali(action, "kick"))
    {
        new uid = get_user_userid(target);
        client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je kick-ovao igraca ^3%s^1 (web).", adminName, targetName);
        LogPunishmentBy(adminName, "WEB", target, "kick", reason, 0);
        server_cmd("kick #%d ^"Admin odluka (web)^"", uid);
        console_print(id, "[CS:GO Web] Kick %s - OK.", targetName);
    }
    else if (equali(action, "ban"))
    {
        if (minutes < 0)
            minutes = 0;

        new uid = get_user_userid(target);
        new auth[35];
        get_user_authid(target, auth, charsmax(auth));

        LogPunishmentBy(adminName, "WEB", target, minutes > 0 ? "ban_temp" : "ban_permanent", reason, minutes);

        if (auth[0] && !equal(auth, "STEAM_ID_PENDING") && !equal(auth, "BOT"))
            server_cmd("banid ^"%d^" ^"%s^";wait;writeid", minutes, auth);
        else
            server_cmd("banid ^"%d^" #%d;wait;writeid", minutes, uid);

        client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je banovao igraca ^3%s^1 (%s) (web).", adminName, targetName, minutes > 0 ? "temp ban" : "trajno");
        server_cmd("kick #%d ^"Banovani ste (web)^"", uid);
        console_print(id, "[CS:GO Web] Ban %s (%d min) - OK.", targetName, minutes);
    }
    else
    {
        console_print(id, "[CS:GO Web] Nepoznata akcija: %s", action);
    }

    return PLUGIN_HANDLED;
}

ShowPunishMenu(admin, target)
{
    if (g_iPunishMenu[admin])
    {
        menu_destroy(g_iPunishMenu[admin]);
        g_iPunishMenu[admin] = 0;
    }

    g_iPunishTarget[admin] = target;
    g_iPunishTargetUid[admin] = get_user_userid(target);

    new name[32], title[96];
    get_user_name(target, name, charsmax(name));
    formatex(title, charsmax(title), "\yKazni igraca: \w%s", name);

    new menu = menu_create(title, "PunishMenuHandler");

    menu_additem(menu, "\wGag \y10 minuta", "0");
    menu_additem(menu, "\wGag \y60 minuta", "1");
    menu_additem(menu, "\wUngag", "2");
    menu_additem(menu, "\wSlay", "3");
    menu_additem(menu, "\wKick", "4");
    menu_additem(menu, "\wBan \y30 minuta", "5");
    menu_additem(menu, "\wBan \ytrajno", "6");
    menu_additem(menu, "\wIstorija kazni", "7");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");

    g_iPunishMenu[admin] = menu;
    menu_display(admin, menu);
}

ResolvePunishTarget(admin)
{
    new target = g_iPunishTarget[admin];

    if (target < 1 || target > MAX_PLAYERS || !is_user_connected(target))
        return 0;

    if (get_user_userid(target) != g_iPunishTargetUid[admin])
        return 0;

    return target;
}

public PunishMenuHandler(admin, menu, item)
{
    if (g_iPunishMenu[admin] == menu)
        g_iPunishMenu[admin] = 0;

    if (item == MENU_EXIT || !is_user_connected(admin))
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[8], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);
    new target = ResolvePunishTarget(admin);

    if (!target)
    {
        client_print_color(admin, print_chat, "^4[CS:GO]^1 Igrac vise nije na serveru.");
        return PLUGIN_HANDLED;
    }

    new targetName[32], adminName[32];
    get_user_name(target, targetName, charsmax(targetName));
    get_user_name(admin, adminName, charsmax(adminName));

    switch (choice)
    {
        case 0:
        {
            ApplyGag(admin, target, 10, "admin meni");
            ShowPunishMenu(admin, target);
            return PLUGIN_HANDLED;
        }
        case 1:
        {
            ApplyGag(admin, target, 60, "admin meni");
            ShowPunishMenu(admin, target);
            return PLUGIN_HANDLED;
        }
        case 2:
        {
            g_iGagUntil[target] = 0;
            client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 vise nije gagovan.", targetName);
            ShowPunishMenu(admin, target);
            return PLUGIN_HANDLED;
        }
        case 3:
        {
            user_kill(target, 1);
            client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je slay-ovao igraca ^3%s^1.", adminName, targetName);
            LogPunishment(admin, target, "slay", "admin meni", 0);
            ShowPunishMenu(admin, target);
            return PLUGIN_HANDLED;
        }
        case 4:
        {
            new uid = get_user_userid(target);
            client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je kick-ovao igraca ^3%s^1.", adminName, targetName);
            LogPunishment(admin, target, "kick", "admin meni", 0);
            server_cmd("kick #%d ^"Admin odluka^"", uid);
            return PLUGIN_HANDLED;
        }
        case 5, 6:
        {
            new minutes = (choice == 5) ? 30 : 0;
            new uid = get_user_userid(target);
            new auth[35];
            get_user_authid(target, auth, charsmax(auth));

            LogPunishment(admin, target, choice == 5 ? "ban_30m" : "ban_permanent", "admin meni", minutes);

            if (auth[0] && !equal(auth, "STEAM_ID_PENDING") && !equal(auth, "BOT"))
                server_cmd("banid ^"%d^" ^"%s^";wait;writeid", minutes, auth);
            else
                server_cmd("banid ^"%d^" #%d;wait;writeid", minutes, uid);

            client_print_color(0, print_chat, "^4[CS:GO]^1 Admin ^3%s^1 je banovao igraca ^3%s^1 (%s).", adminName, targetName, minutes > 0 ? "30 min" : "trajno");
            server_cmd("kick #%d ^"Banovani ste^"", uid);
            return PLUGIN_HANDLED;
        }
        case 7:
        {
            ShowPunishHistory(admin, target);
            ShowPunishMenu(admin, target);
            return PLUGIN_HANDLED;
        }
    }

    return PLUGIN_HANDLED;
}

ShowPunishHistory(admin, target)
{
    if (!g_bPunishTableReady)
    {
        client_print_color(admin, print_chat, "^4[CS:GO]^1 Tabela kazni jos nije spremna.");
        return;
    }

    new Handle:conn = csgo_db_connection();
    if (conn == Empty_Handle)
        return;

    new auth[35], safeAuth[64], query[512];
    get_user_authid(target, auth, charsmax(auth));
    mysql_escape_string(auth, safeAuth, charsmax(safeAuth));

    formatex(query, charsmax(query), "SELECT admin_name, action, reason, minutes, created FROM csgo_punishments WHERE target_steamid = ^"%s^" ORDER BY id DESC LIMIT 5;", safeAuth);

    new Handle:q = SQL_PrepareQuery(conn, query);

    if (q == Empty_Handle || !SQL_Execute(q))
    {
        if (q != Empty_Handle) SQL_FreeHandle(q);
        return;
    }

    new targetName[32];
    get_user_name(target, targetName, charsmax(targetName));

    if (!SQL_MoreResults(q))
    {
        client_print_color(admin, print_chat, "^4[CS:GO]^1 Igrac ^3%s^1 nema zabelezenih kazni.", targetName);
    }
    else
    {
        client_print_color(admin, print_chat, "^4[CS:GO]^1 Istorija kazni za ^3%s^1:", targetName);

        new aName[64], action[32], reason[128], minutes, created, dateStr[32];

        while (SQL_MoreResults(q))
        {
            SQL_ReadResult(q, SQL_FieldNameToNum(q, "admin_name"), aName, charsmax(aName));
            SQL_ReadResult(q, SQL_FieldNameToNum(q, "action"), action, charsmax(action));
            SQL_ReadResult(q, SQL_FieldNameToNum(q, "reason"), reason, charsmax(reason));
            minutes = SQL_ReadResult(q, SQL_FieldNameToNum(q, "minutes"));
            created = SQL_ReadResult(q, SQL_FieldNameToNum(q, "created"));

            format_time(dateStr, charsmax(dateStr), "%d.%m %H:%M", created);

            client_print_color(admin, print_chat, "^4[CS:GO]^1 %s | ^3%s^1 by %s | %d min | %s", action, reason, aName, minutes, dateStr);

            SQL_NextRow(q);
        }
    }

    SQL_FreeHandle(q);
}
