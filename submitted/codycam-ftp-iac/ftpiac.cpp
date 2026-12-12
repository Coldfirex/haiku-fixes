/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * ftpiac: feeds CodyCam's FtpClient::_GetReplyLine() Telnet command
 * sequences (RFC 854) from a forked fake server on 127.0.0.1 and prints
 * the line it returns and the bytes it sends back. Build with FtpClient.cpp:
 *
 *   g++ -o ftpiac ftpiac.cpp FtpClient.cpp -lbnetapi -lnetwork -lbe
 *
 * Each case: the server sends `send`, and closes if `close` is set; the
 * client reads one line (alarm 5 s: a hang shows as "HANG"); then the
 * server prints what it received in 1 s.
 */

#include <errno.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

#include <NetEndpoint.h>

#include "FtpClient.h"


class Probe : public FtpClient {
public:
	Probe(BNetEndpoint* endpoint)
		:
		FtpClient()
	{
		fControl = endpoint;
	}

	~Probe()
	{
		fControl = NULL;
	}

	bool Line(string& line)
	{
		return _GetReplyLine(line);
	}
};


struct Case {
	const char*	name;
	const char*	send;
	int			length;
	bool		close;
	const char*	expectLine;
		// NULL: _GetReplyLine() must return false
	int			expectLength;
	const char*	expectReply;
	int			expectReplyLength;
};


#define S(x) x, (int)sizeof(x) - 1

static const Case kCases[] = {
	{ "will", S("220 a\xff\xfb\x01" "b\r\n"), false,
		S("220 ab"), S("\xff\xfe\x01") },
	{ "do", S("\xff\xfd\x03xyz\r\n"), false,
		S("xyz"), S("\xff\xfc\x03") },
	{ "wont", S("\xff\xfc\x05q\r\n"), false,
		S("q"), S("") },
	{ "dont", S("\xff\xfe\x06r\r\n"), false,
		S("r"), S("") },
	{ "iac-iac", S("a\xff\xff" "b\r\n"), false,
		S("a\xff" "b"), S("") },
	{ "nop", S("a\xff\xf1" "b\r\n"), false,
		S("ab"), S("") },
	{ "bare-0xec", S("a\xec" "b\r\n"), false,
		S("a\xec" "b"), S("") },
	{ "iac-eof", S("ab\xff\xec" "c\r\n"), false,
		S("ab"), S("") },
	{ "close-after-iac", S("a\xff"), true,
		NULL, 0, S("") },
	{ "close-after-do", S("a\xff\xfd"), true,
		NULL, 0, S("") },
	{ "close-mid-line", S("220 partial"), true,
		NULL, 0, S("") },
};


static void
print_bytes(const char* data, int length)
{
	putchar('"');
	for (int i = 0; i < length; i++) {
		unsigned char c = data[i];
		if (c >= 0x20 && c < 0x7f && c != '"' && c != '\\')
			putchar(c);
		else
			printf("\\x%02x", c);
	}
	putchar('"');
}


static int
run_server(int listenSocket, const Case& test, int resultPipe)
{
	int connection = accept(listenSocket, NULL, NULL);
	if (connection < 0)
		return 1;
	write(connection, test.send, test.length);
	if (test.close) {
		close(connection);
		write(resultPipe, "", 0);
		return 0;
	}

	char buffer[64];
	int total = 0;
	struct pollfd fd = { connection, POLLIN, 0 };
	while (total < (int)sizeof(buffer) && poll(&fd, 1, 1000) > 0) {
		ssize_t bytes = read(connection, buffer + total,
			sizeof(buffer) - total);
		if (bytes <= 0)
			break;
		total += bytes;
	}
	write(resultPipe, buffer, total);
	close(connection);
	return 0;
}


static bool
run_case(const Case& test)
{
	int listenSocket = socket(AF_INET, SOCK_STREAM, 0);
	struct sockaddr_in address;
	memset(&address, 0, sizeof(address));
	address.sin_family = AF_INET;
	address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	address.sin_port = 0;
	socklen_t addressLength = sizeof(address);
	if (listenSocket < 0
		|| bind(listenSocket, (sockaddr*)&address, sizeof(address)) != 0
		|| listen(listenSocket, 1) != 0
		|| getsockname(listenSocket, (sockaddr*)&address, &addressLength)
			!= 0) {
		printf("%s: server setup failed: %s\n", test.name, strerror(errno));
		return false;
	}
	int port = ntohs(address.sin_port);

	int pipes[2];
	pipe(pipes);
	pid_t server = fork();
	if (server == 0) {
		close(pipes[0]);
		_exit(run_server(listenSocket, test, pipes[1]));
	}
	close(pipes[1]);
	close(listenSocket);

	// the client runs in its own child too, so that a hang is caught
	int linePipe[2];
	pipe(linePipe);
	pid_t client = fork();
	if (client == 0) {
		close(linePipe[0]);
		alarm(5);
		BNetEndpoint* endpoint = new BNetEndpoint(SOCK_STREAM);
		if (endpoint->Connect("127.0.0.1", port) != B_OK)
			_exit(2);
		Probe probe(endpoint);
		string line;
		bool ok = probe.Line(line);
		char flag = ok ? 1 : 0;
		write(linePipe[1], &flag, 1);
		write(linePipe[1], line.data(), line.size());
		close(linePipe[1]);
		delete endpoint;
		_exit(0);
	}
	close(linePipe[1]);

	char lineBuffer[256];
	int lineLength = 0;
	ssize_t bytes;
	while ((bytes = read(linePipe[0], lineBuffer + lineLength,
			sizeof(lineBuffer) - lineLength)) > 0)
		lineLength += bytes;
	close(linePipe[0]);
	int clientStatus;
	waitpid(client, &clientStatus, 0);

	char reply[64];
	int replyLength = 0;
	while ((bytes = read(pipes[0], reply + replyLength,
			sizeof(reply) - replyLength)) > 0)
		replyLength += bytes;
	close(pipes[0]);
	waitpid(server, NULL, 0);

	bool pass = true;
	printf("%-16s ", test.name);
	if (WIFSIGNALED(clientStatus)) {
		printf("HANG/SIGNAL %d", WTERMSIG(clientStatus));
		pass = false;
	} else if (lineLength < 1) {
		printf("client failed (exit %d)", WEXITSTATUS(clientStatus));
		pass = false;
	} else {
		bool ok = lineBuffer[0] != 0;
		printf("returned %s, line ", ok ? "true " : "false");
		print_bytes(lineBuffer + 1, lineLength - 1);
		if (test.expectLine == NULL)
			pass = !ok;
		else {
			pass = ok && lineLength - 1 == test.expectLength
				&& memcmp(lineBuffer + 1, test.expectLine,
					test.expectLength) == 0;
		}
	}
	printf(", answered ");
	print_bytes(reply, replyLength);
	if (replyLength != test.expectReplyLength
		|| memcmp(reply, test.expectReply, replyLength) != 0)
		pass = false;
	printf("  %s\n", pass ? "PASS" : "FAIL");
	return pass;
}


int
main()
{
	signal(SIGPIPE, SIG_IGN);
	int failed = 0;
	int count = sizeof(kCases) / sizeof(kCases[0]);
	for (int i = 0; i < count; i++) {
		if (!run_case(kCases[i]))
			failed++;
	}
	printf("%d of %d cases passed\n", count - failed, count);
	return failed == 0 ? 0 : 1;
}
