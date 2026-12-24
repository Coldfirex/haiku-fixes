/* setaddr <if> <addr>: set the first IPv4 address (SIOCSIFADDR), for
   example to 0.0.0.0 to unconfigure it. */
#include <arpa/inet.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/sockio.h>
#include <unistd.h>

int
main(int argc, char **argv)
{
	struct ifreq request;
	struct sockaddr_in *in = (struct sockaddr_in *)&request.ifr_addr;
	int s;
	if (argc != 3)
		return 2;
	s = socket(AF_INET, SOCK_DGRAM, 0);
	memset(&request, 0, sizeof(request));
	strlcpy(request.ifr_name, argv[1], sizeof(request.ifr_name));
	in->sin_len = sizeof(*in);
	in->sin_family = AF_INET;
	inet_pton(AF_INET, argv[2], &in->sin_addr);
	if (ioctl(s, SIOCSIFADDR, &request, sizeof(request)) != 0) {
		perror("SIOCSIFADDR");
		return 1;
	}
	return 0;
}
