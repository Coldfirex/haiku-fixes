/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * Tests for six small libnetapi fixes. Run with the library chosen
 * through LIBRARY_PATH, under the guarded heap. Modes marked (fake) need
 * libnl2fake.so preloaded first, with NL2_FAKE set to the mode.
 *   persist          two saved networks, walked with GetNextPersistentNetwork
 *   persist-null     GetNextPersistentNetwork(NULL, ...)
 *   copy             copies of a fresh BSocket and of a bound one
 *   scan-hang        (fake) a scan whose end is never reported
 *   scan-leak        (fake) a scan where bringing the WLAN up fails
 *   scan-real <dev>  a real scan, waiting for the end
 *   proxy            CONNECT lines for peers given as address and name
 *   route-null       (fake) a route without a source address
 *   route-real       the source address for 192.168.250.1
 *   msg-big          a peer announcing a 1 GiB message
 *   msg-send         sending an 8 MiB and a 65 MiB message
 */


#include <DatagramSocket.h>
#include <Message.h>
#include <NetworkAddress.h>
#include <NetworkDevice.h>
#include <NetworkRoster.h>
#include <OS.h>
#include <ProxySecureSocket.h>
#include <Socket.h>
#include <SocketMessenger.h>

#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <new>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <signal.h>
#include <unistd.h>


static void
segv_handler(int)
{
	const char message[] = "*** SIGSEGV\n";
	write(1, message, sizeof(message) - 1);
	_exit(139);
}


static int32
count_ports()
{
	port_info info;
	int32 cookie = 0;
	int32 count = 0;
	while (get_next_port_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		count++;
	return count;
}


static size_t
area_bytes()
{
	area_info info;
	ssize_t cookie = 0;
	size_t total = 0;
	while (get_next_area_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		total += info.size;
	return total;
}


static int
listen_local(int family, uint16* _port)
{
	int fd = socket(family, SOCK_STREAM, 0);
	if (family == AF_INET6) {
		sockaddr_in6 address;
		memset(&address, 0, sizeof(address));
		address.sin6_len = sizeof(address);
		address.sin6_family = AF_INET6;
		address.sin6_addr = in6addr_loopback;
		bind(fd, (sockaddr*)&address, sizeof(address));
		socklen_t length = sizeof(address);
		getsockname(fd, (sockaddr*)&address, &length);
		*_port = ntohs(address.sin6_port);
	} else {
		sockaddr_in address;
		memset(&address, 0, sizeof(address));
		address.sin_len = sizeof(address);
		address.sin_family = AF_INET;
		address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
		bind(fd, (sockaddr*)&address, sizeof(address));
		socklen_t length = sizeof(address);
		getsockname(fd, (sockaddr*)&address, &length);
		*_port = ntohs(address.sin_port);
	}
	listen(fd, 4);
	return fd;
}


// #pragma mark - proxy


static status_t
proxy_thread(void* data)
{
	int listener = (int)(addr_t)data;
	int fd = accept(listener, NULL, NULL);
	if (fd < 0)
		return B_ERROR;
	char buffer[512];
	size_t length = 0;
	while (length < sizeof(buffer) - 1) {
		ssize_t bytes = read(fd, buffer + length, sizeof(buffer) - 1 - length);
		if (bytes <= 0)
			break;
		length += bytes;
		buffer[length] = '\0';
		if (strstr(buffer, "\r\n\r\n") != NULL)
			break;
	}
	buffer[length] = '\0';
	char* end = strstr(buffer, "\r\n");
	if (end != NULL)
		*end = '\0';
	printf("  proxy got: \"%s\"\n", buffer);
	const char* reply = "HTTP/1.0 403 Forbidden\r\n\r\n";
	write(fd, reply, strlen(reply));
	close(fd);
	return B_OK;
}


static void
proxy_case(const char* what, const BNetworkAddress& peer)
{
	uint16 port;
	int listener = listen_local(AF_INET, &port);
	thread_id thread = spawn_thread(proxy_thread, "proxy", B_NORMAL_PRIORITY,
		(void*)(addr_t)listener);
	resume_thread(thread);

	printf("%s (host name \"%s\", InitCheck %s):\n", what,
		peer.HostName().String(), strerror(peer.InitCheck()));
	BProxySecureSocket socket(BNetworkAddress(AF_INET, "127.0.0.1", port));
	status_t status = socket.Connect(peer, 5000000);
	status_t result;
	wait_for_thread(thread, &result);
	close(listener);
	printf("  Connect: %s\n", strerror(status));
}


// #pragma mark - messenger


static status_t
announce_thread(void* data)
{
	int listener = (int)(addr_t)data;
	int fd = accept(listener, NULL, NULL);
	if (fd < 0)
		return B_ERROR;
	ssize_t size = 1024 * 1024 * 1024;
	write(fd, &size, sizeof(size));
	snooze(3000000);
	close(fd);
	return B_OK;
}


static ssize_t sReceived;


static status_t
receive_thread(void* data)
{
	int listener = (int)(addr_t)data;
	int fd = accept(listener, NULL, NULL);
	if (fd < 0)
		return B_ERROR;
	char buffer[65536];
	ssize_t total = 0;
	ssize_t bytes;
	while ((bytes = read(fd, buffer, sizeof(buffer))) > 0)
		total += bytes;
	sReceived = total;
	close(fd);
	return B_OK;
}


static void
send_case(ssize_t dataSize)
{
	uint16 port;
	int listener = listen_local(AF_INET, &port);
	sReceived = 0;
	thread_id thread = spawn_thread(receive_thread, "receiver",
		B_NORMAL_PRIORITY, (void*)(addr_t)listener);
	resume_thread(thread);

	BMessage message('test');
	char* data = (char*)malloc(dataSize);
	memset(data, 'm', dataSize);
	message.AddData("data", B_RAW_TYPE, data, dataSize);
	free(data);

	status_t status;
	{
		BSocketMessenger messenger(BNetworkAddress(AF_INET, "127.0.0.1", port));
		status = messenger.SendMessage(message);
	}
	status_t result;
	wait_for_thread(thread, &result);
	close(listener);
	printf("send %zd MiB of data: %s, peer received %zd bytes\n",
		dataSize / (1024 * 1024), strerror(status), sReceived);
}


// #pragma mark -


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	signal(SIGSEGV, segv_handler);
	if (argc < 2)
		return 2;
	const char* mode = argv[1];

	if (strcmp(mode, "persist") == 0) {
		BNetworkRoster& roster = BNetworkRoster::Default();
		const char* names[] = {"nl2-test-a", "nl2-test-b"};
		for (int i = 0; i < 2; i++) {
			wireless_network network;
			memset(&network, 0, sizeof(network));
			strlcpy(network.name, names[i], sizeof(network.name));
			network.address.SetToLinkLevel((const uint8*)"\x02\0\0\0\0\x01", 6);
			status_t status = roster.AddPersistentNetwork(network);
			printf("add %s: %s\n", names[i], strerror(status));
		}
		uint32 cookie = 0;
		wireless_network network;
		int found = 0;
		for (int i = 0; i < 6; i++) {
			status_t status = roster.GetNextPersistentNetwork(&cookie, network);
			if (status != B_OK) {
				printf("call %d: %s (cookie %" B_PRIu32 ")\n", i + 1,
					strerror(status), cookie);
				break;
			}
			printf("call %d: \"%s\" (cookie now %" B_PRIu32 ")\n", i + 1,
				network.name, cookie);
			found++;
		}
		for (int i = 0; i < 2; i++)
			roster.RemovePersistentNetwork(names[i]);
		printf("%d networks returned in 6 calls\n", found);
		return 0;
	}

	if (strcmp(mode, "persist-null") == 0) {
		wireless_network network;
		status_t status = BNetworkRoster::Default().GetNextPersistentNetwork(
			NULL, network);
		printf("GetNextPersistentNetwork(NULL): %s\n", strerror(status));
		return 0;
	}

	if (strcmp(mode, "copy") == 0) {
		// Copies are built over memory filled with a pattern, so that a
		// member the copy constructor leaves alone shows up.
		BSocket fresh;
		void* memory = malloc(sizeof(BSocket));
		memset(memory, 0x00, sizeof(BSocket));
		BSocket* copy = new(memory) BSocket(fresh);
		printf("fresh socket: InitCheck %s; copy: InitCheck %s\n",
			strerror(fresh.InitCheck()), strerror(copy->InitCheck()));
		copy->~BSocket();

		BSocket bound;
		status_t status = bound.Bind(BNetworkAddress(AF_INET, "127.0.0.1", (uint16)0));
		printf("bound socket: Bind %s, IsBound %d\n", strerror(status),
			bound.IsBound());
		for (int fill = 0; fill < 2; fill++) {
			memset(memory, fill == 0 ? 0x00 : 0xff, sizeof(BSocket));
			copy = new(memory) BSocket(bound);
			printf("copy over 0x%02x: IsBound %d, Listen %s\n",
				fill == 0 ? 0x00 : 0xff, copy->IsBound(),
				strerror(copy->Listen()));
			copy->~BSocket();
		}
		free(memory);
		return 0;
	}

	if (strcmp(mode, "scan-hang") == 0 || strcmp(mode, "scan-leak") == 0) {
		setenv("NL2_FAKE", mode, 1);
		BNetworkDevice device("/dev/net/fake/0");
		int32 ports = count_ports();
		bigtime_t start = system_time();
		status_t status = device.Scan(true, false);
		printf("Scan(true): %s after %.1f s; ports %+" B_PRId32 "\n",
			strerror(status), (system_time() - start) / 1000000.0,
			count_ports() - ports);
		return 0;
	}

	if (strcmp(mode, "scan-real") == 0 && argc > 2) {
		BNetworkDevice device(argv[2]);
		bigtime_t start = system_time();
		status_t status = device.Scan(true, false);
		printf("Scan(true) on %s: %s after %.1f s\n", argv[2],
			strerror(status), (system_time() - start) / 1000000.0);
		return 0;
	}

	if (strcmp(mode, "proxy") == 0) {
		sockaddr_in in;
		memset(&in, 0, sizeof(in));
		in.sin_len = sizeof(in);
		in.sin_family = AF_INET;
		in.sin_port = htons(443);
		in.sin_addr.s_addr = htonl(0x7f000001);
		proxy_case("IPv4 peer from a sockaddr", BNetworkAddress(in));

		sockaddr_in6 in6;
		memset(&in6, 0, sizeof(in6));
		in6.sin6_len = sizeof(in6);
		in6.sin6_family = AF_INET6;
		in6.sin6_port = htons(443);
		in6.sin6_addr = in6addr_loopback;
		proxy_case("IPv6 peer from a sockaddr", BNetworkAddress(in6));

		proxy_case("IPv6 peer from \"::1\"",
			BNetworkAddress(AF_INET6, "::1", 443));
		proxy_case("peer from \"localhost\"",
			BNetworkAddress(AF_INET, "localhost", 443));
		return 0;
	}

	if (strcmp(mode, "route-null") == 0 || strcmp(mode, "route-real") == 0) {
		if (strcmp(mode, "route-null") == 0)
			setenv("NL2_FAKE", mode, 1);
		BNetworkAddress local;
		local.SetToWildcard(AF_INET, 8080);
		status_t status = local.ResolveForDestination(
			BNetworkAddress(AF_INET, "192.168.250.1", 80));
		printf("ResolveForDestination: %s, source %s\n", strerror(status),
			local.ToString().String());
		return 0;
	}

	if (strcmp(mode, "msg-big") == 0) {
		uint16 port;
		int listener = listen_local(AF_INET, &port);
		thread_id thread = spawn_thread(announce_thread, "announcer",
			B_NORMAL_PRIORITY, (void*)(addr_t)listener);
		resume_thread(thread);
		size_t before = area_bytes();
		{
			BSocketMessenger messenger(BNetworkAddress(AF_INET, "127.0.0.1", port));
			snooze(1500000);
			printf("1 GiB announced: areas %+zd MiB after 1.5 s\n",
				(ssize_t)(area_bytes() - before) / (1024 * 1024));
		}
		status_t result;
		wait_for_thread(thread, &result);
		close(listener);
		return 0;
	}

	if (strcmp(mode, "msg-send") == 0) {
		send_case(8 * 1024 * 1024);
		send_case(65 * 1024 * 1024);
		return 0;
	}

	return 2;
}
