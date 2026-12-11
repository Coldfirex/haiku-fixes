/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * BSecureSocket copy constructor test. Run under the guarded heap
 * (LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g) with the library picked
 * through LIBRARY_PATH.
 *   sscopy unconnected        copy an unconnected socket, delete both
 *   sscopy proxy              the same with BProxySecureSocket
 *   sscopy connected <port>   connect to a local "openssl s_server -rev",
 *                             copy, delete the copy, use the original,
 *                             then connect the copy to <port> + 1
 */


#include <NetworkAddress.h>
#include <ProxySecureSocket.h>
#include <SecureSocket.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>


class TrustingSocket : public BSecureSocket {
public:
	TrustingSocket() {}
	TrustingSocket(const TrustingSocket& other) : BSecureSocket(other) {}

	virtual bool CertificateVerificationFailed(BCertificate&, const char*)
	{
		return true;
	}
};


static int
round_trip(BSecureSocket& socket, const char* what)
{
	const char* line = "abc123\n";
	ssize_t written = socket.Write(line, strlen(line));
	char buffer[64];
	ssize_t got = 0;
	while (got < 7) {
		ssize_t bytes = socket.Read(buffer + got, sizeof(buffer) - 1 - got);
		if (bytes <= 0) {
			printf("%s: write %zd, read %zd (%s)\n", what, written, bytes,
				strerror(bytes));
			return 1;
		}
		got += bytes;
	}
	buffer[got] = '\0';
	char* end = strchr(buffer, '\n');
	if (end != NULL)
		*end = '\0';
	printf("%s: write %zd, reply \"%s\"\n", what, written, buffer);
	return strcmp(buffer, "321cba") == 0 ? 0 : 1;
}


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	if (argc < 2)
		return 2;

	if (strcmp(argv[1], "unconnected") == 0) {
		BSecureSocket* socket = new BSecureSocket;
		BSecureSocket* copy = new BSecureSocket(*socket);
		printf("copy InitCheck %s, IsConnected %d\n",
			strerror(copy->InitCheck()), copy->IsConnected());
		delete copy;
		printf("copy deleted\n");
		delete socket;
		printf("original deleted\n");
		return 0;
	}

	if (strcmp(argv[1], "proxy") == 0) {
		BNetworkAddress proxy("127.0.0.1", 3128);
		BProxySecureSocket* socket = new BProxySecureSocket(proxy);
		BProxySecureSocket* copy = new BProxySecureSocket(*socket);
		delete copy;
		printf("proxy copy deleted\n");
		delete socket;
		printf("proxy original deleted\n");
		return 0;
	}

	if (strcmp(argv[1], "connected") == 0 && argc > 2) {
		BNetworkAddress peer("127.0.0.1", atoi(argv[2]));
		TrustingSocket* socket = new TrustingSocket;
		status_t status = socket->Connect(peer, 5000000);
		printf("connect: %s\n", strerror(status));
		if (status != B_OK)
			return 1;
		int failures = round_trip(*socket, "original before copy");

		TrustingSocket* copy = new TrustingSocket(*socket);
		printf("copy InitCheck %s, IsConnected %d\n",
			strerror(copy->InitCheck()), copy->IsConnected());
		delete copy;
		printf("copy deleted\n");

		failures += round_trip(*socket, "original after copy deleted");

		copy = new TrustingSocket(*socket);
		BNetworkAddress peer2("127.0.0.1", atoi(argv[2]) + 1);
		status = copy->Connect(peer2, 5000000);
		printf("copy connect: %s\n", strerror(status));
		if (status == B_OK)
			failures += round_trip(*copy, "copy on its own connection");
		else
			failures++;
		failures += round_trip(*socket, "original still");
		delete copy;
		delete socket;
		printf("%s (%d failures)\n", failures == 0 ? "PASS" : "FAIL",
			failures);
		return failures == 0 ? 0 : 1;
	}

	return 2;
}
