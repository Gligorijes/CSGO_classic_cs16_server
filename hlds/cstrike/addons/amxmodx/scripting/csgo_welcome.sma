// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// CS:GO Welcome Pack - novi igrac (prvi put u csgo_data) dobija startni paket:
// 5.00 EUR + 2 CS:GO Weapon Case + 2 kljuca + 50 scrap.
// ===========================================================================

#include <amxmodx>
#include <cstrike>
#include <csgomod>

native csgo_give_key(id, caseType, count);
native csgo_was_new_account(id);

#define PLUGIN  "CS:GO Welcome Pack"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_WELCOME 7741

new g_pEnabled, g_pMoney, g_pCases, g_pKeys, g_pScrap;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_welcome_enabled", "1");
    g_pMoney   = register_cvar("csgo_welcome_money", "5.0");
    g_pCases   = register_cvar("csgo_welcome_cases", "2");
    g_pKeys    = register_cvar("csgo_welcome_keys", "2");
    g_pScrap   = register_cvar("csgo_welcome_scrap", "50");

    server_print("[CS:GO Welcome Pack] v%s inicijalizovan (5 EUR + 2 kutije + 2 kljuca + 50 scrap)", VERSION);
}

public client_putinserver(id)
{
    if (is_user_bot(id) || is_user_hltv(id))
        return;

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

    if (!get_pcvar_num(g_pEnabled) || !csgo_was_new_account(id))
        return;

    new Float:money = get_pcvar_float(g_pMoney);
    new cases = get_pcvar_num(g_pCases);
    new keys = get_pcvar_num(g_pKeys);
    new scrap = get_pcvar_num(g_pScrap);

    if (money > 0.0)
        csgo_add_money(id, money);

    if (cases > 0)
        csgo_give_case(id, 0, cases);

    if (keys > 0)
        csgo_give_key(id, 0, keys);

    if (scrap > 0)
        csgo_add_scrap(id, scrap);

    client_print_color(id, print_chat, "^4[CS:GO]^1 Dobrodosao! Novi igrac paket: ^3+%.2f EUR, +%d kutije, +%d kljuca, +%d scrap^1.", money, cases, keys, scrap);
    client_print_color(id, print_chat, "^4[CS:GO]^1 Otvori meni sa ^3M^1 ili ukucaj ^3/cases^1 za kutije, ^3/daily^1 za dnevnu nagradu.");

    log_to_file("csgo-welcome.log", "Player %d received welcome pack (%d cases, %d keys, %d scrap, %.2f EUR)", id, cases, keys, scrap, money);
}
