// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO DB Layer — zajednicki MySQL sloj za sve CS:GO pluginove (custom, Gl).
//
// Pre ovoga je 11 pluginova otvaralo SVOJU konekciju (SQL_MakeDbTuple +
// SQL_Connect) — tehnicki dug opisano u docs/ARHITEKTURA.md sekcija 3.
// Sada csgo_db.amxx drzi JEDAN tuple i JEDNU synchronous konekciju koje
// svi dele preko nativa iz csgo_db.inc.
//
// Ponasanje:
//  - tuple se gradi LENJO pri prvom pozivu native-a (uvek posle exec
//    csgo_mod.cfg iz csgo_core-a, pa cvarevi vec imaju prave vrednosti)
//  - synchronous connection se pokusava pri SVAKOM csgo_db_connection()
//    pozivu dok se ne uspostavi — ako MySQL kasni, pluginovi koji se
//    kace kasnije dobiju zivu konekciju (kao pre refactora)
//  - handleovi su vlasnistvo csgo_db.amxx — pozivaoci NIKAKO ne zovu
//    SQL_FreeHandle na njima; oslobadjanje je u plugin_end

#include <amxmodx>
#include <sqlx>

// NAPOMENA: bez #pragma library — AMXX je tretira kao module-library
// (trazi je u modules.ini) i odbija da ucita plugin. Redosled ucitavanja
// se resava kroz plugins.ini (csgo_db.amxx je prvi), kao za csgomod natives.

#define PLUGIN	"CS:GO DB Layer"
#define AUTHOR	"Gl"

new Handle:g_Tuple = Empty_Handle, Handle:g_Connection = Empty_Handle, bool:g_ErrorLogged;

public plugin_init()
{
	register_plugin(PLUGIN, "1.0.0", AUTHOR);
}

public plugin_natives()
{
	register_native("csgo_db_sql", "_csgo_db_sql");
	register_native("csgo_db_connection", "_csgo_db_connection");
	register_native("csgo_db_rebuild_tuple", "native_rebuild_tuple");
}

ensure_tuple()
{
	if (g_Tuple != Empty_Handle) return;

	new host[64], user[64], pass[64], db[64];

	get_cvar_string("csgo_sql_host", host, charsmax(host));
	get_cvar_string("csgo_sql_user", user, charsmax(user));
	get_cvar_string("csgo_sql_pass", pass, charsmax(pass));
	get_cvar_string("csgo_sql_db", db, charsmax(db));

	// Security warning for insecure defaults (root/no password)
	// In production, secret.cfg MUST override these with proper credentials
	if (equal(user, "root") && (strlen(pass) == 0 || equal(pass, "password"))) {
		log_to_file("csgo-error.log", "[CS:GO DB] WARNING: Using insecure default credentials (root/no password). For production, create secret.cfg with dedicated DB user!");
		// Don't fail here - allow tuple creation, connection will fail later if needed
	}

	g_Tuple = SQL_MakeDbTuple(host, user, pass, db);
}

public _csgo_db_sql(plugin, params)
{
	ensure_tuple();

	return _:g_Tuple;
}

public _csgo_db_connection(plugin, params)
{
	ensure_tuple();

	// Custom (Gl): ako je MySQL u medjuvremenu restartovan, stari handle je
	// mrtav ali i dalje != Empty_Handle — bez ovog ping-a svi sync upiti bi
	// zauvek padali. Ping je jeftin i zove se samo pri init-u/trade commit-u.
	if (g_Connection != Empty_Handle && !db_ping()) {
		SQL_FreeHandle(g_Connection);

		g_Connection = Empty_Handle;
	}

	if (g_Connection == Empty_Handle) {
		new error[256], errorNum;

		g_Connection = SQL_Connect(g_Tuple, errorNum, error, charsmax(error));

		if (errorNum) {
			// loguj samo prvi neuspeh da ne spamuje log pri svakom retry-ju
			if (!g_ErrorLogged) {
				log_to_file("csgo-error.log", "[CS:GO DB] Shared connection error: %s (%i)", error, errorNum);

				g_ErrorLogged = true;
			}
		} else {
			g_ErrorLogged = false;
		}
	}

	return _:g_Connection;
}

// Custom (Gl): Force rebuild of DB tuple after config exec (csgo_mod.cfg + secret.cfg)
// Poziva se iz csgo_core plugin_cfg nakon exec configova.
public native_rebuild_tuple()
{
	// Oslobodi stari tuple ako postoji
	if (g_Tuple != Empty_Handle) {
		SQL_FreeHandle(g_Tuple);
		g_Tuple = Empty_Handle;
	}

	// Oslobodi staru konekciju
	if (g_Connection != Empty_Handle) {
		SQL_FreeHandle(g_Connection);
		g_Connection = Empty_Handle;
	}

	g_ErrorLogged = false;

	// Ponovo ucita cvars i napravi novi tuple
	ensure_tuple();

	log_to_file("csgo-error.log", "[CS:GO DB] Tuple rebuilt after config reload");

	return 1;
}

stock bool:db_ping()
{
	new Handle:query = SQL_PrepareQuery(g_Connection, "SELECT 1;");

	if (query == Empty_Handle) return false;

	new bool:ok = bool:SQL_Execute(query);

	SQL_FreeHandle(query);

	return ok;
}

public plugin_end()
{
	// Handleovi su vlasnistvo ovog plugina; AMXX ih automatski oslobadja pri
	// unload-u. Ne oslobadjati ih rucno: csgo_db je prvi u plugins.ini, pa bi
	// plugin_end mogao da unisti tuple/connection dok drugi pluginovi jos rade
	// (npr. save na kraju mape).
}
