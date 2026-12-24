/* udpexact: does recvfrom() return a UDP datagram whose size equals the
 * buffer size? Loopback only. Each case has a 5 s alarm; a hang prints
 * TIMEOUT. Cases mirror packetdrill tests/bsd/udp:
 *   udp_bug    : bind, receive 1000 bytes with a 2000-byte buffer (passes)
 *   udp_server : bind, receive 1000 bytes with a 1000-byte buffer, reply
 *   udp_client : unbound socket sends first, then receives 1000 into 1000
 * plus 999-byte buffer (truncation) and recv()/read() variants. */
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static volatile sig_atomic_t sTimedOut;

static void
on_alarm(int sig)
{
	(void)sig;
	sTimedOut = 1;
}

static int
make_socket(int doBind, struct sockaddr_in* addr)
{
	socklen_t len = sizeof(*addr);
	int fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
	memset(addr, 0, sizeof(*addr));
	addr->sin_family = AF_INET;
	addr->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (doBind) {
		bind(fd, (struct sockaddr*)addr, sizeof(*addr));
		getsockname(fd, (struct sockaddr*)addr, &len);
	}
	return fd;
}

/* mode 0 recvfrom, 1 recv, 2 read */
static void
run_case(const char* name, int sendFirst, size_t bufSize, int mode)
{
	struct sockaddr_in a, b, from;
	socklen_t fromLen = sizeof(from);
	char out[1000], in[2000];
	ssize_t n;
	int fa, fb;

	memset(out, 'x', sizeof(out));
	fa = make_socket(1, &a);	/* the socket under test */
	fb = make_socket(1, &b);	/* the peer */

	if (sendFirst) {
		/* udp_client: the socket under test is unbound and sends first */
		close(fa);
		fa = make_socket(0, &a);
		sendto(fa, out, sizeof(out), 0, (struct sockaddr*)&b, sizeof(b));
		n = recvfrom(fb, in, sizeof(in), 0, (struct sockaddr*)&a, &fromLen);
		if (n != (ssize_t)sizeof(out))
			printf("%-28s peer got %zd\n", name, n);
	}

	sendto(fb, out, sizeof(out), 0, (struct sockaddr*)&a, sizeof(a));

	sTimedOut = 0;
	alarm(5);
	errno = 0;
	if (mode == 0) {
		fromLen = sizeof(from);
		n = recvfrom(fa, in, bufSize, 0, (struct sockaddr*)&from, &fromLen);
	} else if (mode == 1)
		n = recv(fa, in, bufSize, 0);
	else
		n = read(fa, in, bufSize);
	alarm(0);

	if (sTimedOut)
		printf("%-28s buffer %4zu: TIMEOUT (blocked 5 s)\n", name, bufSize);
	else
		printf("%-28s buffer %4zu: returned %zd%s%s\n", name, bufSize, n,
			n < 0 ? " errno " : "", n < 0 ? strerror(errno) : "");
	close(fa);
	close(fb);
}

int
main(void)
{
	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = on_alarm;	/* no SA_RESTART: a blocked call returns */
	sigaction(SIGALRM, &sa, NULL);

	run_case("udp_bug     recvfrom", 0, 2000, 0);
	run_case("udp_server  recvfrom", 0, 1000, 0);
	run_case("            recv", 0, 1000, 1);
	run_case("            read", 0, 1000, 2);
	run_case("truncate    recvfrom", 0, 999, 0);
	run_case("udp_client  recvfrom", 1, 1000, 0);
	run_case("udp_client  recvfrom big", 1, 2000, 0);
	return 0;
}
