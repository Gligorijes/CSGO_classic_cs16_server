// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <fakemeta_util>
#include <xs>
#include <csgomod>

#define PLUGIN "CS:GO Weapon Physics"
#define AUTHOR "O'Zone & Nomexous"

new const persistent[][] = { "armoury_entity" };
new const spawnable[][] = { "weaponbox", "item_thighpack" };

// custom (Gl): kes shootable entiteta — FM_TraceLine je vruci forward; pre nego
// sto pozove engine FindEntityInSphere/TraceModel, proveri se blizina float
// matematikom po osvezenom kesu (2.5 Hz). Traceline se NE menja, samo se
// preskace kada nista shootable nije blizu krajnje tacke metka.
#define SHOOTABLE_CACHE 160
#define SHOOTABLE_MARGIN 28.0
#define SHOOTABLE_MARGIN_SQ 784.0 // 28.0^2 — poredjenje bez sqrt (brze u TraceLine hot path-u)

new Float:g_shootableCache[SHOOTABLE_CACHE][3];
new g_shootableCount;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	register_event("HLTV", "restart", "a", "1=0", "2=0");

	register_forward(FM_TraceLine, "forward_traceline", 1);

	for (new i = 0; i < sizeof persistent; i++) {
		RegisterHam(Ham_Spawn, persistent[i], "spawn_persistent_item", 1);
		RegisterHam(Ham_Touch, persistent[i], "touch_item");
		RegisterHam(Ham_TakeDamage, persistent[i], "damage_item");
		RegisterHam(Ham_TraceAttack, persistent[i], "shoot_item");
	}

	for (new i = 0; i < sizeof spawnable; i++) {
		RegisterHam(Ham_Spawn, spawnable[i], "spawn_item", 1);
		RegisterHam(Ham_Touch, spawnable[i], "touch_item");
		RegisterHam(Ham_TakeDamage, spawnable[i], "damage_item");
		RegisterHam(Ham_TraceAttack, spawnable[i], "shoot_item");
	}

	RefreshShootableCache();
	set_task(0.4, "TaskRefreshShootableCache", .flags = "b");
}

public TaskRefreshShootableCache()
{
	RefreshShootableCache();
}

RefreshShootableCache()
{
	g_shootableCount = 0;

	for (new i = 0; i < sizeof persistent; i++) {
		new entity = 0;

		while ((entity = engfunc(EngFunc_FindEntityByString, entity, "classname", persistent[i])) && g_shootableCount < SHOOTABLE_CACHE) {
			pev(entity, pev_origin, g_shootableCache[g_shootableCount++]);
		}
	}

	for (new i = 0; i < sizeof spawnable; i++) {
		new entity = 0;

		while ((entity = engfunc(EngFunc_FindEntityByString, entity, "classname", spawnable[i])) && g_shootableCount < SHOOTABLE_CACHE) {
			pev(entity, pev_origin, g_shootableCache[g_shootableCount++]);
		}
	}
}

bool:ShootableNear(const Float:endPoint[3])
{
	static Float:dx, Float:dy, Float:dz;

	for (new i = 0; i < g_shootableCount; i++) {
		dx = endPoint[0] - g_shootableCache[i][0];
		dy = endPoint[1] - g_shootableCache[i][1];
		dz = endPoint[2] - g_shootableCache[i][2];

		if (dx * dx + dy * dy + dz * dz <= SHOOTABLE_MARGIN_SQ) {
			return true;
		}
	}

	return false;
}

public restart()
{
	for (new i; i < sizeof persistent; i++) {
		new entity;

		while ((entity = engfunc(EngFunc_FindEntityByString, entity, "classname", persistent[i]))) {
			static Float:origin[3], Float:angles[3];

			pev(entity, pev_vuser1, origin);
			pev(entity, pev_vuser2, angles);
			set_pev(entity, pev_angles, angles);
			set_pev(entity, pev_avelocity, Float:{0.0, 0.0, 0.0});
			engfunc(EngFunc_SetOrigin, entity, origin);
			engfunc(EngFunc_DropToFloor, entity);
		}
	}
}

public spawn_item(entity)
{
	if (!pev_valid(entity)) return HAM_IGNORED;

	static className[32];

	pev(entity, pev_classname, className, charsmax(className));

	set_pev(entity, pev_movetype, MOVETYPE_BOUNCE);
	set_pev(entity, pev_takedamage, DAMAGE_YES);
	set_pev(entity, pev_health, 100.0);

	return HAM_IGNORED;
}

public spawn_persistent_item(entity)
{
	if (!pev_valid(entity)) return HAM_IGNORED;

	set_pev(entity, pev_movetype, MOVETYPE_BOUNCE);
	set_pev(entity, pev_takedamage, DAMAGE_YES);
	set_pev(entity, pev_health, 100.0);

	new Float:origin[3], Float:angles[3];

	pev(entity, pev_origin, origin);
	pev(entity, pev_angles, angles);
	set_pev(entity, pev_vuser1, origin);
	set_pev(entity, pev_vuser2, angles);

	return HAM_IGNORED;
}

public damage_item(entity, inflictor, attacker, Float:damage, damagebits)
{
	if (pev(entity, pev_effects) & EF_NODRAW) return HAM_IGNORED;

	static Float:velocity[3], Float:entityOrigin[3], Float:inflictorOrigin[3], Float:temp[3];

	pev(entity, pev_velocity, velocity);
	pev(entity, pev_origin, entityOrigin);
	pev(inflictor, pev_origin, inflictorOrigin);

	xs_vec_sub(entityOrigin, inflictorOrigin, temp);
	xs_vec_normalize(temp, temp);
	xs_vec_mul_scalar(temp, damage, temp);
	xs_vec_mul_scalar(temp, 30.0, temp);
	xs_vec_add(velocity, temp, velocity);

	set_pev(entity, pev_velocity, velocity);

	static Float:avelocity[3];

	avelocity[1] = random_float(-1000.0, 1000.0);

	set_pev(entity, pev_avelocity, avelocity);

	SetHamParamFloat(4, 0.0);

	return HAM_HANDLED;
}

public shoot_item(entity, attacker, Float:damage, Float:direction[3], trace, damagebits)
{
	static Float:endpoint[3], Float:velocity[3];

	get_tr2(trace, TR_vecEndPos, endpoint);

	draw_spark(endpoint);

	pev(entity, pev_velocity, velocity);

	xs_vec_mul_scalar(direction, damage, direction);
	xs_vec_mul_scalar(direction, 15.0, direction);
	xs_vec_add(direction, velocity, velocity);
	set_pev(entity, pev_velocity, velocity);

	return HAM_IGNORED;
}

public touch_item(entity, touched)
{
	if (pev(touched, pev_solid) < SOLID_BBOX || is_user_alive(touched)) return HAM_IGNORED;

	if (fm_get_weaponbox_type(entity) == CSW_C4) {
		set_pev(entity, pev_movetype, MOVETYPE_TOSS);
	}

	if (!is_shootable_entity(entity)) return HAM_IGNORED;

	static Float:velocity[3];

	pev(entity, pev_velocity, velocity);

	if (xs_vec_len(velocity) > 700.0) {
		static Float:origin[3];

		pev(entity, pev_origin, origin);

		origin[0] += random_float(-10.0, 10.0);
		origin[1] += random_float(-10.0, 10.0);
		origin[2] += random_float(-10.0, 10.0);

		draw_spark(origin);

		xs_vec_mul_scalar(velocity, 0.4, velocity);
	} else {
		xs_vec_mul_scalar(velocity, 0.1, velocity);
	}

	set_pev(entity, pev_velocity, velocity);

	return HAM_IGNORED;
}

public forward_traceline(Float:start[3], Float:end[3], conditions, id, trace)
{
	// Custom (Gl): performance optimization - svi early-out-i pre native poziva.
	// TraceLine se poziva mnogo puta po frame-u; najcesci slucaj (nema shootable
	// entiteta u kesu ili nije bullet trace) izlazi bez get_tr2/pev poziva.
	if (!g_shootableCount) return FMRES_IGNORED;

	// Only intercept bullet traces (conditions & 1)
	if (!(conditions & 1)) return FMRES_IGNORED;

	// Non-players / mrtvi igraci ne pucaju
	if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id)) return FMRES_IGNORED;

	static Float:endPoint[3];
	get_tr2(trace, TR_vecEndPos, endPoint);

	// Use cached shootable entities (refreshed at 2.5 Hz), squared distance
	if (!ShootableNear(endPoint)) return FMRES_IGNORED;

	// Don't interfere with traces that already hit a living player
	new pHit = get_tr2(trace, TR_pHit);
	if (pev_valid(pHit) && is_user_alive(pHit)) return FMRES_IGNORED;

	// Only check entities very close to end point (12 units)
	new entity = 0, checked = 0;
	while ((entity = engfunc(EngFunc_FindEntityInSphere, entity, endPoint, 12.0)) && checked < 8) {
		checked++;
		if (is_shootable_entity(entity)) {
			static traceLine;
			engfunc(EngFunc_TraceModel, start, end, HULL_POINT, entity, traceLine);

			if (pev_valid(get_tr2(traceLine, TR_pHit))) {
				static Float:endPoint2[3];
				get_tr2(traceLine, TR_vecEndPos, endPoint2);
				set_tr2(trace, TR_vecEndPos, endPoint2);
				set_tr2(trace, TR_pHit, entity);
				return FMRES_IGNORED;
			}
		}
	}

	return FMRES_IGNORED;
}

public is_shootable_entity(entity)
{
	static className[32];

	pev(entity, pev_classname, className, charsmax(className));

	if (equal(className, "weaponbox") && fm_get_weaponbox_type(entity) == CSW_C4) return false;

	for (new i; i < sizeof spawnable; i++) {
		if (equal(className, spawnable[i])) return true;
	}

	return false;
}

stock draw_spark(Float:origin[3])
{
	message_begin(MSG_ALL, SVC_TEMPENTITY);
	write_byte(TE_SPARKS);
	engfunc(EngFunc_WriteCoord, origin[0]);
	engfunc(EngFunc_WriteCoord, origin[1]);
	engfunc(EngFunc_WriteCoord, origin[2]);
	message_end();
}
