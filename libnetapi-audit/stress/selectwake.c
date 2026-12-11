/*
 * selectwake: does shutdown() or close() of a connected TCP socket wake
 * another thread that waits in select() for it to become readable, while the
 * peer keeps its end open? Linux: shutdown(SHUT_RD/SHUT_RDWR) wakes it
 * (readable, recv() returns 0); close() does not (POSIX leaves it open).
 * Usage: selectwake
 */

#include <errno.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <time.h>
#include <unistd.h>


static int sSocket;
static volatile int sWoke;
static int sResult;


static void*
waiter(void* data)
{
	fd_set set;
	struct timeval timeout = { 5, 0 };
	(void)data;
	FD_ZERO(&set);
	FD_SET(sSocket, &set);
	sResult = select(sSocket + 1, &set, NULL, NULL, &timeout);
	sWoke = 1;
	return NULL;
}


static void
pair(int* client, int* server)
{
	if (getenv("UNIXPAIR") != NULL) {
		int fds[2];
		socketpair(AF_UNIX, SOCK_STREAM, 0, fds);
		*client = fds[0];
		*server = fds[1];
		return;
	}
	struct sockaddr_in address;
	socklen_t length = sizeof(address);
	int listener = socket(AF_INET, SOCK_STREAM, 0);
	memset(&address, 0, sizeof(address));
	address.sin_family = AF_INET;
	address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	bind(listener, (struct sockaddr*)&address, sizeof(address));
	listen(listener, 1);
	getsockname(listener, (struct sockaddr*)&address, &length);
	*client = socket(AF_INET, SOCK_STREAM, 0);
	connect(*client, (struct sockaddr*)&address, sizeof(address));
	*server = accept(listener, NULL, NULL);
	close(listener);
}


static void
run(const char* what, int how)
{
	int client, server;
	pthread_t thread;
	struct timespec start, end;

	pair(&client, &server);
	sSocket = server;
	sWoke = 0;
	pthread_create(&thread, NULL, waiter, NULL);
	usleep(200000);
	clock_gettime(CLOCK_MONOTONIC, &start);
	if (how < 0)
		close(server);
	else
		shutdown(server, how);
	pthread_join(thread, NULL);
	clock_gettime(CLOCK_MONOTONIC, &end);
	printf("%-22s select() returned %d after %.2f s (%s)\n", what, sResult,
		(end.tv_sec - start.tv_sec) + (end.tv_nsec - start.tv_nsec) / 1e9,
		sResult == 0 ? "timed out: NOT woken" : "woken");
	if (how >= 0)
		close(server);
	close(client);
}


int
main()
{
	run("shutdown(SHUT_RD)", SHUT_RD);
	run("shutdown(SHUT_RDWR)", SHUT_RDWR);
	run("shutdown(SHUT_WR)", SHUT_WR);
	run("close()", -1);
	return 0;
}
