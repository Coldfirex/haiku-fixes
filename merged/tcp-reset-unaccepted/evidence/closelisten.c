/*
 * A client connects, the listening socket is closed before anyone calls accept().
 * The client must get a reset (or end of file), not stay connected for good.
 * 1: close() of the listener. 2: the server process exits. 3: one accepted, one waiting.
 */
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

static int
listener(int port)
{
	int one = 1, s = socket(AF_INET, SOCK_STREAM, 0);
	struct sockaddr_in a;
	memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET;
	a.sin_port = htons(port);
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	if (bind(s, (struct sockaddr*)&a, sizeof(a)) != 0 || listen(s, 5) != 0) {
		perror("bind/listen");
		_exit(1);
	}
	return s;
}

static int
client(int port)
{
	int s = socket(AF_INET, SOCK_STREAM, 0);
	struct sockaddr_in a;
	memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET;
	a.sin_port = htons(port);
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (connect(s, (struct sockaddr*)&a, sizeof(a)) != 0)
		perror("connect");
	return s;
}

static int
check(const char* name, int s)
{
	struct pollfd p;
	char c;
	int n, r;
	p.fd = s;
	p.events = POLLIN;
	p.revents = 0;
	n = poll(&p, 1, 5000);
	if (n == 0) {
		printf("%-24s FAIL: client still connected after 5 s\n", name);
		return 1;
	}
	r = recv(s, &c, 1, 0);
	printf("%-24s ok: recv %d (%s)\n", name, r, r < 0 ? strerror(errno) : "-");
	return 0;
}

int
main(void)
{
	int bad = 0, l, c, d, a, st;
	pid_t pid;

	l = listener(5301);
	c = client(5301);
	usleep(100000);
	close(l);
	bad += check("close", c);
	close(c);

	pid = fork();
	if (pid == 0) {
		listener(5302);
		sleep(2);
		_exit(0);
	}
	sleep(1);
	c = client(5302);
	waitpid(pid, &st, 0);
	bad += check("process exit", c);
	close(c);

	l = listener(5303);
	c = client(5303);
	a = accept(l, NULL, NULL);
	d = client(5303);
	usleep(100000);
	close(l);
	bad += check("one accepted, one not", d);
	close(d);
	if (send(a, "x", 1, 0) != 1 || recv(c, &st, 1, 0) != 1) {
		printf("accepted connection broken: FAIL\n");
		bad++;
	}
	return bad;
}
