#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/sockio.h>
#include <net/if.h>
#include <netinet/in.h>
#include <NetworkInterface.h>
#include <NetworkAddress.h>
#include <String.h>
int main(int argc, char** argv)
{
	if (argc > 2) {
		struct ifreq request;
		memset(&request, 0, sizeof(request));
		strlcpy(request.ifr_name, argv[1], IF_NAMESIZE);
		sockaddr_in& a = (sockaddr_in&)request.ifr_addr;
		a.sin_family = AF_INET;
		a.sin_len = sizeof(a);
		int s = socket(AF_INET, SOCK_DGRAM, 0);
		int r = ioctl(s, SIOCSIFADDR, &request, sizeof(request));
		printf("add empty IPv4 entry: %s\n", r < 0 ? strerror(errno) : "ok");
		close(s);
	}
	BNetworkInterface interface(argv[1]);
	printf("flags 0x%x, entries %d:", (unsigned)interface.Flags(),
		(int)interface.CountAddresses());
	for (int32 i = 0; i < interface.CountAddresses(); i++) {
		BNetworkInterfaceAddress address;
		if (interface.GetAddressAt(i, address) == B_OK)
			printf(" [family %d %s]", address.Address().Family(),
				address.Address().ToString().String());
	}
	printf("\n");
	return 0;
}
