// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_accounts — Password Crypto Module
// Salted iterated SHA-256 hashing and hash-aware verification.

// Custom (Gl): salted iterated SHA-256 helpers. AMXX nema get_random_bytes,
// pa se salt gradi iz engine RNG-a (random_num) — 24 hex znaka.
stock password_make_salt(salt[], len)
{
	formatex(salt, len, "%08x%08x%08x", random_num(0, 2147483647), random_num(0, 2147483647), random_num(0, 2147483647));
}

stock password_derive(const password[], const salt[], iterations, output[], len)
{
	new buffer[256], digest[65];

	formatex(buffer, charsmax(buffer), "%s%s", salt, password);

	for (new i = 0; i < iterations; i++) {
		hash_string(buffer, Hash_Sha256, digest, charsmax(digest));

		formatex(buffer, charsmax(buffer), "%s%s", salt, digest);
	}

	copy(output, len, digest);
}

stock password_hash(const password[], output[], len)
{
	new salt[32], digest[65];

	password_make_salt(salt, charsmax(salt));
	password_derive(password, salt, PASSWORD_ITERATIONS, digest, charsmax(digest));

	formatex(output, len, "sha256$%d$%s$%s", PASSWORD_ITERATIONS, salt, digest);
}

// Provera novog formata + legacy MD5/plaintext (za migraciju postojecih redova).
stock bool:password_check(const password[], const stored[])
{
	if (equal(stored, "sha256$", 7)) {
		new rest[192], iterText[16], salt[48], expected[80];

		copy(rest, charsmax(rest), stored[7]);

		new p1 = strfind(rest, "$");

		if (p1 < 1) return false;

		new n = p1 > charsmax(iterText) - 1 ? charsmax(iterText) - 1 : p1;

		for (new i = 0; i < n; i++) iterText[i] = rest[i];

		iterText[n] = EOS;

		new p2 = strfind(rest, "$", false, p1 + 1);

		if (p2 == -1) return false;

		new saltLen = p2 - p1 - 1;

		if (saltLen < 1 || saltLen >= charsmax(salt)) return false;

		for (new i = 0; i < saltLen; i++) salt[i] = rest[p1 + 1 + i];

		salt[saltLen] = EOS;

		copy(expected, charsmax(expected), rest[p2 + 1]);

		new iterations = str_to_num(iterText);

		if (iterations < 1 || iterations > PASSWORD_MAX_ITER) iterations = PASSWORD_ITERATIONS;

		new digest[65];

		password_derive(password, salt, iterations, digest, charsmax(digest));

		return equal(digest, expected) != 0;
	}

	new legacy[34];

	hash_string(password, Hash_Md5, legacy, charsmax(legacy));

	if (strlen(stored) == 32 && equal(stored, legacy)) return true;

	// Legacy plaintext (samo dok se red ne migrira na prvi uspesan login).
	if (stored[0] && strlen(stored) != 32 && equal(stored, password)) return true;

	return false;
}

// Custom (Gl): hash-aware provera lozinke. Legacy red se migrira na novi
// salted SHA-256 format pri prvom uspesnom loginu.
bool:VerifyPassword(id, const password[], bool:migrate = true)
{
	if (!password_check(password, playerData[id][PASSWORD])) return false;

	if (migrate && !equal(playerData[id][PASSWORD], "sha256$", 7)) {
		password_hash(password, playerData[id][PASSWORD], charsmax(playerData[][PASSWORD]));

		account_query(id, UPDATE);
	}

	return true;
}

