// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <fun>
#include <hamsandwich>

#define PLUGIN "CS:GO Round Info"
#define VERSION "1.1"
#define AUTHOR "Gligorije (custom)"

new g_pKnifeRound, g_pMvp, g_pDamageInfo;
new g_iKills[33], g_iDamage[33], g_iDamageTaken[33];
new Float:g_fHpBefore[33];
new bool:g_bKnifeRound, g_bBlockBuy;
new g_iRound;

// Knife round side-choice state (winning team decides stay/switch)
// Timeout mora biti kraci od round_restart_delay (5s) da kompletan reset
// (0:0, $mp_startmoney) stigne pre prirodnog pocetka prve prave runde.
#define KNIFE_CHOICE_TIMEOUT 3
#define TASK_WARMUP_WATCH 7688
#define TASK_KNIFE_ENFORCE 7691
#define TASK_KNIFE_AUTORESOLVE 7692
new g_iKnifeWinnerId;
new bool:g_bKnifeChoicePending;
new bool:g_bKnifeAwaitingReset;
new g_knifeMenu;

// Warmup: csgo_match upali csgo_match_warmup_active ~6s posle cfg-a, pa prave
// runde (pa i prva nozeva) mogu da pocnu PRE warmupa. g_fMapStart je anker
// (jednom po mapi, u OnConfigsExecuted), g_bWarmupSeen pamti da li je warmup
// ikada bio aktivan ove mape.
new Float:g_fMapStart;
new bool:g_bWarmupSeen;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pKnifeRound = register_cvar("csgo_round_knife", "1");
    g_pMvp = register_cvar("csgo_round_mvp", "1");
    g_pDamageInfo = register_cvar("csgo_round_dmginfo", "1");

    // NAPOMENA (empirijski potvrđeno): forma '=World triggered ^"Round_Start^"'
    // NE okida na ReHLDS/AMXX 1.10. Ispravna forma: args 0 i 1 (kao AMXX
    // testsuite/logtest.sma i csgo_hud.sma).
    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEnd", 2, "0=World triggered", "1=Round_End");
    register_event("TextMsg", "evGameStarting", "a", "2=#Game_Commencing", "2=#Game_Reset");

    // Warmup staruje ~6s posle cfg-a — vidi TaskWarmupWatch.
    set_task(1.0, "TaskWarmupWatch", TASK_WARMUP_WATCH, .flags = "b");

    register_clcmd("buy", "BlockBuy");
    register_clcmd("buyequip", "BlockBuy");
    register_clcmd("buyammo", "BlockBuy");

    // YaPB botovi (i autobuy/rebuy) zaobilaze "buy" — enforce task hvata sve.
    register_clcmd("autobuy", "BlockBuy");
    register_clcmd("rebuy", "BlockBuy");

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamagePre", 0);
    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamagePost", 1);
    RegisterHam(Ham_Killed, "player", "FwdKilled", 0);
}

public plugin_precache()
{
    for (new i = 1; i < 33; i++)
    {
        g_iKills[i] = 0;
        g_iDamage[i] = 0;
        g_iDamageTaken[i] = 0;
        g_fHpBefore[i] = 0.0;
    }
}

ResetRoundStats()
{
    for (new i = 1; i < 33; i++)
    {
        g_iKills[i] = 0;
        g_iDamage[i] = 0;
        g_iDamageTaken[i] = 0;
        g_fHpBefore[i] = 0.0;
    }
}

// Warmup se upali ~6s posle cfg-a, pa u pocetku nijedna runda ne zna da ce
// warmup da pocne. Task hvata warmup i kad nijedna runda ne pocne u
// medjuvremenu (normalno: runda 1 traje ~2 min po server.cfg).
public TaskWarmupWatch()
{
    if (get_cvar_num("csgo_match_warmup_active"))
    {
        g_bWarmupSeen = true;

        remove_task(TASK_WARMUP_WATCH);
    }
}

// AMXX zove ovu funkciju jednom po mapi, posle exec-a svih configa.
public OnConfigsExecuted()
{
    g_fMapStart = get_gametime();

    g_iRound = 0;
    g_bKnifeRound = false;
    g_bBlockBuy = false;
    g_bKnifeAwaitingReset = false;
    g_bWarmupSeen = false;

    remove_task(TASK_KNIFE_ENFORCE);
    remove_task(TASK_KNIFE_AUTORESOLVE);

    ClearKnifeChoice(false);

    set_cvar_num("csgo_round_knife_active", 0);

    ResetRoundStats();
}

// Vraca tim koji je pobedio u nozevoj rundi (1=T, 2=CT, 0=nereseno).
// Nozna runda se zavrsava eliminacijom, pa prebrojavamo prezivele.
GetKnifeRoundWinnerTeam()
{
    new tAlive, ctAlive;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !is_user_alive(i))
            continue;

        new team = get_user_team(i);

        if (team == 1)
            tAlive++;
        else if (team == 2)
            ctAlive++;
    }

    if (tAlive > ctAlive)
        return 1;

    if (ctAlive > tAlive)
        return 2;

    return 0;
}

// Najbolji (po fragovima) covek u datom timu — predstavnik koji bira stranu.
FindTeamRepresentative(team)
{
    new bestId = 0, bestKills = -1;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (get_user_team(i) != team)
            continue;

        if (g_iKills[i] > bestKills)
        {
            bestKills = g_iKills[i];
            bestId = i;
        }
    }

    return bestId;
}

// Izvrsi izbor strane. Uvek ide kompletan engine reset (m_bCompleteReset):
// swapteams -> sv_restartround 1, "ostani" -> sv_restart 1. To resetuje
// timski skor na 0:0, statistiku igraca i novac na mp_startmoney (800).
ApplyKnifeChoice(bool:swap, bool:defaulted)
{
    remove_task(TASK_KNIFE_AUTORESOLVE);

    g_bKnifeChoicePending = false;
    g_bKnifeAwaitingReset = false;
    g_knifeMenu = 0;

    if (swap)
    {
        server_cmd("swapteams");
        client_print(0, print_chat, "[CS:GO] Pobednik je izabrao promenu strana. Rezultat je resetovan na 0:0.");
    }
    else
    {
        server_cmd("sv_restart 1");

        if (defaulted)
            client_print(0, print_chat, "[CS:GO] Nema izbora strane - ostaje ista. Rezultat je resetovan na 0:0.");
        else
            client_print(0, print_chat, "[CS:GO] Pobednik ostaje na istoj strani. Rezultat je resetovan na 0:0.");
    }
}

// Prinudni default "ostani" + kompletan reset ako pobednik nije izabrao na
// vreme, ako je izasao, ili ako je prirodna nova runda vec pocela.
ResolveKnifeDefault()
{
    remove_task(TASK_KNIFE_AUTORESOLVE);

    if (g_bKnifeChoicePending || g_knifeMenu)
        ClearKnifeChoice(false);

    if (g_bKnifeAwaitingReset)
        ApplyKnifeChoice(false, true);
}

public TaskKnifeAutoResolve()
{
    if (!g_bKnifeAwaitingReset)
        return;

    ResolveKnifeDefault();
}

// Zatvori/zaboravi otvoreni meni za izbor strane.
ClearKnifeChoice(bool:announce)
{
    if (!g_bKnifeChoicePending && !g_knifeMenu)
        return;

    new menu = g_knifeMenu;

    // Postavi stanje pre destroy-a da re-entrant callback bude ignorisan.
    g_bKnifeChoicePending = false;
    g_knifeMenu = 0;

    if (menu)
        menu_destroy(menu);

    if (announce)
        client_print(0, print_chat, "[CS:GO] Nema izbora strane - ostaje ista.");
}

public evGameStarting()
{
    // NAPOMENA: g_iRound se NE resetuje ovde. Game_Commencing okida i
    // sv_restart u sred partije (npr. "ostani" posle nozne runde), pa bi
    // reset ponovo pustio nozevu rundu u beskonacnu petlju. Reset po mapi
    // radi OnConfigsExecuted().
    g_bKnifeRound = false;
    g_bBlockBuy = false;

    if (!g_bKnifeAwaitingReset)
        ClearKnifeChoice(false);
    else if (g_bKnifeChoicePending || g_knifeMenu)
    {
        // Meni vise nije validan posle Game_Commencinga - task resava default.
        ClearKnifeChoice(false);
    }
}

public BlockBuy(id)
{
    if (!g_bBlockBuy)
        return PLUGIN_CONTINUE;

    client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina je iskljucena u nozevoj rundi!");
    return PLUGIN_HANDLED;
}

public FwdTakeDamagePre(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (attacker < 1 || attacker > 32 || victim < 1 || victim > 32)
        return HAM_IGNORED;

    if (attacker == victim)
        return HAM_IGNORED;

    if (!is_user_alive(attacker) || !is_user_alive(victim))
        return HAM_IGNORED;

    // Zapamti HP pre stete
    g_fHpBefore[victim] = Float:pev(victim, pev_health);

    return HAM_IGNORED;
}

public FwdTakeDamagePost(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (attacker < 1 || attacker > 32 || victim < 1 || victim > 32)
        return HAM_IGNORED;

    if (attacker == victim)
        return HAM_IGNORED;

    // Napadac mora biti ziv; zrtva NE mora — killing hit se mora racunati.
    if (!is_user_alive(attacker))
        return HAM_IGNORED;

    // Ignorisi stetu od saigraca
    if (get_user_team(attacker) == get_user_team(victim))
        return HAM_IGNORED;

    // HP posle smrti moze biti <= 0 — klampuj na 0 da damage ne bude prevelik.
    new Float:fHpAfter = Float:pev(victim, pev_health);

    if (fHpAfter < 0.0)
        fHpAfter = 0.0;

    new iDamage = floatround(g_fHpBefore[victim] - fHpAfter);

    if (iDamage <= 0)
        return HAM_IGNORED;

    g_iDamage[attacker] += iDamage;
    g_iDamageTaken[victim] += iDamage;

    return HAM_IGNORED;
}

public FwdKilled(victim, attacker, shouldgib)
{
    if (attacker >= 1 && attacker <= 32 && attacker != victim)
        g_iKills[attacker]++;

    return HAM_IGNORED;
}

public EvRoundStart()
{
    // Ako je izbor strane ostao otvoren a nova runda je vec pocela, moramo
    // prinudno "ostani" + kompletan reset; inace bi prirodna runda zadrzala
    // knife skor i novac. Ovaj RoundStart preskacemo - cistu rundu restartuje
    // sv_restart 1 iz ResolveKnifeDefault().
    if (g_bKnifeAwaitingReset)
    {
        ResolveKnifeDefault();
        return;
    }

    if (g_bKnifeChoicePending)
        ClearKnifeChoice(true);

    new bool:warmupActive = get_cvar_num("csgo_match_warmup_active") ? true : false;

    if (warmupActive)
        g_bWarmupSeen = true;

    // Warmup koristi prave runde; ne broj ih, inace se nozna runda preskoci
    // (g_iRound bi bio > 1 kad partija stvarno pocne). Isto vazi i za rundu
    // koja je pocela PRE warmupa (task startuje ~6s posle cfg-a) — nju ne
    // brojimo, da "g_iRound == 1" ne bude potrosena na warmup-eru.
    if (warmupActive || (!g_bWarmupSeen && get_cvar_num("csgo_match_warmup") && (get_gametime() - g_fMapStart) < 10.0))
    {
        g_iRound = 0;
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        set_cvar_num("csgo_round_knife_active", 0);
        return;
    }

    g_iRound++;

    // nozeva runda samo u klasicnom rezimu, na pocetku mape
    if (get_cvar_num("csgo_mode") != 0)
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        set_cvar_num("csgo_round_knife_active", 0);
        return;
    }

    if (get_pcvar_num(g_pKnifeRound) && g_iRound == 1)
    {
        g_bKnifeRound = true;
        g_bBlockBuy = true;

        // Shared reward-gate flag: nema nagrada u nozevoj rundi
        set_cvar_num("csgo_round_knife_active", 1);

        set_task(0.3, "TaskSetupKnifeRound");

        // Botovi (YaPB) kupuju oruzje na engine nivou i zaobilaze clcmd
        // blokadu, a ljudi autobuy/rebuy — enforce dok runda traje.
        set_task(1.0, "TaskKnifeEnforce", TASK_KNIFE_ENFORCE, .flags = "b");

        client_print(0, print_chat, "[CS:GO] Nozeva runda! Pobednicki tim bira stranu.");
    }
    else
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        set_cvar_num("csgo_round_knife_active", 0);
    }
}

public TaskSetupKnifeRound()
{
    if (g_iRound != 1)
        return;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_alive(i))
            continue;

        if (cs_get_user_team(i) != CS_TEAM_T && cs_get_user_team(i) != CS_TEAM_CT)
            continue;

        strip_user_weapons(i);

        if (!user_has_weapon(i, CSW_KNIFE))
            give_item(i, "weapon_knife");

        cs_set_user_money(i, 0);
        set_pev(i, pev_health, 100.0);
    }
}

// Natera sve da ostanu samo sa nozevima: YaPB botovi kupuju na engine nivou
// (zaobilaze BlockBuy), a igrači autobuy/rebuy komandom.
public TaskKnifeEnforce()
{
    if (!g_bKnifeRound)
    {
        remove_task(TASK_KNIFE_ENFORCE);
        return;
    }

    // YaPB botovi kupe preko engine-a i zaobilaze clcmd blokadu. Zato ovde
    // stvarno skidamo sve osim noza. Ako igrac ima samo noz, ne diramo ga
    // (izbegavamo bespotrebno resetovanje animacije svake sekunde).
    for (new i = 1; i <= get_maxplayers(); i++) {
        if (!is_user_alive(i))
            continue;

        if (cs_get_user_team(i) != CS_TEAM_T && cs_get_user_team(i) != CS_TEAM_CT)
            continue;

        new weapons[32], weaponsNum, bool:hasOther;

        get_user_weapons(i, weapons, weaponsNum);

        for (new w = 0; w < weaponsNum; w++) {
            if (weapons[w] != CSW_KNIFE) {
                hasOther = true;
                break;
            }
        }

        if (!hasOther)
            continue;

        strip_user_weapons(i);

        if (!user_has_weapon(i, CSW_KNIFE))
            give_item(i, "weapon_knife");
    }
}

public EvRoundEnd()
{
    // Round-End moze pasti i u toku warmupa (sv_restart na kraju warmupa):
    // tada nema nozne runde, MVP najave ni damage report-a.
    if (get_cvar_num("csgo_match_warmup_active"))
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;

        ClearKnifeChoice(false);

        set_cvar_num("csgo_round_knife_active", 0);

        ResetRoundStats();

        return;
    }

    new bool:wasKnifeRound = g_bKnifeRound;

    if (g_bKnifeRound)
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        g_bKnifeAwaitingReset = true;

        remove_task(TASK_KNIFE_ENFORCE);

        new winTeam = GetKnifeRoundWinnerTeam();
        new bestId = winTeam ? FindTeamRepresentative(winTeam) : 0;

        if (bestId > 0)
        {
            new szName[32];
            get_user_name(bestId, szName, charsmax(szName));

            client_print(0, print_chat, "[CS:GO] Nozeva runda gotova! Pobednicki tim: %s. %s bira stranu...",
                winTeam == 1 ? "T" : "CT", szName);

            ShowKnifeWinnerMenu(bestId);

            // Safety-net ako menu timeout callback ne stigne na vreme.
            set_task(float(KNIFE_CHOICE_TIMEOUT) + 0.3, "TaskKnifeAutoResolve", TASK_KNIFE_AUTORESOLVE);
        }
        else
        {
            client_print(0, print_chat, "[CS:GO] Nozeva runda gotova bez izbora strane. Sledi cista runda (0:0, $%d).",
                get_cvar_num("mp_startmoney"));

            set_task(0.2, "TaskKnifeAutoResolve", TASK_KNIFE_AUTORESOLVE);
        }
    }

    // Knife runda je zavrsena — nagrade su opet dozvoljene
    // NAPOMENA: csgo_round_knife_active se NE gasi ovde. Ostaje 1 do prvog
    // EvRoundStart prave runde (posle kompletnog reseta), da bi svi pluginovi
    // koji slusaju Round_End (ekonomija, match history, statistika) sigurno
    // preskocili knife rundu bez obzira na redosled izvrsavanja.

    if (!wasKnifeRound)
    {
        if (get_pcvar_num(g_pMvp))
            ReportMvp();

        if (get_pcvar_num(g_pDamageInfo))
            ReportDamage();
    }

    ResetRoundStats();
}

ReportMvp()
{
    new bestId = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i))
            continue;

        if (g_iKills[i] <= 0)
            continue;

        if (g_iKills[i] > g_iKills[bestId])
            bestId = i;
    }

    if (bestId == 0)
        return;

    new szName[32];
    get_user_name(bestId, szName, charsmax(szName));

    client_print_color(0, print_chat, "^4[CS:GO]^1 MVP: ^3%s^1 - %d fragova, %d stete.", szName, g_iKills[bestId], g_iDamage[bestId]);
}

ReportDamage()
{
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i))
            continue;

        if (g_iDamage[i] == 0 && g_iDamageTaken[i] == 0)
            continue;

        client_print_color(i, print_chat, "^4[CS:GO]^1 Prosla runda: ^3%d^1 stete, ^3%d^1 primljene, ^3%d^1 fragova.",
            g_iDamage[i], g_iDamageTaken[i], g_iKills[i]);
    }
}

// Knife round side selection menu (shown to a player from the winning team)
ShowKnifeWinnerMenu(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    g_iKnifeWinnerId = id;
    g_bKnifeChoicePending = true;

    new menu = menu_create("\wNozeva runda - pobednik bira stranu", "KnifeWinnerMenuHandler");

    menu_additem(menu, "\wOstani na trenutnoj strani", "0");
    menu_additem(menu, "\wPromeni stranu (switch)", "1");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    g_knifeMenu = menu;

    // Timeout je samo safety-net; pravi rok je pocetak sledece runde.
    menu_display(id, menu, 0, KNIFE_CHOICE_TIMEOUT);
}

public KnifeWinnerMenuHandler(id, menu, item)
{
    // Callback moze stici i posle resenja (npr. menu_destroy iz EvRoundStart) —
    // tada je vlasnik menija vec zatvorio handle, pa ga ovde ne diramo.
    if (!g_bKnifeChoicePending)
        return PLUGIN_HANDLED;

    new bool:swap = false;
    new bool:defaulted = false;

    if (item == MENU_TIMEOUT)
    {
        defaulted = true;
    }
    else if (item >= 0)
    {
        new szData[4], szName[64], iAccess, iCallback;

        menu_item_getinfo(menu, item, iAccess, szData, charsmax(szData), szName, charsmax(szName), iCallback);

        swap = (str_to_num(szData) == 1);
    }
    else if (item != MENU_EXIT)
    {
        defaulted = true;
    }

    // Resolve pre destroy-a da re-entrant callback bude ignorisan.
    g_bKnifeChoicePending = false;
    g_knifeMenu = 0;

    ApplyKnifeChoice(swap, defaulted);

    menu_destroy(menu);

    return PLUGIN_HANDLED;
}

public client_disconnected(id)
{
    // Pobednik je izasao pre izbora strane — default "ostani".
    if (g_bKnifeChoicePending && id == g_iKnifeWinnerId)
    {
        ClearKnifeChoice(false);
        ApplyKnifeChoice(false, true);
    }
}