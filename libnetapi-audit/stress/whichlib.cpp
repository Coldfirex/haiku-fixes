/* Prints which libbnetapi.so this process loaded. */
#include <dlfcn.h>
#include <stdio.h>
#include <image.h>
#include <string.h>
int
main()
{
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(0, &cookie, &info) == B_OK) {
		if (strstr(info.name, "libbnetapi") != NULL)
			printf("loaded: %s, has kCacheEntryLifetime: %s\n", info.name,
				dlsym(RTLD_DEFAULT,
					"_ZN23BNetworkAddressResolver19kCacheEntryLifetimeE")
					!= NULL ? "yes (fixed)" : "no (stock)");
	}
	return 0;
}
