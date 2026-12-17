/* force.c: two segments reach a connection while close() is still running.
   1. the server close()s (the test stack waits 500 ms before close() drops its reference)
   2. the client resets the connection (linger 0): first segment
   3. the client connects again from the same port: the SYN is the second one */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static void *closer(void *a) { close(*(int *)a); return NULL; }
static double now(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }

int main(int argc, char **argv)
{
	int rounds = argc > 1 ? atoi(argv[1]) : 10, on = 1, i;
	struct sockaddr_in s, c; socklen_t l = sizeof(s);
	int ls = socket(AF_INET, SOCK_STREAM, 0);
	memset(&s, 0, sizeof(s)); s.sin_family = AF_INET; s.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (bind(ls, (struct sockaddr *)&s, sizeof(s)) || listen(ls, 5) || getsockname(ls, (struct sockaddr *)&s, &l)) { perror("listen"); return 2; }
	for (i = 1; i <= rounds; i++) {
		struct linger lg = { 1, 0 }; pthread_t t; double b;
		int r, e, a, n, k = socket(AF_INET, SOCK_STREAM, 0);
		if (connect(k, (struct sockaddr *)&s, sizeof(s))) { perror("connect"); return 2; }
		a = accept(ls, NULL, NULL); l = sizeof(c); getsockname(k, (struct sockaddr *)&c, &l);
		if (a < 0) { perror("accept"); return 2; }
		b = now(); pthread_create(&t, NULL, closer, &a); usleep(100000);
		setsockopt(k, SOL_SOCKET, SO_LINGER, &lg, sizeof(lg));
		n = socket(AF_INET, SOCK_STREAM, 0); setsockopt(n, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));
		{ close(k); /* sends the RST, does not wait in the test stack */ usleep(20000);
		setsockopt(n, SOL_SOCKET, SO_REUSEPORT, &on, sizeof(on));
		r = bind(n, (struct sockaddr *)&c, sizeof(c)); e = errno;
		fcntl(n, F_SETFL, O_NONBLOCK);
		if (r == 0) { r = connect(n, (struct sockaddr *)&s, sizeof(s)); e = errno; }
		printf("round %d: second segment sent at %.0f ms: %s", i, (now() - b) * 1000, r ? strerror(e) : "connected"); fflush(stdout);
		pthread_join(t, NULL); printf(", close() returned at %.0f ms\n", (now() - b) * 1000); fflush(stdout);
		}
		close(n);
		fcntl(ls, F_SETFL, O_NONBLOCK); while ((a = accept(ls, NULL, NULL)) >= 0) close(a); fcntl(ls, F_SETFL, 0);
	}
	puts("FORCED-OK"); return 0;
}
