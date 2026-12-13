/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * Distributed under the terms of the MIT License.
 *
 * Loopback test for udp-bind-connected: a server socket connected to one
 * client, a fresh socket bound beside it and connected to a second client
 * (what iperf3 -u -P 2 does). Build: gcc -o udpbind udpbind.c -lnetwork
 */
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/time.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

static struct sockaddr_in addr(const char* ip, int port)
{
	struct sockaddr_in a; memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET; a.sin_port = htons(port);
	a.sin_addr.s_addr = inet_addr(ip); return a;
}
static int sock(int reuse)
{
	int s = socket(AF_INET, SOCK_DGRAM, 0), one = 1;
	if (reuse) setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	struct timeval tv = {1, 0};
	setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	return s;
}
static int bindto(int s, const char* ip, int port)
{
	struct sockaddr_in a = addr(ip, port);
	return bind(s, (struct sockaddr*)&a, sizeof(a)) == 0 ? 0 : errno;
}
static int fails = 0;
static void check(const char* what, int ok) { printf("%s %s\n", ok ? "ok  " : "FAIL", what); fails += !ok; }

int main()
{
	char buf[16];
	int s1 = sock(1);
	check("bind s1", bindto(s1, "0.0.0.0", 5400) == 0);
	int s2 = sock(1);
	check("unconnected duplicate with SO_REUSEADDR only is refused", bindto(s2, "0.0.0.0", 5400) == EADDRINUSE);
	int s2b = sock(0);
	check("duplicate without options is refused", bindto(s2b, "0.0.0.0", 5400) == EADDRINUSE);

	int c1 = sock(0), c2 = sock(0);
	bindto(c1, "127.0.0.1", 5401); bindto(c2, "127.0.0.1", 5402);
	struct sockaddr_in p1 = addr("127.0.0.1", 5401), srv = addr("127.0.0.1", 5400);
	check("connect s1 to c1", connect(s1, (struct sockaddr*)&p1, sizeof(p1)) == 0);

	int s3 = sock(1);
	check("bind s3 beside connected s1", bindto(s3, "0.0.0.0", 5400) == 0);
	int s4 = sock(0);
	check("without SO_REUSEADDR still refused", bindto(s4, "0.0.0.0", 5400) == EADDRINUSE);
	int s5 = sock(1);
	check("second unconnected duplicate (beside s3) refused", bindto(s5, "0.0.0.0", 5400) == EADDRINUSE);

	sendto(c1, "one", 4, 0, (struct sockaddr*)&srv, sizeof(srv));
	sendto(c2, "two", 4, 0, (struct sockaddr*)&srv, sizeof(srv));
	memset(buf, 0, sizeof(buf));
	check("c1's datagram reaches connected s1", recv(s1, buf, sizeof(buf), 0) == 4 && strcmp(buf, "one") == 0);
	memset(buf, 0, sizeof(buf));
	check("c2's datagram reaches s3", recv(s3, buf, sizeof(buf), 0) == 4 && strcmp(buf, "two") == 0);
	check("s1 got nothing else", recv(s1, buf, sizeof(buf), MSG_DONTWAIT) < 0);
	check("s3 got nothing else", recv(s3, buf, sizeof(buf), MSG_DONTWAIT) < 0);

	/* iperf3 -u -P 2: the server connects the new socket to the second client */
	struct sockaddr_in p2 = addr("127.0.0.1", 5402);
	check("connect s3 to c2 beside connected s1", connect(s3, (struct sockaddr*)&p2, sizeof(p2)) == 0);
	sendto(c1, "1b", 3, 0, (struct sockaddr*)&srv, sizeof(srv));
	sendto(c2, "2b", 3, 0, (struct sockaddr*)&srv, sizeof(srv));
	memset(buf, 0, sizeof(buf));
	check("c1's second datagram reaches s1", recv(s1, buf, sizeof(buf), 0) == 3 && strcmp(buf, "1b") == 0);
	memset(buf, 0, sizeof(buf));
	check("c2's second datagram reaches s3", recv(s3, buf, sizeof(buf), 0) == 3 && strcmp(buf, "2b") == 0);
	check("s1 got nothing else (2)", recv(s1, buf, sizeof(buf), MSG_DONTWAIT) < 0);
	check("s3 got nothing else (2)", recv(s3, buf, sizeof(buf), MSG_DONTWAIT) < 0);
	int s7 = sock(1);
	check("unconnected s7 binds beside connected s1 and s3", bindto(s7, "0.0.0.0", 5400) == 0);
	int s8 = sock(1);
	check("unconnected duplicate of s7 refused", bindto(s8, "0.0.0.0", 5400) == EADDRINUSE);

	close(s1);
	int s6 = sock(1);
	check("after s1 closes, duplicate of s7 still refused", bindto(s6, "0.0.0.0", 5400) == EADDRINUSE);
	printf("%s\n", fails ? "FAILED" : "ALL PASSED");
	return fails != 0;
}
