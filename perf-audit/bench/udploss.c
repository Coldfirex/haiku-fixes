/* udploss: N threads, each with its own UDP socket bound to 127.0.0.1 and
 * connected to itself, send one datagram and receive it back, one in flight
 * per socket. A receive that times out (1 s) is a lost datagram: nothing
 * else can drop it (receive buffer holds 1 datagram at most).
 * usage: udploss <threads> <seconds> [payload] [nb]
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
#include <sys/time.h>
#include <unistd.h>

static volatile int sStop;
static int sPayload = 64;
static int sNonBlocking;	/* "nb": poll with MSG_DONTWAIT until the datagram is there (1 s limit) */
static long sSent[64], sLost[64], sSendErr[64], sLate[64];

static void* worker(void* arg)
{
	int id = (int)(long)arg;
	int s = socket(AF_INET, SOCK_DGRAM, 0);
	struct sockaddr_in a; socklen_t l = sizeof(a);
	memset(&a, 0, sizeof(a)); a.sin_family = AF_INET;
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	bind(s, (struct sockaddr*)&a, sizeof(a));
	getsockname(s, (struct sockaddr*)&a, &l);
	connect(s, (struct sockaddr*)&a, sizeof(a));
	struct timeval tv = { 1, 0 };
	setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	char b[65536]; memset(b, id, sizeof(b));
	uint32 seq = 0;
	while (!sStop) {
		memcpy(b, &seq, 4);
		if (send(s, b, sPayload, 0) != sPayload) { sSendErr[id]++; continue; }
		sSent[id]++;
		for (;;) {
			ssize_t r;
			if (sNonBlocking) {
				bigtime_t until = system_time() + 1000000;
				while ((r = recv(s, b, sizeof(b), MSG_DONTWAIT)) < 0
					&& errno == EWOULDBLOCK && system_time() < until)
					;
			} else
				r = recv(s, b, sizeof(b), 0);
			if (r < 0) {
				if (errno == EAGAIN || errno == EWOULDBLOCK || errno == ETIMEDOUT) {
					if (sLost[id]++ < 3)
						fprintf(stderr, "t%d: datagram %u lost (sent %ld)\n", id, seq, sSent[id]);
				} else
					fprintf(stderr, "t%d: recv: %s\n", id, strerror(errno));
				break;
			}
			uint32 got; memcpy(&got, b, 4);
			if (got == seq) break;
			/* the datagram a timed-out recv() gave up on: it was queued all
			 * along, so its reader missed the wakeup */
			sLate[id]++;
			/* an older datagram that came in after its timeout: keep reading */
		}
		seq++;
	}
	close(s);
	return NULL;
}

int main(int argc, char** argv)
{
	int n = argc > 1 ? atoi(argv[1]) : 4, secs = argc > 2 ? atoi(argv[2]) : 30;
	if (argc > 3) sPayload = atoi(argv[3]);
	if (argc > 4) sNonBlocking = strcmp(argv[4], "nb") == 0;
	pthread_t t[64];
	for (int i = 0; i < n && i < 64; i++) pthread_create(&t[i], NULL, worker, (void*)(long)i);
	snooze((bigtime_t)secs * 1000000);
	sStop = 1;
	long sent = 0, lost = 0, err = 0, late = 0;
	for (int i = 0; i < n && i < 64; i++) { pthread_join(t[i], NULL); sent += sSent[i]; lost += sLost[i]; err += sSendErr[i]; late += sLate[i]; }
	printf("udploss%s: %d threads, %d s, %d bytes: %ld sent, %ld recv timeouts, %ld of those datagrams arrived later, %ld send errors\n",
		sNonBlocking ? " (non-blocking)" : "", n, secs, sPayload, sent, lost, late, err);
	return lost ? 1 : 0;
}
