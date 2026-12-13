/* closewake: a thread blocks in recv() on a UDP socket; another thread
 * closes the socket after a random delay of 0-200 us. recv() must return
 * (with an error) at once. A recv() still blocked 2 s after the close is a
 * missed wakeup: the test then sends it a datagram from outside to free it,
 * or, if that cannot reach it any more, reports it as stuck.
 * usage: closewake <rounds>
 */
#include <OS.h>
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static volatile int sReturned;
static volatile int sErrno;

static void* reader(void* arg)
{
	int s = (int)(long)arg;
	char b[16];
	ssize_t r = recv(s, b, sizeof(b), 0);
	sErrno = r < 0 ? errno : 0;
	sReturned = 1;
	return NULL;
}

int main(int argc, char** argv)
{
	int rounds = argc > 1 ? atoi(argv[1]) : 2000;
	int missed = 0, stuck = 0;
	for (int i = 0; i < rounds; i++) {
		int s = socket(AF_INET, SOCK_DGRAM, 0);
		struct sockaddr_in a; socklen_t l = sizeof(a);
		memset(&a, 0, sizeof(a)); a.sin_family = AF_INET;
		a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
		bind(s, (struct sockaddr*)&a, sizeof(a));
		getsockname(s, (struct sockaddr*)&a, &l);
		sReturned = 0;
		pthread_t t;
		pthread_create(&t, NULL, reader, (void*)(long)s);
		snooze(rand() % 200);
		close(s);
		bigtime_t until = system_time() + 2000000;
		while (!sReturned && system_time() < until)
			snooze(1000);
		if (!sReturned) {
			missed++;
			if (missed <= 3)
				fprintf(stderr, "round %d: recv() still blocked 2 s after close()\n", i);
			int o = socket(AF_INET, SOCK_DGRAM, 0);
			sendto(o, "x", 1, 0, (struct sockaddr*)&a, sizeof(a));
			close(o);
			until = system_time() + 2000000;
			while (!sReturned && system_time() < until)
				snooze(1000);
			if (!sReturned) {
				stuck++;
				fprintf(stderr, "round %d: recv() stuck for good\n", i);
				continue;	/* leave the thread */
			}
		}
		pthread_join(t, NULL);
	}
	printf("closewake: %d rounds, %d recv() not woken by close(), %d stuck for good\n",
		rounds, missed, stuck);
	return missed ? 1 : 0;
}
