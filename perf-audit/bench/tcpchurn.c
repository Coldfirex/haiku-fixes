/* tcpchurn: loopback TCP connect/accept/close churn. Every closed connection
 * leaves a TIME_WAIT endpoint with a 2*MSL timer. Prints, per window, the
 * churn rate and the round-trip latency of a separate established
 * connection (ping-pong of 1 byte), so the cost of the growing timer list
 * shows up in both.
 * usage: tcpchurn [seconds] [window-seconds] [churn-threads] [conn-per-s]
 */
#include <OS.h>
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <unistd.h>

static volatile int sStop;
static volatile long sChurned;
static struct sockaddr_in sAddr;
static int sListener;
static bigtime_t sInterval;	/* per churn thread, 0 = as fast as possible */

static int listener(struct sockaddr_in* a)
{
	int s = socket(AF_INET, SOCK_STREAM, 0);
	int one = 1; setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	memset(a, 0, sizeof(*a)); a->sin_family = AF_INET;
	a->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (bind(s, (struct sockaddr*)a, sizeof(*a)) != 0) { perror("bind"); exit(1); }
	socklen_t l = sizeof(*a); getsockname(s, (struct sockaddr*)a, &l);
	listen(s, 1024);
	return s;
}

static void* acceptor(void* arg)
{
	while (!sStop) {
		int c = accept(sListener, NULL, NULL);
		if (c < 0) { if (errno == EINTR) continue; break; }
		char b; read(c, &b, 1);	/* wait for the client's close (EOF) */
		close(c);
	}
	return NULL;
}

static void* churner(void* arg)
{
	while (!sStop) {
		int s = socket(AF_INET, SOCK_STREAM, 0);
		if (s < 0) { perror("socket"); snooze(10000); continue; }
		if (connect(s, (struct sockaddr*)&sAddr, sizeof(sAddr)) != 0) {
			perror("connect"); close(s); snooze(10000); continue;
		}
		close(s);	/* client closes first: TIME_WAIT on the client side */
		atomic_add((int32*)&sChurned, 1);
		if (sInterval > 0) snooze(sInterval);
	}
	return NULL;
}

static int cmp(const void* a, const void* b)
{ bigtime_t x = *(bigtime_t*)a, y = *(bigtime_t*)b; return x < y ? -1 : x > y; }

int main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 120;
	int window = argc > 2 ? atoi(argv[2]) : 10;
	int nchurn = argc > 3 ? atoi(argv[3]) : 2;
	int rate = argc > 4 ? atoi(argv[4]) : 0;	/* connections per second, all threads */
	if (rate > 0) sInterval = (bigtime_t)nchurn * 1000000 / rate;
	struct rlimit rl = { 65536, 65536 }; setrlimit(RLIMIT_NOFILE, &rl);

	sListener = listener(&sAddr);
	/* the ping-pong pair */
	struct sockaddr_in pa; int pl = listener(&pa);
	int pc = socket(AF_INET, SOCK_STREAM, 0);
	connect(pc, (struct sockaddr*)&pa, sizeof(pa));
	int ps = accept(pl, NULL, NULL);
	int one = 1;
	setsockopt(pc, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
	setsockopt(ps, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));

	pthread_t acc[4], ch[16];
	for (int i = 0; i < 4; i++) pthread_create(&acc[i], NULL, acceptor, NULL);
	for (int i = 0; i < nchurn; i++) pthread_create(&ch[i], NULL, churner, NULL);

	printf("# t(s)  conn/s  total-closed  rtt-p50(us)  rtt-p99(us)  rtt-max(us)\n");
	static bigtime_t rtt[200000];
	bigtime_t start = system_time();
	long lastChurn = 0;
	for (int w = 1; w * window <= seconds; w++) {
		bigtime_t end = start + (bigtime_t)w * window * 1000000;
		int n = 0;
		while (system_time() < end && n < 200000) {
			char b = 1; bigtime_t t0 = system_time();
			write(pc, &b, 1); read(ps, &b, 1); write(ps, &b, 1); read(pc, &b, 1);
			rtt[n++] = system_time() - t0;
			snooze(2000);
		}
		qsort(rtt, n, sizeof(rtt[0]), cmp);
		long c = sChurned;
		printf("%5d %7ld %12ld %11lld %12lld %12lld\n", w * window,
			(c - lastChurn) / window, c, (long long)rtt[n / 2],
			(long long)rtt[n * 99 / 100], (long long)rtt[n - 1]);
		fflush(stdout);
		lastChurn = c;
	}
	sStop = 1;
	_exit(0);
}
