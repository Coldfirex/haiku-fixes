/* resolve <host>: look a name up through BNetworkAddress, as apps do. */
#include <stdio.h>
#include <string.h>
#include <NetworkAddress.h>
int
main(int argc, char** argv)
{
	if (argc < 2)
		return 2;
	BNetworkAddress address(argv[1], 80);
	printf("  %-22s %s %s\n", argv[1], strerror(address.InitCheck()),
		address.InitCheck() == B_OK ? address.ToString(true).String() : "");
	return address.InitCheck() == B_OK ? 0 : 1;
}
