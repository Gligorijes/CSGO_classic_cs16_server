# CS:GO Classic 1.6 — plan stabilizacije i rimejka

**Vlasnik projekta:** Gligorije (`STEAM_0:1:609052070`)
**Build:** CS:GO Classic 1.6 / ReHLDS / ReGameDLL / AMXX 1.10
**Princip:** nema "big-bang" rimejka svih 63 plugina odjednom. Prvo se uklanjaju
poznati uzroci bagova, svaki modul se testira, pa se tekstovi/UI prepisuju.
Originalni autori i licence ostaju u `register_plugin()` i zaglavljima fajlova.

## Završeno

- [x] Ownership header u svih 128 `.sma` / `.inl` source fajlova.
- [x] Build: 64/64 plugina, 0 error, 0 warning (15.12.2026; 58 aktivnih u plugins.ini).
- [x] MySQL shared layer + `csgo` DB korisnik, ALTER-only migracija.
- [x] Steam auto-login preko `client_authorized` (nema vise login spama).
- [x] Case opening vise ne zavisi od reward gate-a (solo test radi).
- [x] `csgo_find_skin` native: dodat `param_convert` — craft/trade-up/team knives
      sada prepoznaju skinove (ovo je bio "nije prepoznat u core-u" bag).
- [x] Crosshair: native `cl_crosshair_*` rewrite (poravnat sa metcima).
- [x] Inspect: ocuvan `pev_body` submodel — skin se vise ne resetuje na default
      posle inspect animacije (Butterfly Marble Fade / Neon Revolution fix).
- [x] Server menu 2.0: M/V bind, login gate za non-Steam, hijerarhijske
      kategorije (Inventar / Napredak / Socijalno / Podesavanja / Info / Admin).
- [x] Smoke: 128x128 `trinity_cubes/sg_smoke.spr` + alpha blend umesto
      additive belog bljeska.
- [x] Team knives: CT = M9 Bayonet | Doppler Sapphire, T = Karambit | Fade.
- [x] Admin: Gligorije full flags, 100.000 scraps, 5.000 kutija + 5.000 kljuceva
      po tipu.

## Sledece faze

### Faza 2 — vizuelni identitet
- [ ] CS:GO round-start zvukovi (4 fajla iz `CSGO Classy` pack-a).
- [ ] Bullet tracers (adaptiran `csgo_tracers.sma`, source dostupan).
- [ ] Dodati samo **missing** zvukove iz `soundpack` (ambience/debris/player);
      ne pregaziti postojece custom weapon zvukove.
- [ ] Proveriti 170 weapon modela iz `CSGO Classy` pack-a i mapirati samo
      skinove kojih nemamo (bez dupliranja i bez bumpa precache-a).

### Faza 3 — inventory / cases / HUD
- [ ] Cases UI: jasno prikazati kutije, kljuceve, animaciju otvaranja.
- [ ] Inventory: sortiranje, filter po oruzju, equip bez reloga.
- [ ] HUD: killfeed/damage report doterati, ukloniti preklapanja.

### Faza 4 — modovi i match flow
- [ ] Classic / DeathMatch / Retakes: proveriti prelaze, reward gate, botove.
- [ ] Warmup/knife runda: sprečiti dupli spawn i pogresne nagrade.
- [ ] Match point/top screen i map timelimit.

### Faza 5 — napredni sistemi
- [ ] Clans, ranks, levels, daily, operations, trade — testirati svaki tok.
- [ ] Anti-cheat/utility iz Classy pack-a samo ako ima source i ne konfliktuje.

## Pravila za dalje

1. Svaki fix ide sa test koracima i logom.
2. Ne prekidati radni server bez najave; restart samo kad je potrebno.
3. Ne koristiti binary-only pluginove bez source-a ako postoji rizik.
4. Originalni credits se ne brisu; dodaje se samo ownership header.
5. Backup pre vecih izmena: `backups/`.
