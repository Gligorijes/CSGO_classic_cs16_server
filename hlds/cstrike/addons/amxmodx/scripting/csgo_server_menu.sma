// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================
// CS:GO Server Menu v3 — jedinstveni centralni meni (M / /meni) + /help.
// Hijerarhijske kategorije sa "Nazad" navigacijom, srpske poruke bez dijakritika
// (CS 1.6 font), prilagođeno stvarnim komandama svih aktivnih pluginova.

#include <amxmodx>
#include <amxmisc>
#include <cstrike>
#include <csgomod>

#define PLUGIN "CS:GO Server Menu"
#undef VERSION
#define VERSION "3.0"
#define AUTHOR "O'Zone / Gligorije custom"

#define TASK_WELCOME 7601

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    // M taster i svi glavni aliasi otvaraju jedan te isti meni.
    register_clcmd("menu", "server_menu");
    register_clcmd("showbriefing", "server_menu");
    register_clcmd("say /meni", "server_menu");
    register_clcmd("say_team /meni", "server_menu");
    register_clcmd("say /menu", "server_menu");
    register_clcmd("say_team /menu", "server_menu");

    // /help i /pomoc ispisuju pregled komandi u chatu.
    register_clcmd("say /help", "CmdHelpChat");
    register_clcmd("say_team /help", "CmdHelpChat");
    register_clcmd("say /pomoc", "CmdHelpChat");
    register_clcmd("say_team /pomoc", "CmdHelpChat");
    register_clcmd("say /komendy", "CmdHelpChat");
    register_clcmd("say_team /komendy", "CmdHelpChat");
    register_clcmd("say /commands", "CmdHelpChat");
    register_clcmd("say_team /commands", "CmdHelpChat");

    register_clcmd("say /profil", "CmdProfileChat");
    register_clcmd("say_team /profil", "CmdProfileChat");
    register_clcmd("say /profile", "CmdProfileChat");
    register_clcmd("say_team /profile", "CmdProfileChat");
    register_clcmd("say /status", "CmdStatusChat");
    register_clcmd("say_team /status", "CmdStatusChat");
}

public client_putinserver(id)
{
    if (is_user_bot(id) || is_user_hltv(id))
        return;

    // M otvara meni; V i H skidamo (stare navike sa drugih servera).
    client_cmd(id, "bind m menu");
    client_cmd(id, "unbind v");
    client_cmd(id, "unbind h");

    remove_task(id + TASK_WELCOME);
    set_task(4.0, "TaskWelcome", id + TASK_WELCOME);
}

public client_disconnected(id)
{
    remove_task(id + TASK_WELCOME);
}

public TaskWelcome(taskid)
{
    new id = taskid - TASK_WELCOME;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    new name[32];
    get_user_name(id, name, charsmax(name));

    client_print_color(id, print_chat, "^4[CS:GO]^1 Dobrodosao, ^3%s^1! Pritisni ^3M^1 za glavni meni ili ukucaj ^3/help^1 za pregled komandi.", name);
}

public server_menu(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    // Non-Steam / neprijavljeni prvo dobijaju account meni (Steam auto-login prolazi odmah).
    if (!csgo_check_account(id))
        return PLUGIN_HANDLED;

    ShowMainMenu(id);
    return PLUGIN_HANDLED;
}

ShowMainMenu(id)
{
    new title[192], rankName[32];
    new money = floatround(csgo_get_money(id));
    new scraps = csgo_get_scrap(id);

    csgo_get_current_rank_name(id, rankName, charsmax(rankName));

    formatex(title, charsmax(title),
        "\yCS:GO \wMENI^n\dNovac: \y%d EUR \d| Scrap: \y%d \d| Rank: \y%s^n\dIzaberi kategoriju:",
        money, scraps, rankName);

    new menu = menu_create(title, "MainHandler");

    menu_additem(menu, "\wIgraj i rezim \d(Retake, Agent, Mix, RTV, /ready)", "play");
    menu_additem(menu, "\wProfil i napredak \d(Level, misije, daily, operacije)", "progress");
    menu_additem(menu, "\wKupovina i oprema \d(Buy B, Rebuy, DM oruzje, Retake)", "gear");
    menu_additem(menu, "\wInventar i trgovina \d(Skinovi, kutije, craft, market, trejd)", "inv");
    menu_additem(menu, "\wKlan i zajednica \d(Klan, licni mute)", "social");
    menu_additem(menu, "\wPodesavanja \d(Postavke, crosshair, zvuk, HUD, spray)", "settings");
    menu_additem(menu, "\wInfo i pomoc \d(/help, pravila, mecevi, VIP/SVIP)", "info");

    if (get_user_flags(id) & ADMIN_MENU)
        menu_additem(menu, "\wADMIN \d(Admin meni, kazne, rezim, mix)", "admin");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu, 0);
}

public MainHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[12], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    if (equal(data, "play"))
        ShowPlayMenu(id);
    else if (equal(data, "progress"))
        ShowProgressMenu(id);
    else if (equal(data, "gear"))
        ShowGearMenu(id);
    else if (equal(data, "inv"))
        ShowInventoryMenu(id);
    else if (equal(data, "social"))
        ShowSocialMenu(id);
    else if (equal(data, "settings"))
        ShowSettingsMenu(id);
    else if (equal(data, "info"))
        ShowInfoMenu(id);
    else if (equal(data, "admin"))
        ShowAdminMenu(id);

    return PLUGIN_HANDLED;
}

HandleSubMenu(id, menu, item, data[], len)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return false;
    }

    new name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, len, name, charsmax(name), callback);
    menu_destroy(menu);

    if (!is_user_connected(id))
        return false;

    return true;
}

public SubMenuBack(id, data[])
{
    if (equal(data, "back"))
        ShowMainMenu(id);
}

// ---------- 1) Igraj i rezim ----------
ShowPlayMenu(id)
{
    new title[128];
    new mode = get_cvar_num("csgo_mode");
    new modeName[24];

    switch (mode)
    {
        case 1: copy(modeName, charsmax(modeName), "DeathMatch");
        case 2: copy(modeName, charsmax(modeName), "Retakes");
        default: copy(modeName, charsmax(modeName), "Klasika");
    }

    formatex(title, charsmax(title), "\yIgraj i rezim^n\dTrenutni rezim: \y%s", modeName);

    new menu = menu_create(title, "PlayHandler");

    menu_additem(menu, "\wRetake oruzje \d(CT/T primarno + pistolj)", "retake");
    menu_additem(menu, "\wMix 5v5 \d(prijavi se u queue)", "mix");
    menu_additem(menu, "\wMix status \d(queue / spremnost / mec)", "mixstatus");
    menu_additem(menu, "\wWarmup spreman \d(/ready)", "ready");
    menu_additem(menu, "\wRTV \d(glasanje za sledecu mapu)", "rtv");

    if (get_user_flags(id) & ADMIN_CVAR)
        menu_additem(menu, "\wPromeni rezim igre \d(admin)", "rezim");

    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public PlayHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "retake")) cmd_execute(id, "say /retake");
    else if (equal(data, "mix")) cmd_execute(id, "say /mix");
    else if (equal(data, "mixstatus")) cmd_execute(id, "say /mixstatus");
    else if (equal(data, "ready")) cmd_execute(id, "say /ready");
    else if (equal(data, "rtv")) cmd_execute(id, "say /rtv");
    else if (equal(data, "rezim")) cmd_execute(id, "say /rezim");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 2) Profil i napredak ----------
ShowProgressMenu(id)
{
    new menu = menu_create("\yProfil i napredak^n\dTvoj napredak i nagrade", "ProgressHandler");

    menu_additem(menu, "\wMoj profil \d(rank, ELO, novac, scrap)", "profile");
    menu_additem(menu, "\wNivo i XP \d(/level)", "level");
    menu_additem(menu, "\wDnevna nagrada \d(/daily)", "daily");
    menu_additem(menu, "\wMisije \d(dnevne i nedeljne)", "missions");
    menu_additem(menu, "\wOperacije \d(operations)", "operations");
    menu_additem(menu, "\wRank i statistika \d(statsmenu)", "stats");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public ProgressHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "profile")) PrintProfile(id);
    else if (equal(data, "level")) cmd_execute(id, "say /level");
    else if (equal(data, "daily")) cmd_execute(id, "say /daily");
    else if (equal(data, "missions")) cmd_execute(id, "say /misije");
    else if (equal(data, "operations")) cmd_execute(id, "operations");
    else if (equal(data, "stats")) cmd_execute(id, "statsmenu");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 3) Kupovina i oprema ----------
ShowGearMenu(id)
{
    new menu = menu_create("\yKupovina i oprema^n\dWeapon buy, loadout i modeli", "GearHandler");

    menu_additem(menu, "\wCS:GO Buy meni \yd(otvori kupovinu)", "buy");
    menu_additem(menu, "\wBrza kupovina \d(rebuy prosle runde)", "rebuy");
    menu_additem(menu, "\wRetake oruzje \d(CT/T primarno + pistolj)", "retake");
    menu_additem(menu, "\wAgent model \d(izaberi CT/T agenta)", "agent");
    menu_additem(menu, "\wDM oruzje \d(DeathMatch loadout)", "dm");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public GearHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "buy")) cmd_execute(id, "say /buy");
    else if (equal(data, "rebuy")) cmd_execute(id, "say /rebuy");
    else if (equal(data, "retake")) cmd_execute(id, "say /retake");
    else if (equal(data, "agent")) cmd_execute(id, "say /agent");
    else if (equal(data, "dm")) cmd_execute(id, "say /dm");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 4) Inventar i trgovina ----------
ShowInventoryMenu(id)
{
    new menu = menu_create("\yInventar i trgovina^n\dSkinovi, kutije, scrap i trejd", "InventoryHandler");

    menu_additem(menu, "\wSkinovi \d(postavi / kupi / izvuci skin)", "skins");
    menu_additem(menu, "\wInventar \d(svi tvoji skinovi)", "inv");
    menu_additem(menu, "\wKutije \d(cases / opencase / buycase)", "cases");
    menu_additem(menu, "\wCraft / Trade-up \d(scrap sistem)", "craft");
    menu_additem(menu, "\wMarket \d(kupovina i prodaja skinova)", "market");
    menu_additem(menu, "\wTrade \d(razmena sa igracem)", "trade");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public InventoryHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "skins")) cmd_execute(id, "skins");
    else if (equal(data, "inv")) cmd_execute(id, "say /inv");
    else if (equal(data, "cases")) cmd_execute(id, "say /cases");
    else if (equal(data, "craft")) cmd_execute(id, "say /craft");
    else if (equal(data, "market")) cmd_execute(id, "market");
    else if (equal(data, "trade")) cmd_execute(id, "say /trade");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 5) Klan i zajednica ----------
ShowSocialMenu(id)
{
    new menu = menu_create("\yKlan i zajednica^n\dKlan, ratovi i pravila ponasanja", "SocialHandler");

    menu_additem(menu, "\wKlan \d(klan meni, banka, ratovi)", "clan");
    menu_additem(menu, "\wLicni mute \d(ignorisi chat igraca)", "mute");
    menu_additem(menu, "\wPravila ponasanja \d(fair-play)", "rules");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public SocialHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "clan")) cmd_execute(id, "clan");
    else if (equal(data, "mute")) cmd_execute(id, "say /mute");
    else if (equal(data, "rules")) PrintRulesChat(id);
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 6) Podesavanja ----------
ShowSettingsMenu(id)
{
    new menu = menu_create("\yPodesavanja^n\dIzgled, zvuk, HUD i spray", "SettingsHandler");

    menu_additem(menu, "\wPostavke \d(ruka, FOV, kill flash, dmg brojevi)", "settings");
    menu_additem(menu, "\wCrosshair \d(20 stilova + 8 boja)", "crosshair");
    menu_additem(menu, "\wZvukovi \d(hitmarker, kill confirm, MVP muzika)", "sounds");
    menu_additem(menu, "\wHUD \d(killfeed, damage report, pozicija)", "hud");
    menu_additem(menu, "\wSpray vodic \d(recoil pattern trenutnog oruzja)", "sprayguide");
    menu_additem(menu, "\wSpray podesavanja \d(ukljuci/iskljuci)", "spray");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public SettingsHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "settings")) cmd_execute(id, "say /postavke");
    else if (equal(data, "crosshair")) cmd_execute(id, "say /crosshair");
    else if (equal(data, "sounds")) cmd_execute(id, "say /zvukovi");
    else if (equal(data, "hud")) cmd_execute(id, "hud");
    else if (equal(data, "sprayguide")) cmd_execute(id, "say /sprayguide");
    else if (equal(data, "spray")) cmd_execute(id, "say /spray");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 7) Info i pomoc ----------
ShowInfoMenu(id)
{
    new menu = menu_create("\yInfo i pomoc^n\dKomande, pravila i statistika", "InfoHandler");

    menu_additem(menu, "\wPregled komandi \d(/help u chatu)", "help");
    menu_additem(menu, "\wPravila servera \d(fair-play i ponasanje)", "rules");
    menu_additem(menu, "\wPoslednji mec \d(/lastmatch)", "lastmatch");
    menu_additem(menu, "\wPoslednji mecevi \d(/mecevi)", "mecevi");
    menu_additem(menu, "\wMoj profil \d(rank, ELO, novac, scrap)", "profile");
    menu_additem(menu, "\wVIP / SVIP info \d(beneficije)", "vip");
    menu_additem(menu, "\wStatus servera \d(mapa, igraci, rezim)", "status");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public InfoHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "help")) PrintHelpChat(id);
    else if (equal(data, "rules")) PrintRulesChat(id);
    else if (equal(data, "lastmatch")) cmd_execute(id, "say /lastmatch");
    else if (equal(data, "mecevi")) cmd_execute(id, "say /mecevi");
    else if (equal(data, "profile")) PrintProfile(id);
    else if (equal(data, "vip"))
    {
        cmd_execute(id, "say /vip");
        cmd_execute(id, "say /svip");
    }
    else if (equal(data, "status")) ShowServerStatus(id);
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- 8) Admin ----------
ShowAdminMenu(id)
{
    new menu = menu_create("\yADMIN^n\dAdministracija servera", "AdminHandler");

    menu_additem(menu, "\wAdmin meni \d(AMXX administracija)", "amxmenu");
    menu_additem(menu, "\wKazni igraca \d(/kazni <igrac>)", "kazni");
    menu_additem(menu, "\wPromeni rezim igre", "rezim");
    menu_additem(menu, "\wMix 5v5 start \d(amx_mix_start)", "mixstart");
    menu_additem(menu, "\wMix 5v5 otkazi / ponisti", "mixcancel");
    menu_additem(menu, "\wRTV glasanje za mapu", "rtv");
    menu_additem(menu, "\w< Nazad", "back");

    menu_setprop(menu, MPROP_PERPAGE, 0);
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
    menu_display(id, menu);
}

public AdminHandler(id, menu, item)
{
    new data[16];

    if (!HandleSubMenu(id, menu, item, data, charsmax(data)))
        return PLUGIN_HANDLED;

    if (equal(data, "amxmenu")) cmd_execute(id, "amx_menu");
    else if (equal(data, "kazni")) cmd_execute(id, "say /kazni");
    else if (equal(data, "rezim")) cmd_execute(id, "say /rezim");
    else if (equal(data, "mixstart")) cmd_execute(id, "amx_mix_start");
    else if (equal(data, "mixcancel")) cmd_execute(id, "amx_mix_cancel");
    else if (equal(data, "rtv")) cmd_execute(id, "say /rtv");
    else if (equal(data, "back")) ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

// ---------- Chat komande / profil / pravila ----------

public CmdProfileChat(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    PrintProfile(id);
    return PLUGIN_HANDLED;
}

PrintProfile(id)
{
    if (!csgo_check_account(id))
        return;

    new name[32], rankName[32], clanName[32], status[16];
    get_user_name(id, name, charsmax(name));
    csgo_get_current_rank_name(id, rankName, charsmax(rankName));
    csgo_get_user_clan_name(id, clanName, charsmax(clanName));

    if (csgo_get_user_svip(id))
        copy(status, charsmax(status), "SVIP");
    else if (csgo_get_user_vip(id))
        copy(status, charsmax(status), "VIP");
    else
        copy(status, charsmax(status), "Igrac");

    new Float:elo = csgo_get_elo(id);
    new money = floatround(csgo_get_money(id));
    new scraps = csgo_get_scrap(id);
    new tokens = csgo_get_case_tokens(id);

    client_print_color(id, print_chat, "^4[CS:GO]^1 ^3%s^1 | Rank: ^3%s^1 (ELO ^3%.1f^1) | Novac: ^3%d EUR^1 | Status: ^3%s",
        name, rankName, elo, money, status);
    client_print_color(id, print_chat, "^4[CS:GO]^1 Scrap: ^3%d^1 | Case tokeni: ^3%d^1 | Klan: ^3%s",
        scraps, tokens, csgo_get_user_clan(id) ? clanName : "nema");
}

public CmdStatusChat(id)
{
    if (is_user_connected(id))
        ShowServerStatus(id);

    return PLUGIN_HANDLED;
}

ShowServerStatus(id)
{
    new mapName[32], players[32], num, humans = 0, mode = get_cvar_num("csgo_mode"), modeName[24];

    get_mapname(mapName, charsmax(mapName));
    get_players(players, num);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i))
            humans++;
    }

    switch (mode)
    {
        case 1: copy(modeName, charsmax(modeName), "DeathMatch");
        case 2: copy(modeName, charsmax(modeName), "Retakes");
        default: copy(modeName, charsmax(modeName), "Klasika");
    }

    client_print_color(id, print_chat, "^4[CS:GO]^1 Mapa: ^3%s^1 | Rezim: ^3%s^1 | Igraca: ^3%d^1 (ljudi: ^3%d^1) | Web: ^3http://192.168.0.22/csgo/",
        mapName, modeName, num, humans);
}

public CmdHelpChat(id)
{
    PrintHelpChat(id);
    return PLUGIN_HANDLED;
}

PrintHelpChat(id)
{
    if (!is_user_connected(id))
        return;

    client_print_color(id, print_chat, "^4[CS:GO]^1 Komande (pritisni ^3M^1 za meni):");
    client_print_color(id, print_chat, "^4Osnovno:^1 /meni /rezim /rtv /ready /status /profil");
    client_print_color(id, print_chat, "^4Oprema:^1 B (buy) /rebuy /retake [oruzje] /agent /dm");
    client_print_color(id, print_chat, "^4Napredak:^1 /misije /daily /level /xp /statsmenu /operation");
    client_print_color(id, print_chat, "^4Inventar:^1 /skins /inv /cases /opencase /buycase /craft /market /trade");
    client_print_color(id, print_chat, "^4Klan i mix:^1 /clan /mix /mixready /mixstatus /leave");
    client_print_color(id, print_chat, "^4Statistika:^1 /lastmatch /mecevi | Web panel: ^3http://192.168.0.22/csgo/");
    client_print_color(id, print_chat, "^4Podesavanja:^1 /postavke /crosshair /zvukovi /hud /sprayguide /spray /hitreg");
    client_print_color(id, print_chat, "^4Fair-play:^1 /mute <igrac> (licno) | /kazni <igrac> (admin)");
}

PrintRulesChat(id)
{
    if (!is_user_connected(id))
        return;

    client_print_color(id, print_chat, "^4[CS:GO]^1 ^3Pravila servera^1 (kratko):");
    client_print_color(id, print_chat, "^4[CS:GO]^1 1. Bez vredjanja, spama i uvredljivog chata (gag/mute po potrebi).");
    client_print_color(id, print_chat, "^4[CS:GO]^1 2. Zabranjeno je namerno ubijanje i ometanje saigraca (TK = slay/kick).");
    client_print_color(id, print_chat, "^4[CS:GO]^1 3. Mix mec se ne napusta - izlazak posle 120 s nosi -ELO i cooldown.");
    client_print_color(id, print_chat, "^4[CS:GO]^1 4. Bez cheatova, skripti i iskoriscavanja bagova (trajni ban).");
    client_print_color(id, print_chat, "^4[CS:GO]^1 5. Administrator odluka je konacna; zalbe na web panelu/forum.");
}
