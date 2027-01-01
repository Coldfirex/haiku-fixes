/* lets the test pretend that there is only one CPU */
#include <OS.h>
#include <stdlib.h>
static inline status_t fake_get_system_info(system_info* info)
{
	status_t status = get_system_info(info);
	if (getenv("ONE_CPU") != NULL) info->cpu_count = 1;
	return status;
}
#define get_system_info(x) fake_get_system_info(x)
