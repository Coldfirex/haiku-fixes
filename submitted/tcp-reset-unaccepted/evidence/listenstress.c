/*
 * Listeners that open, accept a few connections and close at random, with clients connecting
 * all the time. Every client must get data, a reset or end of file: one that gets nothing
 * for 8 s is counted as lost. listenstress <seconds> <servers> <clients per server>
 */
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static volatile int sStop;
static int sData, sReset, sEof, sRefused, sLost, sOther, sBindFail;
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;

static void
count(int* counter)
{
	pthread_mutex_lock(&sLock);
	(*counter)++;
	pthread_mutex_unlock(&sLock);
}

static void
fill(struct sockaddr_in* a, int port)
{
	memset(a, 0, sizeof(*a));
	a->sin_family = AF_INET;
	a->sin_port = htons(port);
	a->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
}

static void*
server(void* arg)
{
	int port = (int)(long)arg, one = 1;
	unsigned seed = port;
	struct sockaddr_in a;
	fill(&a, port);
	while (!sStop) {
		int i, n, s = socket(AF_INET, SOCK_STREAM, 0);
		setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
		if (bind(s, (struct sockaddr*)&a, sizeof(a)) != 0 || listen(s, 16) != 0) {
			count(&sBindFail);
			close(s);
			usleep(1000);
			continue;
		}
		n = rand_r(&seed) % 4;
		for (i = 0; i < n && !sStop; i++) {
			int c = accept(s, NULL, NULL);
			if (c >= 0) {
				send(c, "x", 1, 0);
				close(c);
			}
		}
		usleep(rand_r(&seed) % 3000);
		if (rand_r(&seed) % 4 == 0)
			listen(s, 1);
		close(s);
	}
	return NULL;
}

static void*
client(void* arg)
{
	int port = (int)(long)arg;
	struct sockaddr_in a;
	struct timeval tv = { 8, 0 };
	fill(&a, port);
	while (!sStop) {
		char c;
		int r, s = socket(AF_INET, SOCK_STREAM, 0);
		setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
		if (connect(s, (struct sockaddr*)&a, sizeof(a)) != 0) {
			count(errno == ECONNREFUSED ? &sRefused : &sOther);
			close(s);
			usleep(200);
			continue;
		}
		r = recv(s, &c, 1, 0);
		if (r == 1)
			count(&sData);
		else if (r == 0)
			count(&sEof);
		else if (errno == ECONNRESET)
			count(&sReset);
		else if (errno == EAGAIN || errno == EWOULDBLOCK || errno == ETIMEDOUT)
			count(&sLost);
		else
			count(&sOther);
		close(s);
	}
	return NULL;
}

int
main(int argc, char** argv)
{
	int seconds = atoi(argv[1]), servers = atoi(argv[2]), clients = atoi(argv[3]);
	int i, j;
	pthread_t t;
	signal(SIGPIPE, SIG_IGN);
	for (i = 0; i < servers; i++) {
		pthread_create(&t, NULL, server, (void*)(long)(6000 + i));
		for (j = 0; j < clients; j++)
			pthread_create(&t, NULL, client, (void*)(long)(6000 + i));
	}
	sleep(seconds);
	sStop = 1;
	sleep(10);
	printf("data %d reset %d eof %d refused %d other %d bindfail %d LOST %d\n",
		sData, sReset, sEof, sRefused, sOther, sBindFail, sLost);
	fflush(stdout);
	_exit(sLost != 0);
}
