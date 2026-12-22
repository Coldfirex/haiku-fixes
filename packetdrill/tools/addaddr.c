/* addaddr <if> <addr> <mask>: add an IPv4 address (SIOCAIFADDR). */
#include <arpa/inet.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/sockio.h>
#include <unistd.h>

static void
set(struct sockaddr *sa, const char *text)
{
	struct sockaddr_in *in = (struct sockaddr_in *)sa;
	memset(in, 0, sizeof(*in));
	in->sin_len = sizeof(*in);
	in->sin_family = AF_INET;
	inet_pton(AF_INET, text, &in->sin_addr);
}

int
main(int argc, char **argv)
{
	struct ifaliasreq request;
	int s;
	if (argc != 4)
		return 2;
	s = socket(AF_INET, SOCK_DGRAM, 0);
	memset(&request, 0, sizeof(request));
	strlcpy(request.ifra_name, argv[1], sizeof(request.ifra_name));
	set((struct sockaddr *)&request.ifra_addr, argv[2]);
	set((struct sockaddr *)&request.ifra_mask, argv[3]);
	if (ioctl(s, SIOCAIFADDR, &request, sizeof(request)) != 0) {
		perror("SIOCAIFADDR");
		return 1;
	}
	return 0;
}
