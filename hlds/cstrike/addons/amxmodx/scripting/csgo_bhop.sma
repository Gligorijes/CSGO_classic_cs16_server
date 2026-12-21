// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// CS:GO Bunnyhop - FPS-independent bhop:
//   - ReGameDLL sv_autobunnyhopping 1 + sv_enablebunnyhopping 1 (auto re-jump,
//     bez landing-frame/FPS timinga i bez crop-a brzine pri skoku)
//   - ovaj plugin daje fiksni +boost po uspesnom chain hopu (ne zavisi od FPS),
//     uz tvrdi maxspeed cap da visok FPS ne moze da odleti u beskraj.
// ===========================================================================

#include <amxmodx>
#include <fakemeta>

#define PLUGIN  "CS:GO Bunnyhop (FPS-Independent)"
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

new g_pEnabled;
new g_pBoost;
new g_pMaxSpeed;
new g_pMinSpeed;
new g_pChainWindow;

new Float:g_fLastJump[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_bhop_enabled", "1");
    g_pBoost = register_cvar("csgo_bhop_boost", "18.0");
    g_pMaxSpeed = register_cvar("csgo_bhop_maxspeed", "800.0");
    g_pMinSpeed = register_cvar("csgo_bhop_minspeed", "140.0");
    g_pChainWindow = register_cvar("csgo_bhop_chain_window", "1.5");

    register_forward(FM_CmdStart, "FwdCmdStart", 0);
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    // Osiguraj ReGameDLL auto-bhop/enable-bhop i ako game.cfg nije ucitan.
    set_cvar_num("sv_autobunnyhopping", 1);
    set_cvar_num("sv_enablebunnyhopping", 1);

    server_print("[CS:GO Bunnyhop] v%s init (FPS-independent chain boost + ReGameDLL auto-bhop)", VERSION);
}

public client_disconnected(id)
{
    if (id >= 1 && id <= MAX_PLAYERS)
        g_fLastJump[id] = 0.0;
}

public EvDeathMsg()
{
    new victim = read_data(2);

    if (victim >= 1 && victim <= MAX_PLAYERS)
        g_fLastJump[victim] = 0.0;
}

public FwdCmdStart(id, uc_handle, seed)
{
    if (!get_pcvar_num(g_pEnabled) || id < 1 || id > MAX_PLAYERS)
        return FMRES_IGNORED;

    if (!is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return FMRES_IGNORED;

    new flags = pev(id, pev_flags);

    // Samo pravi jump sa zemlje (ne u vazduhu, ne tokom freeze-a)
    if (!(flags & FL_ONGROUND) || (flags & FL_FROZEN))
        return FMRES_IGNORED;

    if (pev(id, pev_movetype) != MOVETYPE_WALK)
        return FMRES_IGNORED;

    if (pev(id, pev_waterlevel) >= 2)
        return FMRES_IGNORED;

    new buttons = get_uc(uc_handle, UC_Buttons);

    if (!(buttons & IN_JUMP))
        return FMRES_IGNORED;

    new Float:now = get_gametime();

    // Debounce: jedan jump = jedan boost (ne zavisimo od broja usercmd-ova/FPS)
    if (now - g_fLastJump[id] < 0.12)
        return FMRES_IGNORED;

    new Float:velocity[3];
    pev(id, pev_velocity, velocity);

    new Float:speed = floatsqroot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);
    new Float:minSpeed = get_pcvar_float(g_pMinSpeed);
    new Float:chainWindow = get_pcvar_float(g_pChainWindow);
    new Float:maxSpeed = get_pcvar_float(g_pMaxSpeed);
    new Float:boost = get_pcvar_float(g_pBoost);

    new bool:chained = (g_fLastJump[id] > 0.0 && now - g_fLastJump[id] <= chainWindow);

    g_fLastJump[id] = now;

    if (speed < minSpeed)
        return FMRES_IGNORED;

    new Float:newSpeed = speed;

    if (chained && boost > 0.0 && speed < maxSpeed)
    {
        newSpeed = speed + boost;

        if (newSpeed > maxSpeed)
            newSpeed = maxSpeed;
    }
    else if (speed > maxSpeed)
    {
        // Tvrdi cap: ni high-FPS strafe ne moze preko csgo_bhop_maxspeed
        newSpeed = maxSpeed;
    }

    if (newSpeed != speed)
    {
        new Float:scale = newSpeed / speed;

        velocity[0] *= scale;
        velocity[1] *= scale;

        set_pev(id, pev_velocity, velocity);
    }

    return FMRES_IGNORED;
}
