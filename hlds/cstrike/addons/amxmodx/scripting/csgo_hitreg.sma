// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>

#define PLUGIN "CS:GO Hit Registration"
#define VERSION "2.0"
#define AUTHOR "Gligorije (custom)"

#define TASK_HITREG_NET 7300

new const g_userInfoKeys[][] = { "cl_lc", "cl_lw" };

new g_pEnabled;
new g_pAutoConfig;
new g_pExInterp;
new g_pHint;
new g_pFpsMax;
new g_pFpsOverride;
new g_pVsync;

new bool:g_bHinted[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_hitreg_enabled", "1");
    g_pAutoConfig = register_cvar("csgo_hitreg_autoconfig", "1");
    g_pExInterp = register_cvar("csgo_hitreg_ex_interp", "0.01");
    g_pHint = register_cvar("csgo_hitreg_hint", "1");
    // CS 1.6 client: fps_max preko 101 pravi hitreg/movement bugove (preskakanje shot eventa,
    // cudna predikcija kretanja). Preporuka je 101 FPS + vsync OFF.
    g_pFpsMax = register_cvar("csgo_hitreg_fps_max", "101");
    g_pFpsOverride = register_cvar("csgo_hitreg_fps_override", "0");
    g_pVsync = register_cvar("csgo_hitreg_vsync", "0");

    register_clcmd("say /hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("say_team /hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("csgo_hitreg_status", "CmdHitreg", 0, "- ispis hitreg podesavanja");

    // Lag kompenzacija u ReHLDS zahteva cl_lc=1 i cl_lw=1 kod klijenta.
    register_forward(FM_ClientUserInfoChanged, "FwdClientUserInfoChanged", 0);

    RegisterHam(Ham_Spawn, "player", "HamPlayerSpawnPost", 1);

    server_print("[CS:GO Hitreg] v%s init (ReHLDS unlag + klijentski net sync)", VERSION);
}

public plugin_cfg()
{
    new unlag[8], samples[8], maxunlag[8], clampInterp[8], maxUpd[8], maxRate[8];

    get_cvar_string("sv_unlag", unlag, charsmax(unlag));
    get_cvar_string("sv_unlagsamples", samples, charsmax(samples));
    get_cvar_string("sv_maxunlag", maxunlag, charsmax(maxunlag));
    get_cvar_string("sv_rehlds_movecmd_clamp_interp", clampInterp, charsmax(clampInterp));
    get_cvar_string("sv_maxupdaterate", maxUpd, charsmax(maxUpd));
    get_cvar_string("sv_maxrate", maxRate, charsmax(maxRate));

    server_print("[CS:GO Hitreg] unlag=%s samples=%s maxunlag=%s interp_clamp=%s maxupdaterate=%s maxrate=%s",
        unlag, samples, maxunlag, clampInterp, maxUpd, maxRate);

    if (!get_pcvar_num(g_pAutoConfig))
        server_print("[CS:GO Hitreg] autoconfig je OFF - igraci mogu rucno preko say /hitreg.");
}

public client_putinserver(id)
{
    g_bHinted[id] = false;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    set_task(0.8, "TaskApplyClientNet", id + TASK_HITREG_NET);
}

public client_disconnected(id)
{
    g_bHinted[id] = false;
    remove_task(id + TASK_HITREG_NET);
}

public TaskApplyClientNet(taskid)
{
    new id = taskid - TASK_HITREG_NET;

    if (id < 1 || id > MAX_PLAYERS)
        return;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (!get_pcvar_num(g_pEnabled))
        return;

    ApplyClientNet(id);

    if (get_pcvar_num(g_pHint) && !g_bHinted[id])
    {
        g_bHinted[id] = true;

        if (get_pcvar_num(g_pAutoConfig))
        {
            client_print_color(id, print_chat, "^4[Hitreg]^1 Automatski su podesena optimalna podesavanja (fps_max 101, vsync OFF, ex_interp 0.01, updaterate 101, cmdrate 101). Detalji: ^3/hitreg");
        }
        else
        {
            client_print_color(id, print_chat, "^4[Hitreg]^1 Za najbolju registraciju metaka ukucaj ^3/hitreg^1 za preporucena podesavanja.");
        }
    }
}

public HamPlayerSpawnPost(id)
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pAutoConfig))
        return HAM_IGNORED;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    ApplyClientNet(id);

    return HAM_IGNORED;
}

ApplyClientNet(id)
{
    if (!get_pcvar_num(g_pAutoConfig))
        return;

    new maxRate = floatround(get_cvar_float("sv_maxrate"));

    if (maxRate < 25000)
        maxRate = 100000;

    // GoldSrc 1.6: 101 Hz snapshots/cmdrate je stabilan standard; iznad 101
    // (npr. 102+) ume da pravi hitreg/movement glitcheve na klijentu.
    new maxUpdate = floatround(get_cvar_float("sv_maxupdaterate"));

    if (maxUpdate < 60 || maxUpdate > 101)
        maxUpdate = 101;

    // GoldSrc 1.6 nema sv_maxcmdrate cvar (server.cfg vrednost je inertna),
    // pa koristimo preporuceni 101 kao default ako cvar ne postoji.
    new maxCmd = floatround(get_cvar_float("sv_maxcmdrate"));

    if (maxCmd < 60 || maxCmd > 101)
        maxCmd = 101;

    new Float:interp = get_pcvar_float(g_pExInterp);

    if (interp < 0.01)
        interp = 0.01;
    else if (interp > 0.1)
        interp = 0.1;

    new fpsMax = get_pcvar_num(g_pFpsMax);

    if (fpsMax < 60)
        fpsMax = 101;
    else if (fpsMax > 101)
        fpsMax = 101;

    // Redosled je bitan: fps_override 0 + fps_max 101 sprecava CS 1.6
    // hitreg bug "weapon skip shot event" i cudnu predikciju na 500-999 FPS.
    client_cmd(id, "fps_override %d", get_pcvar_num(g_pFpsOverride) ? 1 : 0);
    client_cmd(id, "fps_max %d", fpsMax);
    client_cmd(id, "gl_vsync %d", get_pcvar_num(g_pVsync) ? 1 : 0);
    client_cmd(id, "rate %d", maxRate);
    client_cmd(id, "cl_updaterate %d", maxUpdate);
    client_cmd(id, "cl_cmdrate %d", maxCmd);
    client_cmd(id, "ex_interp %.3f", interp);
    client_cmd(id, "cl_lc 1");
    client_cmd(id, "cl_lw 1");
}

public FwdClientUserInfoChanged(id)
{
    if (!get_pcvar_num(g_pEnabled) || id < 1 || id > MAX_PLAYERS)
        return FMRES_IGNORED;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return FMRES_IGNORED;

    static value[8];

    for (new i = 0; i < sizeof(g_userInfoKeys); i++)
    {
        // Postavi samo ako klijent eksplicitno posalje drugu vrednost (0);
        // klijentski cl_lc/cl_lw 1 komande postavljaju kljuc na join-u.
        if (get_user_info(id, g_userInfoKeys[i], value, charsmax(value)) && !equal(value, "1"))
        {
            set_user_info(id, g_userInfoKeys[i], "1");
            return FMRES_SUPERCEDE;
        }
    }

    return FMRES_IGNORED;
}

public CmdHitreg(id)
{
    new maxRate = floatround(get_cvar_float("sv_maxrate"));
    if (maxRate < 25000) maxRate = 100000;

    new maxUpdate = floatround(get_cvar_float("sv_maxupdaterate"));
    if (maxUpdate < 60 || maxUpdate > 101) maxUpdate = 101;

    new maxCmd = floatround(get_cvar_float("sv_maxcmdrate"));
    if (maxCmd < 60 || maxCmd > 101) maxCmd = 101;

    new Float:interp = get_pcvar_float(g_pExInterp);
    if (interp < 0.01) interp = 0.01;
    else if (interp > 0.1) interp = 0.1;

    new fpsMax = get_pcvar_num(g_pFpsMax);
    if (fpsMax < 60) fpsMax = 101;
    else if (fpsMax > 101) fpsMax = 101;

    if (id < 1)
    {
        new unlag[8], samples[8], maxunlag[8], unlagpush[8], clampInterp[8], forceHit[8], randSeed[8];
        get_cvar_string("sv_unlag", unlag, charsmax(unlag));
        get_cvar_string("sv_unlagsamples", samples, charsmax(samples));
        get_cvar_string("sv_maxunlag", maxunlag, charsmax(maxunlag));
        get_cvar_string("sv_unlagpush", unlagpush, charsmax(unlagpush));
        get_cvar_string("sv_rehlds_movecmd_clamp_interp", clampInterp, charsmax(clampInterp));
        get_cvar_string("sv_force_ent_intersection", forceHit, charsmax(forceHit));
        get_cvar_string("sv_usercmd_custom_random_seed", randSeed, charsmax(randSeed));

        server_print("[Hitreg] server: sv_unlag=%s samples=%s maxunlag=%s push=%s clamp_interp=%s force_ent_intersection=%s random_seed=%s",
            unlag, samples, maxunlag, unlagpush, clampInterp, forceHit, randSeed);
        server_print("[Hitreg] klijentski predlog: fps_max %d; gl_vsync %d; rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f; cl_lc 1; cl_lw 1",
            fpsMax, get_pcvar_num(g_pVsync) ? 1 : 0, maxRate, maxUpdate, maxCmd, interp);

        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[Hitreg]^1 Server: ReHLDS unlag + %dHz snapshots (interp clamp ON, tick 1000, WYSIWYG spread).", maxUpdate);
    client_print_color(id, print_chat, "^4[Hitreg]^1 Optimalno (auto): fps_max %d; gl_vsync %d; rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f.", fpsMax, get_pcvar_num(g_pVsync) ? 1 : 0, maxRate, maxUpdate, maxCmd, interp);
    client_print_color(id, print_chat, "^4[Hitreg]^1 Rucno u konzoli (~): fps_max %d; gl_vsync %d; rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f; cl_lc 1; cl_lw 1", fpsMax, get_pcvar_num(g_pVsync) ? 1 : 0, maxRate, maxUpdate, maxCmd, interp);

    return PLUGIN_HANDLED;
}
