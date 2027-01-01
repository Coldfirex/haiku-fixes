/* tcp_reconnect_backoff.c: connects to a port that first drops, then resets, then drops again;
   prints how long the second connect() on the same socket takes. */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static double now(void)
{
	struct timeval t;
	gettimeofday(&t, NULL);
	return t.tv_sec + t.tv_usec / 1e6;
}

static double attempt(int s, struct sockaddr_in *a, const char *name)
{
	double start = now();
	int error = 0;
	socklen_t length = sizeof(error);
	struct pollfd p;
	int r = connect(s, (struct sockaddr *)a, sizeof(*a));
	printf("%s: connect() %d (%s)\n", name, r, r < 0 ? strerror(errno) : "ok");
	if (r < 0 && errno != EINPROGRESS)
		return -1;
	p.fd = s;
	p.events = POLLOUT;
	p.revents = 0;
	r = poll(&p, 1, 60000);
	getsockopt(s, SOL_SOCKET, SO_ERROR, &error, &length);
	printf("%s: poll %d, error %s, after %.1f s\n", name, r, strerror(error), now() - start);
	fflush(stdout);
	return now() - start;
}

int main(int argc, char **argv)
{
	struct sockaddr_in a;
	double second;
	int s = socket(AF_INET, SOCK_STREAM, 0);
	if (argc < 3)
		return 2;
	memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET;
	a.sin_port = htons(atoi(argv[2]));
	a.sin_addr.s_addr = inet_addr(argv[1]);
	fcntl(s, F_SETFL, O_NONBLOCK);
	if (attempt(s, &a, "first") < 0)
		return 2;
	sleep(11);
	second = attempt(s, &a, "second");
	printf("RESULT: %s\n", second > 0 && second < 5 ? "passed" : "FAILED");
	return 0;
}
