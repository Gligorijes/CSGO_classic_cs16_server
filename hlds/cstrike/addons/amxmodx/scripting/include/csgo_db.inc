#if defined _csgo_db_included
  #endinput
#endif
#define _csgo_db_included

// NAPOMENA: bez #pragma reqlib — AMXX je tretira kao module-library (trazi
// je u modules.ini) i odbija da ucita plugin koji je koristi ("Module/Library
// required"). csgo_db.amxx mora biti PRVI u plugins.ini (vec jeste),
// isti pattern kao csgomod.inc natives iz csgo_core.amxx.

/**
 * csgo_db.inc — zajednicki DB sloj za sve CS:GO pluginove (csgo_db.amxx).
 *
 * Custom (Gl): umesto da svaki plugin sam cita csgo_sql_* cvareve i zove
 * SQL_MakeDbTuple/SQL_Connect, svi dele JEDAN tuple i JEDNU konekciju.
 * Uklanja 11 dupliranih konekcija (docs/ARHITEKTURA.md, sekcija 3).
 *
 * PRAVILA:
 *  - handleove NE OSLOBADJATI (SQL_FreeHandle) — vlasnik je csgo_db.amxx!
 *  - za async upite: SQL_ThreadQuery(csgo_db_sql(), "handler", ...)
 *  - za boot-time CREATE TABLE: SQL_PrepareQuery(csgo_db_connection(), ...)
 *  - csgo_db.amxx mora biti ucitan (prvi u plugins.ini)
 */

/**
 * Vraca deljeni DB tuple (za SQL_ThreadQuery).
 * Tuple su samo parametri konekcije — uvek validan nakon prvog poziva.
 *
 * @return          Handle tuple-a
 */
native Handle:csgo_db_sql();

/**
 * Vraca deljenu synchronous konekciju (za SQL_PrepareQuery).
 * Ako MySQL nije dostupan vraca Empty_Handle — UVEK proveravati!
 * Sledeci poziv ponovo pokusava konekciju (retry dok MySQL ne dodje).
 *
 * @return          Handle konekcije ili Empty_Handle
 */
native Handle:csgo_db_connection();
