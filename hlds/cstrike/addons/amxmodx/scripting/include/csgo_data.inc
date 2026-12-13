#if defined _csgo_data_included
    #endinput
#endif
#define _csgo_data_included

#include <sqlx>
#include <csgo_db>

/**
 * csgo_data.inc — deljeni SQL/utility sloj za custom CS:GO module.
 *
 * Custom (Gl): uklanja duplirani boilerplate iz svakog modula
 * (sql_init pattern, saveType citanje, WHERE gradnja, mysql escape).
 * Od zajednickog DB sloja (csgo_db.amxx) svi moduli dele jedan
 * tuple/connection umesto da svaki otvara svoj.
 */

/**
 * Vraca csgo_save_type vrednost (0 = name, 1 = steamid) sa fallback
 * create_cvar ako core nije jos ucitan — ne bind-uje, samo cita.
 *
 * @return          saveType vrednost
 */
stock cd_save_type()
{
    new pointer = get_cvar_pointer("csgo_save_type");

    return pointer ? get_pcvar_num(pointer) : 0;
}

/**
 * Gradi WHERE klauzu po saveType-u. Primer:
 *   cd_where(where, charsmax(where), safeName, steam, saveType);
 *   -> `name = "Ime"` ili `steamid = "STEAM_0:1:123"`
 *
 * @param output    Izlazni buffer
 * @param len       Velicina buffer-a
 * @param safeName  Vec escape-ovan nick (za SAVE_NAME)
 * @param steam     SteamID (za SAVE_STEAM_ID)
 * @param saveType  Trenutni saveType (cd_save_type)
 */
stock cd_where(output[], len, const safeName[], const steam[], saveType)
{
    if (saveType)
        formatex(output, len, "steamid = ^"%s^"", steam);
    else
        formatex(output, len, "name = ^"%s^"", safeName);
}

/**
 * Escape wrapper za nickove/tj. stringove koji idu u SQL.
 */
stock cd_escape(const source[], dest[], len)
    mysql_escape_string(source, dest, len);

/**
 * Inicijalizuje DB konekciju i izvrsava CREATE TABLE.
 * Poziva se iz sql_init() taska (kao u postoecim pluginima).
 *
 * @param sql           Handle iz modula (out)
 * @param tableCreate   CREATE TABLE IF NOT EXISTS upit
 * @param errorTag      Tag za log greske (npr. "[CS:GO Craft]")
 *
 * @return              true ako je konekcija + tabela OK
 */
stock bool:cd_sql_init(&Handle:sql, const tableCreate[], const errorTag[])
{
    // Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — tuple/connection su
    // vlasnistvo csgo_db plugina, NE oslobadjati ih ovde!
    sql = csgo_db_sql();

    new Handle:connectHandle = csgo_db_connection();

    if (connectHandle == Empty_Handle)
    {
        log_to_file("csgo-error.log", "%s Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)", errorTag);

        return false;
    }

    new Handle:query = SQL_PrepareQuery(connectHandle, tableCreate);

    // Custom (Gl) fix: SQL_PrepareQuery vraca Empty_Handle kada upit ne moze
    // da se pripremi; ranije se takav handle prosledjivao u SQL_Execute i
    // funkcija je uvek vracala true, pa su moduli radili nad nepostojecom
    // tabelom. Sada svaka greska vraca false i pozivalac mora da odlozi init.
    if (query == Empty_Handle)
    {
        log_to_file("csgo-error.log", "%s Init SQL Error: could not prepare table query", errorTag);

        return false;
    }

    if (!SQL_Execute(query))
    {
        new error[256];

        SQL_QueryError(query, error, charsmax(error));

        log_to_file("csgo-error.log", "%s Init SQL Error: %s", errorTag, error);

        SQL_FreeHandle(query);

        return false;
    }

    SQL_FreeHandle(query);

    return true;
}

/**
 * Generic ignore handler za FireQuery greske — moduli ga prosleduju u
 * SQL_ThreadQuery da ne dupliraju isti handler 6 puta.
 */
public cd_ignore_handler(failState, Handle:query, error[], errorNum, data[], dataSize)
{
    if (failState)
    {
        if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO] Could not connect to SQL database. [%d] %s", errorNum, error);
        else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO] Query failed. [%d] %s", errorNum, error);
    }

    return PLUGIN_CONTINUE;
}