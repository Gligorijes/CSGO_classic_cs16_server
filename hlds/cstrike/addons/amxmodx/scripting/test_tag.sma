#include <amxmodx>
#include <sqlx>

enum _:info { Float:AAA, BBB };

new tab[8][info];
new Array:arr[8];

public plugin_init()
{
	register_plugin("t", "1", "x");

	for (new i = 0; i < 8; i++) {
		arr[i] = ArrayCreate();
		tab[i][AAA] = 0.0;
	}
}

stock Array:get_arr(i)
{
	return arr[i];
}

stock Float:get_a(i)
{
	return tab[i][AAA];
}

new used;

public client_authorized(id)
{
	new Array:a = get_arr(id);
	new Float:b = get_a(id);

	used = ArraySize(a) + floatround(b);
}