/* force2.c: the 2MSL timer expires before close(). TEST ONLY stack: close() waits 500 ms before it drops its reference.
   1. the server shuts down its side first, then the client closes: the server's endpoint is in TIME_WAIT, its socket still open
   2. wait until the 2MSL timer (120 s) has expired  3. the server close()s; one segment (a SYN from the same port) arrives meanwhile */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
#define N 8
static void *closer(void *a) { close(*(int *)a); return NULL; }
int main(void)
{
	int ls = socket(AF_INET, SOCK_STREAM, 0), a[N], i, on = 1; struct sockaddr_in s, c[N]; socklen_t l = sizeof(s); char b[8];
	memset(&s, 0, sizeof(s)); s.sin_family = AF_INET; s.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (bind(ls, (struct sockaddr *)&s, sizeof(s)) || listen(ls, N) || getsockname(ls, (struct sockaddr *)&s, &l)) { perror("listen"); return 2; }
	for (i = 0; i < N; i++) { int k = socket(AF_INET, SOCK_STREAM, 0); if (connect(k, (struct sockaddr *)&s, sizeof(s))) { perror("connect"); return 2; }
		if ((a[i] = accept(ls, NULL, NULL)) < 0) { perror("accept"); return 2; } l = sizeof(c[i]); getsockname(k, (struct sockaddr *)&c[i], &l);
		shutdown(a[i], SHUT_WR); if (read(k, b, sizeof(b)) != 0) puts("client: no end of file"); close(k); if (read(a[i], b, sizeof(b)) != 0) puts("server: no end of file"); }
	puts("waiting 130 s"); fflush(stdout); sleep(130);
	for (i = 0; i < N; i++) { pthread_t t; int r, e, n = socket(AF_INET, SOCK_STREAM, 0); setsockopt(n, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on)); setsockopt(n, SOL_SOCKET, SO_REUSEPORT, &on, sizeof(on));
		pthread_create(&t, NULL, closer, &a[i]); usleep(100000); r = bind(n, (struct sockaddr *)&c[i], sizeof(c[i])); e = errno; fcntl(n, F_SETFL, O_NONBLOCK);
		if (r == 0) { r = connect(n, (struct sockaddr *)&s, sizeof(s)); e = errno; printf("connection %d: segment sent: %s\n", i + 1, r ? strerror(e) : "connected"); } else printf("connection %d: bind failed, NOTHING SENT: %s\n", i + 1, strerror(e));
		fflush(stdout); pthread_join(t, NULL); close(n); }
	puts("FORCED2-OK"); return 0;
}
