/* DNS cache expiry test: resolve, (hosts file changes), resolve, wait 61 s, resolve. */
#include <stdio.h>
#include <unistd.h>
#include <NetworkAddress.h>
static void
show(const char* when)
{
	BNetworkAddress address(AF_INET, "nltest-dns.example", (uint16)0);
	printf("%-28s %s\n", when, address.InitCheck() == B_OK
		? address.ToString().String() : "lookup failed");
	fflush(stdout);
}
int
main()
{
	show("t=0:");
	sleep(5);
	show("t=5 (hosts changed at t=2):");
	sleep(61);
	show("t=66:");
	return 0;
}
