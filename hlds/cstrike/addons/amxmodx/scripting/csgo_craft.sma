#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <sqlx>
#include <csgomod>
#include <csgo_data>

#define PLUGIN "CS:GO Crafting & Scraps"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// Custom (Gl): Scrap valuta, crafting skinova iz scrapova i Trade-Up
// ugovor (10 skinova istog rariteta -> 1 iz sledeceg).

#define RARITY_UNCOMMON        2
#define RARITY_RARE            3
#define RARITY_MYTHICAL        4
#define RARITY_LEGENDARY       5
#define RARITY_ANCIENT         6
#define RARITY_EXCEEDINGLY_RARE 7
#define RARITY_IMMORTAL        8

#define CRAFT_MENU_MAIN    0
#define CRAFT_MENU_SCRAP   1
#define CRAFT_MENU_BUILD   2
#define CRAFT_MENU_TRADEUP 3

#define TRADEUP_INPUTS 10

enum _:craftInfo { bool:LOADED, SCRAPS, bool:IN_MENU }

enum _:skinConfigInfo { SC_NAME[64], SC_WEAPON[32], SC_RARITY }

new playerData[MAX_PLAYERS + 1][craftInfo], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	playerSafeName[MAX_PLAYERS + 1][64], Array:skinConfigs, Handle:sql, bool:sqlConnected, saveType, craftEnabled,
	saveTypePointer;

// Trade-up stanje po igracu
new g_tradeInputs[MAX_PLAYERS + 1][TRADEUP_INPUTS];
new g_tradeCount[MAX_PLAYERS + 1];
new g_tradeWeapon[MAX_PLAYERS + 1][32];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    saveTypePointer = get_cvar_pointer("csgo_save_type");
    bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
    bind_pcvar_num(create_cvar("csgo_craft_enabled", "1"), craftEnabled);

    register_clcmd("say /craft", "cmd_craft", 0, "- scrap / craft / trade-up meni");
    register_clcmd("say /skrap", "cmd_craft", 0, "- scrap / craft / trade-up meni");
    register_clcmd("say /tradeup", "cmd_tradeup", 0, "- trade-up ugovor");

    register_native("csgo_get_scrap", "_csgo_get_scrap", 1);
    register_native("csgo_add_scrap", "_csgo_add_scrap", 1);
    register_native("csgo_set_scrap", "_csgo_set_scrap", 1);

    register_logevent("ev_round_end", 2, "1=Round_End");
}

public plugin_natives()
{
}

public plugin_cfg()
{
    skinConfigs = ArrayCreate(skinConfigInfo);

    set_task(0.1, "sql_init");
    set_task(0.5, "load_skins_config");
}

public load_skins_config()
{
    new file[128], lineData[256], tempValue[5][128], skin[skinConfigInfo], section[32];

    get_localinfo("amxx_configsdir", file, charsmax(file));
    format(file, charsmax(file), "%s/csgo_skins.ini", file);

    if (!file_exists(file))
    {
        log_to_file("csgo-error.log", "[CS:GO Craft] Nema csgo_skins.ini!");
        return;
    }

    new fileOpen = fopen(file, "r");

    while (!feof(fileOpen))
    {
        fgets(fileOpen, lineData, charsmax(lineData));
        trim(lineData);

        if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == EOS) continue;

        // [SEKCIJA] = oruzje
        if (lineData[0] == '[')
        {
            copy(section, charsmax(section), lineData[1]);
            replace(section, charsmax(section), "]", "");

            continue;
        }

        // SKINS_PATHS= direktiva — nije skin
        if (containi(lineData, "SKINS_PATHS") > -1) continue;

        parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
            tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

        formatex(skin[SC_NAME], charsmax(skin[SC_NAME]), tempValue[0]);
        copy(skin[SC_WEAPON], charsmax(skin[SC_WEAPON]), section);
        skin[SC_RARITY] = str_to_num(tempValue[4]);

        // knife tier nikad ispod Exceedingly Rare
        if (equal(skin[SC_WEAPON], "KNIFE") && skin[SC_RARITY] < RARITY_EXCEEDINGLY_RARE)
            skin[SC_RARITY] = RARITY_EXCEEDINGLY_RARE;

        ArrayPushArray(skinConfigs, skin);
    }

    fclose(fileOpen);

    log_amx("[CS:GO Craft] Ucitano %i skinova (rarity mapa).", ArraySize(skinConfigs));
}

public sql_init()
{
	// Custom (Gl): koristi deljeni csgo_data.inc sloj (cd_sql_init)
	new queryData[192];

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_scraps` (name VARCHAR(64), steamid VARCHAR(35), scraps INT NOT NULL DEFAULT 0, PRIMARY KEY(name, steamid));");

	cd_sql_init(sql, queryData, "[CS:GO Craft]");

	sqlConnected = true;
}

public client_putinserver(id)
{
    playerData[id][LOADED] = false;
    playerData[id][SCRAPS] = 0;
    playerData[id][IN_MENU] = false;

    if (is_user_hltv(id) || is_user_bot(id)) return;

    get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
    get_user_name(id, playerName[id], charsmax(playerName[]));
    mysql_escape_string(playerName[id], playerSafeName[id], charsmax(playerSafeName[]));

    load_scraps(id);
}

load_scraps(id)
{
    if (!sqlConnected)
    {
        set_task(1.0, "load_scraps", id);
        return;
    }

    new queryData[256], tempId[1];

    tempId[0] = id;

    new where[128];

    cd_where(where, charsmax(where), playerSafeName[id], playerSteamId[id], saveType);

    formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_scraps` WHERE %s LIMIT 1;", where);

    SQL_ThreadQuery(sql, "load_scraps_handle", queryData, tempId, sizeof(tempId));
}

public load_scraps_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
    new id = tempId[0];

    // Custom (Gl): async moze stici posle disconnecta
    if (!is_user_connected(id)) return;

    if (failState)
    {
        log_to_file("csgo-error.log", "[CS:GO Craft] SQL Error (scraps): %s (%d)", error, errorNum);
        set_task(1.0, "load_scraps", id);
        return;
    }

    if (SQL_MoreResults(query))
    {
        playerData[id][SCRAPS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "scraps"));
    }
    else
    {
        new queryData[192];

        formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_scraps` (name, steamid) VALUES (^"%s^", ^"%s^");", playerSafeName[id], playerSteamId[id]);

        SQL_ThreadQuery(sql, "ignore_handle", queryData);
    }

    playerData[id][LOADED] = true;
}

save_scraps(id)
{
    if (!sqlConnected || !is_user_connected(id)) return;

    new queryData[192];

    new where[128];

    cd_where(where, charsmax(where), playerSafeName[id], playerSteamId[id], saveType);

    formatex(queryData, charsmax(queryData), "UPDATE `csgo_scraps` SET scraps = %i WHERE %s;", playerData[id][SCRAPS], where);

    SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
    if (failState)
    {
        if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Craft] Could not connect to SQL database. [%d] %s", errorNum, error);
        else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Craft] Query failed. [%d] %s", errorNum, error);
    }

    return PLUGIN_CONTINUE;
}

// ---------- Nativi (za daily/levels module) ----------
public _csgo_get_scrap(id)
{
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id)) return 0;

    return playerData[id][SCRAPS];
}

public _csgo_add_scrap(id, amount)
{
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || is_user_bot(id)) return 0;

    playerData[id][SCRAPS] = (playerData[id][SCRAPS] + amount > 0) ? (playerData[id][SCRAPS] + amount) : 0;

    save_scraps(id);

    return playerData[id][SCRAPS];
}

public _csgo_set_scrap(id, amount)
{
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || is_user_bot(id) || amount < 0) return 0;

    playerData[id][SCRAPS] = amount;

    save_scraps(id);

    return playerData[id][SCRAPS];
}

// ---------- Helperi ----------
stock scrap_cost(rarity)
{
    if (rarity == RARITY_UNCOMMON) return 4;
    if (rarity == RARITY_RARE) return 8;
    if (rarity == RARITY_MYTHICAL) return 16;
    if (rarity == RARITY_LEGENDARY) return 32;
    if (rarity == RARITY_ANCIENT) return 48;
    if (rarity == RARITY_EXCEEDINGLY_RARE) return 80;
    if (rarity == RARITY_IMMORTAL) return 160;

    return 2;   // common
}

stock rarity_name(rarity, output[], len)
{
    switch (rarity)
    {
        case RARITY_UNCOMMON: formatex(output, len, "Uncommon");
        case RARITY_RARE: formatex(output, len, "Rare");
        case RARITY_MYTHICAL: formatex(output, len, "Mythical");
        case RARITY_LEGENDARY: formatex(output, len, "Legendary");
        case RARITY_ANCIENT: formatex(output, len, "Ancient");
        case RARITY_EXCEEDINGLY_RARE: formatex(output, len, "Exceedingly Rare");
        case RARITY_IMMORTAL: formatex(output, len, "Immortal");
        default: formatex(output, len, "Common");
    }
}

stock next_rarity(rarity)
{
    if (rarity == RARITY_IMMORTAL || rarity == RARITY_EXCEEDINGLY_RARE) return RARITY_IMMORTAL;

    return rarity + 1;
}

// ---------- Meniji ----------
public cmd_craft(id)
{
    if (!craftEnabled || !is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

    show_craft_main(id);
    return PLUGIN_HANDLED;
}

show_craft_main(id)
{
    new title[64];

    formatex(title, charsmax(title), "CS:GO Craft\nScraps: %d", playerData[id][SCRAPS]);
    new menu = menu_create(title, "craft_main_handle");

    menu_additem(menu, "\wRastavi skin \y(dobijas scrapove)", "0");
    menu_additem(menu, "\wIskraftuj skin \y(trosis scrapove)", "1");
    menu_additem(menu, "\wTrade-Up ugovor \y(10 -> 1)", "2");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

public craft_main_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[4], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);

    switch (choice)
    {
        case 0: show_scrap_list(id);
        case 1: show_craft_list(id);
        case 2: cmd_tradeup(id);
    }

    return PLUGIN_HANDLED;
}

// ---------- SCRAP (rastavljanje skinova) ----------
show_scrap_list(id)
{
    // ucitavamo inventar iz csgo_skins (read-only tabela csgo_core-a)
    new queryData[256], tempId[1];

    tempId[0] = id;

    switch (saveType) {
        case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE name = ^"%s^";", playerSafeName[id]);
        case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE steamid = ^"%s^";", playerSteamId[id]);
    }

    playerData[id][IN_MENU] = true;

    SQL_ThreadQuery(sql, "scrap_list_sql", queryData, tempId, sizeof(tempId));
}

public scrap_list_sql(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
    new id = tempId[0];

    if (!is_user_connected(id)) return;

    if (failState) { log_to_file("csgo-error.log", "[CS:GO Craft] SQL Error: %s (%d)", error, errorNum); return; }

    new weaponCol[35], skinCol[64], title[64], menu;

    formatex(title, charsmax(title), "Rastavi skin — Scraps: %d", playerData[id][SCRAPS]);
    menu = menu_create(title, "scrap_list_handle");

    new bool:any = false;

    while (SQL_MoreResults(query))
    {
        SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skinCol, charsmax(skinCol));
        SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weaponCol, charsmax(weaponCol));

        // ACTIVE redovi nisu inventar
        if (containi(weaponCol, "ACTIVE") > -1) { SQL_NextRow(query); continue; }

        // Koristi core API za pronalazenje skin indeksa i rariteta
        new skinId = csgo_find_skin(weaponCol, skinCol);
        if (skinId < 0) { SQL_NextRow(query); continue; }

        new rarity = csgo_get_skin_rarity(skinId);
        if (rarity <= 0) { SQL_NextRow(query); continue; }

        new rarityTxt[24], displayData[128], itemData[128];

        rarity_name(rarity, rarityTxt, charsmax(rarityTxt));

        // display: naziv + raritet + cena u scrapu; data: "skin|weapon"
        formatex(displayData, charsmax(displayData), "%s \r[%s] \w-> %d scrap", skinCol, rarityTxt, scrap_cost(rarity));
        formatex(itemData, charsmax(itemData), "%s|%s", skinCol, weaponCol);

        menu_additem(menu, displayData, itemData);

        any = true;

        SQL_NextRow(query);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    if (!any)
        client_print_color(id, print_chat, "%s Nemas skinova za rastavljanje.", CHAT_PREFIX);

    menu_display(id, menu);
}

public scrap_list_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[128], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    // data = "skin|weapon"
    new skinName[64], weapon[35], pos;

    pos = contain(data, "|");

    if (pos < 0) return PLUGIN_HANDLED;

    copy(skinName, charsmax(skinName), data);
    skinName[pos] = EOS;
    copy(weapon, charsmax(weapon), data[pos + 1]);

    // Koristi core API za pronalazenje skin indeksa
    new skinId = csgo_find_skin(weapon, skinName);
    if (skinId < 0)
    {
        client_print_color(id, print_chat, "%s Skin nije prepoznat.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // Dohvati raritet iz core-a
    new rarity = csgo_get_skin_rarity(skinId);

    if (rarity <= 0)
    {
        client_print_color(id, print_chat, "%s Skin nije prepoznat.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // obavesti + izvrsi - proveri da li je skin uklonjen pre nego dodas scrapove
    new cost = scrap_cost(rarity);
    if (!csgo_remove_skin(id, skinId)) {
        client_print_color(id, print_chat, "%s Skin nije uklonjen.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }
    _csgo_add_scrap(id, cost);

    client_print_color(id, print_chat, "%s Rastavljen ^3%s^1 za ^3%d^1 scrapova (ukupno: %d).",
        CHAT_PREFIX, skinName, cost, playerData[id][SCRAPS]);

    return PLUGIN_HANDLED;
}

// ---------- CRAFT (skapljanje skinova) ----------
show_craft_list(id)
{
    new menuData[256], title[64], menu;

    formatex(title, charsmax(title), "Iskraftuj skin — Scraps: %d", playerData[id][SCRAPS]);
    menu = menu_create(title, "craft_list_handle");

    new skin[skinConfigInfo], rarityTxt[24];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (skin[SC_RARITY] == RARITY_IMMORTAL) continue;   // nozevi/rukavice se ne krefetuju

        rarity_name(skin[SC_RARITY], rarityTxt, charsmax(rarityTxt));

        formatex(menuData, charsmax(menuData), "%s \r[%s] \w- %d scrap", skin[SC_NAME], rarityTxt, scrap_cost(skin[SC_RARITY]) * 4);

        new num[12];
        num_to_str(i, num, charsmax(num));

        menu_additem(menu, menuData, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

public craft_list_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new configId = str_to_num(data);
    new skin[skinConfigInfo];

    if (configId < 0 || configId >= ArraySize(skinConfigs)) return PLUGIN_HANDLED;

    ArrayGetArray(skinConfigs, configId, skin);

    new cost = scrap_cost(skin[SC_RARITY]) * 4;

    if (playerData[id][SCRAPS] < cost)
    {
        client_print_color(id, print_chat, "%s Nemas dovoljno scrapova (treba %d, imas %d).", CHAT_PREFIX, cost, playerData[id][SCRAPS]);
        return PLUGIN_HANDLED;
    }

    // Mapiraj skinConfigs index -> core skins index preko native-a
    new coreSkinId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
    if (coreSkinId < 0) {
        client_print_color(id, print_chat, "%s Skin nije prepoznat u core-u.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    playerData[id][SCRAPS] -= cost;
    save_scraps(id);

    csgo_give_skin(id, coreSkinId);

    // Test: provera indeksa skinova (privremeno)
    new coreSkinName[64];
    csgo_get_skin_name(id, coreSkinId, coreSkinName, charsmax(coreSkinName));
    if (!equal(coreSkinName, skin[SC_NAME]))
        log_to_file("csgo-craft.log", "[INDEX MISMATCH] craft: skinConfigs[%d]=%s vs core=%s", configId, skin[SC_NAME], coreSkinName);

    client_print_color(id, print_chat, "%s Iskraftovan ^3%s^1 za ^3%d^1 scrapova (ostalo: %d).",
        CHAT_PREFIX, skin[SC_NAME], cost, playerData[id][SCRAPS]);

    return PLUGIN_HANDLED;
}

// ---------- TRADE-UP ----------
public cmd_tradeup(id)
{
    if (!craftEnabled || !is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

    g_tradeCount[id] = 0;
    g_tradeWeapon[id] = "";

    new title[64];

    formatex(title, charsmax(title), "Trade-Up — dodaj 10 skinova istog rariteta\nDodato: %d / %d", g_tradeCount[id], TRADEUP_INPUTS);

    new menu = menu_create(title, "tradeup_weapon_handle");

    // ponudjujemo sve oruzja iz config mape
    new weaponShort[16];

    new skin[skinConfigInfo];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        copy(weaponShort, charsmax(weaponShort), skin[SC_WEAPON]);

        // jedinstveno po imenu oruzja
        new bool:dup = false;

        for (new j = 0; j < i; j++)
        {
            new prev[skinConfigInfo];

            ArrayGetArray(skinConfigs, j, prev);

            if (equal(weaponShort, prev[SC_WEAPON])) { dup = true; break; }
        }

        if (dup) continue;

        new num[12];

        num_to_str(i, num, charsmax(num));
        menu_additem(menu, weaponShort, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);

    return PLUGIN_HANDLED;
}

public tradeup_weapon_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    copy(g_tradeWeapon[id], charsmax(g_tradeWeapon[]), name);

    show_tradeup_skins(id, str_to_num(data));

    return PLUGIN_HANDLED;
}

show_tradeup_skins(id, firstSkinId)
{
    new title[96], menu;

    formatex(title, charsmax(title), "Trade-Up %s — %d/%d\nIzaberi skinove istog rariteta", g_tradeWeapon[id], g_tradeCount[id], TRADEUP_INPUTS);
    menu = menu_create(title, "tradeup_skins_handle");

    // prikazujemo skinove tog oruzja iz config mape
    new skin[skinConfigInfo], rarityTxt[24], displayData[128];

    for (new i = firstSkinId; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (!equali(skin[SC_WEAPON], g_tradeWeapon[id])) continue;

        rarity_name(skin[SC_RARITY], rarityTxt, charsmax(rarityTxt));

        new chosen = is_trade_input(id, i);

        formatex(displayData, charsmax(displayData), "%s \r[%s]%s", skin[SC_NAME], rarityTxt, chosen ? " \w[DODATO]" : "");

        new num[12];

        num_to_str(i, num, charsmax(num));
        menu_additem(menu, displayData, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

stock bool:is_trade_input(id, coreSkinId)
{
    for (new i = 0; i < g_tradeCount[id]; i++)
        if (g_tradeInputs[id][i] == coreSkinId) return true;

    return false;
}

public tradeup_skins_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new configId = str_to_num(data);
    new skin[skinConfigInfo];

    if (configId < 0 || configId >= ArraySize(skinConfigs)) return PLUGIN_HANDLED;

    ArrayGetArray(skinConfigs, configId, skin);

    // Mapiraj na core skin index
    new coreSkinId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
    if (coreSkinId < 0) {
        client_print_color(id, print_chat, "%s Skin nije prepoznat u core-u.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // vec dodat? ukloni
    for (new i = 0; i < g_tradeCount[id]; i++)
    {
        if (g_tradeInputs[id][i] == coreSkinId)
        {
            for (new j = i; j < g_tradeCount[id] - 1; j++)
                g_tradeInputs[id][j] = g_tradeInputs[id][j + 1];

            g_tradeCount[id]--;

            show_tradeup_skins(id, first_skin_of_weapon(g_tradeWeapon[id]));
            return PLUGIN_HANDLED;
        }
    }

    if (g_tradeCount[id] >= TRADEUP_INPUTS)
    {
        client_print_color(id, print_chat, "%s Vec imas %d skinova — potvrdi ili ukloni.", CHAT_PREFIX, TRADEUP_INPUTS);
        return PLUGIN_HANDLED;
    }

    // vlasnistvo se proverava SQL-om u execute sklopu; ovde samo dodajemo
    g_tradeInputs[id][g_tradeCount[id]] = coreSkinId;
    g_tradeCount[id]++;

    if (g_tradeCount[id] >= TRADEUP_INPUTS)
    {
        // pun set — izvrsi odmah
        execute_tradeup(id);
        return PLUGIN_HANDLED;
    }

    show_tradeup_skins(id, first_skin_of_weapon(g_tradeWeapon[id]));

    return PLUGIN_HANDLED;
}

// Vraca prvi core skin index za dato oruzje
stock first_skin_of_weapon(const weapon[])
{
    new skin[skinConfigInfo];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (equali(skin[SC_WEAPON], weapon)) {
            new coreId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
            if (coreId >= 0) return coreId;
        }
    }

    return -1;
}

execute_tradeup(id)
{
    // 1) svi unosi moraju biti istog rariteta
    new skin[skinConfigInfo], inputRarity = -1;

    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        if (g_tradeInputs[id][i] < 0 || g_tradeInputs[id][i] >= ArraySize(skinConfigs))
        {
            client_print_color(id, print_chat, "%s Trade-up neuspesan (nevazeci skin).", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }

        ArrayGetArray(skinConfigs, g_tradeInputs[id][i], skin);

        if (inputRarity < 0) inputRarity = skin[SC_RARITY];

        if (skin[SC_RARITY] != inputRarity)
        {
            client_print_color(id, print_chat, "%s Svi skinovi moraju biti istog rariteta!", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }
    }

    // nozevi/rukavice (Immortal) ne ulaze
    if (inputRarity == RARITY_IMMORTAL)
    {
        client_print_color(id, print_chat, "%s Immortal skinovi ne ulaze u trade-up.", CHAT_PREFIX);
        g_tradeCount[id] = 0;
        return;
    }

    // 2) Prvo izaberi izlazni skin i proveri da postoji
    new targetRarity = next_rarity(inputRarity);

    new candidates[64], count = 0;

    for (new i = 0; i < ArraySize(skinConfigs) && count < 64; i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (skin[SC_RARITY] == targetRarity && !equali(skin[SC_WEAPON], "KNIFE"))
            candidates[count++] = i;
    }

    if (!count)
    {
        client_print_color(id, print_chat, "%s Nema ciljnih skinova za trade-up.", CHAT_PREFIX);
        g_tradeCount[id] = 0;
        return;
    }

    new outId = candidates[random(count)];
    ArrayGetArray(skinConfigs, outId, skin);

    // 3) Za svaki ulazni skin prebroj koliko treba i proveri csgo_get_skin_count
    new needed[128]; // skinId -> count needed
    for (new i = 0; i < 128; i++) needed[i] = 0;

    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        needed[g_tradeInputs[id][i]]++;
    }

    // Proveri vlasnistvo pre bilo kakvog uklanjanja
    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        new skinId = g_tradeInputs[id][i];
        if (csgo_get_skin_count(id, skinId) < needed[skinId])
        {
            client_print_color(id, print_chat, "%s Nemas dovoljno kopija skinova za trade-up.", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }
    }

    // 4) Tek sad ukloni ulaze i daj izlaz
    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        if (!csgo_remove_skin(id, g_tradeInputs[id][i]))
        {
            // Ovo ne bi trebalo da se desi jer smo proverili gore, ali za svaki slucaj
            client_print_color(id, print_chat, "%s Greska pri uklanjanju skinova — trade-up otkazan.", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }
    }

    csgo_give_skin(id, outId);

    // Test: provera indeksa skinova (privremeno)
    new coreSkinName[64];
    csgo_get_skin_name(id, outId, coreSkinName, charsmax(coreSkinName));
    if (!equal(coreSkinName, skin[SC_NAME]))
        log_to_file("csgo-craft.log", "[INDEX MISMATCH] tradeup: skinConfigs[%d]=%s vs core=%s", outId, skin[SC_NAME], coreSkinName);

    // StatTrak: 10% sansa (provera da li su svi ulazi bili ST - za sad jednostavan roll)
    if (random_num(1, 100) <= 10)
        csgo_mark_skin_stattrak(id, outId);

    new rarityTxt[24];
    rarity_name(targetRarity, rarityTxt, charsmax(rarityTxt));

    client_print_color(id, print_chat, "%s TRADE-UP: ^3%s^1 \r[%s]^1",
        CHAT_PREFIX, skin[SC_NAME], rarityTxt);

    log_to_file("csgo-craft.log", "Trade-up: igrac %s napravio %s (%s)", playerName[id], skin[SC_NAME], rarityTxt);

    g_tradeCount[id] = 0;
}

// ---------- Round end sacuvaj ----------
public ev_round_end()
{
    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        if (!is_user_connected(i) || is_user_bot(i)) continue;

        if (playerData[i][LOADED]) save_scraps(i);
    }

    return PLUGIN_CONTINUE;
}

public client_disconnected(id)
{
    remove_task(id);

    if (playerData[id][LOADED] && is_user_connected(id) == 0) save_scraps(id);
}