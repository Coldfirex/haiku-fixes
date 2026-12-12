/*
 * mcloop6 IFNAME SECONDS THREADS [leave]: IPv6 version of mcloop. Each thread
 * opens a UDP socket bound to port 7788, joins ff12::1:3 and ff12::1:4 on
 * IFNAME (by interface index, looked up again each round because a deleted
 * and re-added interface gets a new index) and ff12::1:5 with index 0 (the
 * routed interface), receives for a short random time, then either leaves
 * the groups and closes the socket, or closes it while still a member (every
 * other round, unless "leave"), until SECONDS have passed. Joins fail while
 * the interface is deleted; that is counted, not an error.
 */
#include <arpa/inet.h>
#include <errno.h>
#include <net/if.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

#define PORT 7788

static const char* sInterface;
static time_t sEnd;
static int sAlwaysLeave;

struct result {
	long rounds, joined, joinFailed, routeJoined, left, closedJoined,
		received;
};


static int
membership(int fd, int option, const char* group, unsigned index)
{
	struct ipv6_mreq request;
	memset(&request, 0, sizeof(request));
	inet_pton(AF_INET6, group, &request.ipv6mr_multiaddr);
	request.ipv6mr_interface = index;
	return setsockopt(fd, IPPROTO_IPV6, option, &request, sizeof(request));
}


static void*
worker(void* cookie)
{
	struct result* r = cookie;
	unsigned seed = (unsigned)(size_t)cookie;

	while (time(NULL) < sEnd) {
		struct sockaddr_in6 address;
		int one = 1, joined = 0, fd;
		unsigned index;

		r->rounds++;
		fd = socket(AF_INET6, SOCK_DGRAM, 0);
		if (fd < 0) {
			usleep(10000);
			continue;
		}
		setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
#ifdef SO_REUSEPORT
		setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &one, sizeof(one));
#endif
		memset(&address, 0, sizeof(address));
		address.sin6_family = AF_INET6;
		address.sin6_port = htons(PORT);
		address.sin6_addr = in6addr_any;
		bind(fd, (struct sockaddr*)&address, sizeof(address));

		index = if_nametoindex(sInterface);
		if (index != 0
			&& membership(fd, IPV6_JOIN_GROUP, "ff12::1:3", index) == 0)
			joined |= 1;
		if (index != 0
			&& membership(fd, IPV6_JOIN_GROUP, "ff12::1:4", index) == 0)
			joined |= 2;
		if (membership(fd, IPV6_JOIN_GROUP, "ff12::1:5", 0) == 0) {
			joined |= 4;
			r->routeJoined++;
		}
		if ((joined & 3) == 3)
			r->joined++;
		else
			r->joinFailed++;

		{
			int i, n = rand_r(&seed) % 6;
			char buffer[2048];
			for (i = 0; i < n; i++) {
				struct pollfd p;
				p.fd = fd;
				p.events = POLLIN;
				p.revents = 0;
				if (poll(&p, 1, 50) > 0
					&& recv(fd, buffer, sizeof(buffer), 0) > 0)
					r->received++;
			}
		}

		if (joined != 0 && (sAlwaysLeave || (r->rounds & 1) == 0)) {
			if (joined & 1)
				membership(fd, IPV6_LEAVE_GROUP, "ff12::1:3", index);
			if (joined & 2)
				membership(fd, IPV6_LEAVE_GROUP, "ff12::1:4", index);
			if (joined & 4)
				membership(fd, IPV6_LEAVE_GROUP, "ff12::1:5", 0);
			r->left++;
		} else if (joined != 0)
			r->closedJoined++;

		close(fd);
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	int threads = argc > 3 ? atoi(argv[3]) : 4;
	pthread_t thread[64];
	struct result results[64], total;
	int i;

	if (threads < 1 || threads > 64)
		threads = 4;
	setvbuf(stdout, NULL, _IOLBF, 0);
	sInterface = argc > 1 ? argv[1] : "/dev/net/virtio/0";
	sEnd = time(NULL) + (argc > 2 ? atoi(argv[2]) : 30);
	sAlwaysLeave = argc > 4 && strcmp(argv[4], "leave") == 0;

	memset(results, 0, sizeof(results));
	for (i = 0; i < threads; i++)
		pthread_create(&thread[i], NULL, worker, &results[i]);

	memset(&total, 0, sizeof(total));
	for (i = 0; i < threads; i++) {
		pthread_join(thread[i], NULL);
		total.rounds += results[i].rounds;
		total.joined += results[i].joined;
		total.joinFailed += results[i].joinFailed;
		total.routeJoined += results[i].routeJoined;
		total.left += results[i].left;
		total.closedJoined += results[i].closedJoined;
		total.received += results[i].received;
	}

	printf("mcloop6: %d threads, %ld rounds: %ld joined both, %ld join "
		"failed, %ld route joins, %ld left then closed, %ld closed while "
		"joined, %ld datagrams received\n", threads, total.rounds,
		total.joined, total.joinFailed, total.routeJoined, total.left,
		total.closedJoined, total.received);
	return 0;
}
