/*
 * Resolver cache concurrency: 16 threads resolve numeric names (no network,
 * no hosts file) from a pool of 600, more than the 256-entry cache, for
 * <seconds>, so entries are evicted for capacity and, past 60 s, expire
 * while other threads hold and use them. Every answer is checked.
 * Usage: dnsconc <seconds>
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <NetworkAddress.h>
#include <NetworkAddressResolver.h>
#include <OS.h>


static bigtime_t sEnd;
static int32 sLookups;
static int32 sWrong;


static status_t
worker(void* data)
{
	uint32 seed = (uint32)(addr_t)data * 2654435761u + 1;
	while (system_time() < sEnd) {
		seed = seed * 1103515245 + 12345;
		int index = (seed >> 8) % 600;
		char name[32];
		snprintf(name, sizeof(name), "10.%d.%d.%d", index / 256, index % 256,
			(int)((seed >> 20) % 4));
		uint16 port = 1000 + index;

		BNetworkAddress address(AF_INET, name, port);
		if (address.InitCheck() != B_OK
			|| address.ToString(false) != name || address.Port() != port) {
			atomic_add(&sWrong, 1);
			if (sWrong < 5) {
				printf("WRONG: %s:%u -> %s (%s)\n", name, port,
					address.ToString(true).String(),
					strerror(address.InitCheck()));
			}
		}

		// Also hold a resolver reference across other threads' evictions.
		BReference<const BNetworkAddressResolver> resolver
			= BNetworkAddressResolver::Resolve(AF_INET, name, port, 0);
		uint32 cookie = 0;
		BNetworkAddress next;
		snooze(seed % 50);
		if (resolver.IsSet() && resolver->GetNextAddress(&cookie, next) == B_OK
			&& next.ToString(false) != name) {
			atomic_add(&sWrong, 1);
		}
		atomic_add(&sLookups, 1);
	}
	return B_OK;
}


int
main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 150;
	sEnd = system_time() + seconds * 1000000LL;
	thread_id threads[16];
	for (int i = 0; i < 16; i++) {
		threads[i] = spawn_thread(worker, "resolver", B_NORMAL_PRIORITY,
			(void*)(addr_t)i);
		resume_thread(threads[i]);
	}
	for (int i = 0; i < 16; i++) {
		status_t result;
		wait_for_thread(threads[i], &result);
	}
	printf("dnsconc: %d s, %ld lookups, %ld wrong answers\n", seconds,
		(long)sLookups, (long)sWrong);
	return sWrong == 0 ? 0 : 1;
}
