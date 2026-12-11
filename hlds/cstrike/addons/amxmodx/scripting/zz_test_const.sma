#include <amxmodx>

#if '^0' != 0
#error "caret-zero is NOT the null character"
#endif

public plugin_init()
{
	register_plugin("Test", "1.0", "Test");
}