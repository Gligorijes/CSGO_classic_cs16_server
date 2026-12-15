// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO Server Menu — hijerarhijski, tastaturni meni.
// M (i V) otvara meni. Ako igrac nije prijavljen, prvo ide account meni.
// Stock CS 1.6 ne podrzava mis/kursor u AMXX menijima; ovo je maksimum
// UX-a koji GoldSrc text meni dozvoljava (kategorije, boje, nazad, izlaz).

#include <amxmodx>
#include <csgomod>

#define PLUGIN  "CS:GO Server Menu"
#define MENU_VERSION "2.0"
#define AUTHOR  "O'Zone / Gligorije custom"

public plugin_init()
{
    register_plugin(PLUGIN, MENU_VERSION, AUTHOR);

    register_clcmd("menu", "server_menu");
    register_clcmd("say /menu", "server_menu");
    register_clcmd("say_team /menu", "server_menu");
    register_clcmd("say /komendy", "server_menu");
    register_clcmd("say_team /komendy", "server_menu");
    register_clcmd("say /commands", "server_menu");
    register_clcmd("say_team /commands", "server_menu");
    register_clcmd("showbriefing", "server_menu");
}

public client_putinserver(id)
{
    if (is_user_bot(id) || is_user_hltv(id))
        return;

    // Samo M otvara meni — V i H se skidaju (stare navike).
    cmd_execute(id, "bind m menu");
    cmd_execute(id, "unbind v");
    cmd_execute(id, "unbind h");
}

public server_menu(id)
{
    // Non-Steam / neprijavljeni prvo dobijaju account meni.
    // Steam auto-login prolazi odmah.
    if (!csgo_check_account(id))
        return PLUGIN_HANDLED;

    ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

stock ShowMainMenu(id)
{
    new title[192], money = floatround(csgo_get_money(id)), scraps = csgo_get_scrap(id);

    formatex(title, charsmax(title),
        "\yCS:GO \wMENI^n\dNovac: \y%d EUR \d| \wScrap: \y%d^n\dIzaberi kategoriju:",
        money, scraps);

    new menu = menu_create(title, "MainHandler");

    menu_additem(menu, "\wINVENTAR \d- skinovi, kutije, craft", "0");
    menu_additem(menu, "\wNAPREPAK \d- daily, level, operacije", "1");
    menu_additem(menu, "\wSOCIJALNO \d- klan, trade", "2");
    menu_additem(menu, "\wPODESAVANJA \d- crosshair, HUD, zvuk", "3");
    menu_additem(menu, "\wINFO \d- rezim, pomoc, VIP", "4");

    if (get_user_flags(id) & ADMIN_MENU)
        menu_additem(menu, "\wADMIN \d- admin meni", "5");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public MainHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: ShowInventoryMenu(id);
        case 1: ShowProgressMenu(id);
        case 2: ShowSocialMenu(id);
        case 3: ShowSettingsMenu(id);
        case 4: ShowInfoMenu(id);
        case 5: ShowAdminMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowInventoryMenu(id)
{
    new menu = menu_create("\yINVENTAR^n\dSkinovi, kutije i scrap sistem", "InventoryHandler");

    menu_additem(menu, "\wSkinovi \d- promeni model oruzja", "0");
    menu_additem(menu, "\wInventar \d- svi tvoji skinovi", "1");
    menu_additem(menu, "\wOtvori kutiju \d- cases + keys", "2");
    menu_additem(menu, "\wKupi kljuc \d- za kutije", "3");
    menu_additem(menu, "\wCraft / Trade-up \d- scrap sistem", "4");
    menu_additem(menu, "\wMarket \d- kupovina i prodaja", "5");
    menu_additem(menu, "\wTrade \d- razmena sa igracem", "6");
    menu_additem(menu, "\wNazad", "7");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public InventoryHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "skins");
        case 1: cmd_execute(id, "say /inv");
        case 2: cmd_execute(id, "say /opencase");
        case 3: cmd_execute(id, "say /buycase");
        case 4: cmd_execute(id, "say /craft");
        case 5: cmd_execute(id, "market");
        case 6: cmd_execute(id, "say /trade");
        case 7: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowProgressMenu(id)
{
    new menu = menu_create("\yNAPREPAK^n\dNagrade, nivoi i statistika", "ProgressHandler");

    menu_additem(menu, "\wDnevna nagrada \d- /daily", "0");
    menu_additem(menu, "\wNivo i XP \d- /level", "1");
    menu_additem(menu, "\wOperacije \d- /operations", "2");
    menu_additem(menu, "\wRank i statistika \d- /statsmenu", "3");
    menu_additem(menu, "\wNazad", "4");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public ProgressHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "say /daily");
        case 1: cmd_execute(id, "say /level");
        case 2: cmd_execute(id, "operations");
        case 3: cmd_execute(id, "statsmenu");
        case 4: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowSocialMenu(id)
{
    new menu = menu_create("\ySOCIJALNO^n\dKlanovi i razmena", "SocialHandler");

    menu_additem(menu, "\wKlan \d- /clan", "0");
    menu_additem(menu, "\wTrade \d- /trade", "1");
    menu_additem(menu, "\wNazad", "2");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public SocialHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "clan");
        case 1: cmd_execute(id, "say /trade");
        case 2: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowSettingsMenu(id)
{
    new menu = menu_create("\yPODESAVANJA^n\dCrosshair, HUD i zvuk", "SettingsHandler");

    menu_additem(menu, "\wCrosshair \d- native, poravnat sa metcima", "0");
    menu_additem(menu, "\wPostavke \d- ruka, FOV, flash", "1");
    menu_additem(menu, "\wZvukovi \d- hitmarker, kill confirm", "2");
    menu_additem(menu, "\wHUD \d- killfeed, damage report", "3");
    menu_additem(menu, "\wSpray vodic \d- recoil pattern", "4");
    menu_additem(menu, "\wNazad", "5");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public SettingsHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "say /crosshair");
        case 1: cmd_execute(id, "say /postavke");
        case 2: cmd_execute(id, "say /zvukovi");
        case 3: cmd_execute(id, "hud");
        case 4: cmd_execute(id, "say /sprayguide");
        case 5: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowInfoMenu(id)
{
    new menu = menu_create("\yINFO^n\dRezim, pomoc i VIP", "InfoHandler");

    menu_additem(menu, "\wRezim igre \d- classic / DM / retakes", "0");
    menu_additem(menu, "\wDM oruzje \d- izbor loadouta", "1");
    menu_additem(menu, "\wPomoc \d- komande i pravila", "2");
    menu_additem(menu, "\wVIP info \d- beneficije", "3");
    menu_additem(menu, "\wSVIP info \d- beneficije", "4");
    menu_additem(menu, "\wNazad", "5");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public InfoHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "say /rezim");
        case 1: cmd_execute(id, "say /dm");
        case 2: cmd_execute(id, "help");
        case 3: cmd_execute(id, "say /vip");
        case 4: cmd_execute(id, "say /svip");
        case 5: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}

stock ShowAdminMenu(id)
{
    new menu = menu_create("\yADMIN^n\dAMXX administracija", "AdminHandler");

    menu_additem(menu, "\wAdmin meni \d- amx_menu", "0");
    menu_additem(menu, "\wAdmin komande \d- amx_help", "1");
    menu_additem(menu, "\wNazad", "2");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_display(id, menu, 0);
}

public AdminHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
        return PLUGIN_HANDLED;

    switch (item)
    {
        case 0: cmd_execute(id, "amx_menu");
        case 1: cmd_execute(id, "amx_help");
        case 2: ShowMainMenu(id);
    }

    return PLUGIN_HANDLED;
}
