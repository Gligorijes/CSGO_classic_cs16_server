// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_craft — Persistence Module
// Player connect, scraps load/save and scrap natives.

forward load_scraps(id);

public client_putinserver(id)
{
    // Custom (Gl): nova generacija sesije.
    playerSession[id]++;

    playerData[id][LOADED] = false;
    playerData[id][SCRAPS] = 0;
    playerData[id][IN_MENU] = false;

    if (is_user_hltv(id) || is_user_bot(id)) return;

    get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
    get_user_name(id, playerName[id], charsmax(playerName[]));
    mysql_escape_string(playerName[id], playerSafeName[id], charsmax(playerSafeName[]));

    load_scraps(id);
}

public load_scraps(id)
{
    if (!sqlConnected)
    {
        set_task(1.0, "load_scraps", id);
        return;
    }

    new queryData[256], tempId[2];

    tempId[0] = id;
    tempId[1] = playerSession[id];

    new where[128];

    cd_where(where, charsmax(where), playerSafeName[id], playerSteamId[id], saveType);

    formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_scraps` WHERE %s LIMIT 1;", where);

    SQL_ThreadQuery(sql, "load_scraps_handle", queryData, tempId, sizeof(tempId));
}

public load_scraps_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
    new id = tempId[0];

    // Custom (Gl): async moze stici posle disconnecta / novog igraca na slotu
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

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
