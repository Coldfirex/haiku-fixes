/*
 * libnetapi audit tests. Each sub-test runs alone: nltest <name>.
 * Build: see nltest.sh.
 */

#include <errno.h>
#include <new>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Message.h>
#include <NetAddress.h>
#include <NetBuffer.h>
#include <NetEndpoint.h>
#include <NetworkAddress.h>
#include <OS.h>
#include <Socket.h>
#include <SocketMessenger.h>
#include <String.h>


static int
netbuf_msg(int size)
{
	BMessage in('TEST');
	BString payload;
	payload.SetTo('x', size);
	in.AddString("payload", payload);

	BNetBuffer buffer;
	status_t status = buffer.AppendMessage(in);
	printf("payload %d: flattened %ld, AppendMessage %s, buffer size %lu\n",
		size, (long)in.FlattenedSize(), strerror(status),
		(unsigned long)buffer.Size());

	BMessage out;
	status = buffer.RemoveMessage(out);
	BString got;
	out.FindString("payload", &got);
	printf("  RemoveMessage %s, what %s, payload match %s\n", strerror(status),
		out.what == 'TEST' ? "ok" : "WRONG",
		got == payload ? "yes" : "NO");
	return 0;
}


static int
netbuf_archive()
{
	BNetBuffer buffer(64);
	buffer.AppendData("hello", 5);
	printf("buffer Size() %lu, BytesRemaining() %lu\n",
		(unsigned long)buffer.Size(), (unsigned long)buffer.BytesRemaining());

	BMessage archive;
	status_t status = buffer.Archive(&archive);
	const void* data;
	ssize_t size = 0;
	archive.FindData("buffer", B_RAW_TYPE, &data, &size);
	printf("Archive %s, archived bytes %ld (want 5), has class %s\n",
		strerror(status), (long)size,
		archive.HasString("class") ? "yes" : "no");

	BArchivable* object = BNetBuffer::Instantiate(&archive);
	printf("Instantiate -> %s\n", object != NULL ? "object" : "NULL");
	return 0;
}


static int
netaddr_archive()
{
	BNetAddress address("127.0.0.1", 80);
	BMessage archive;
	status_t status = address.Archive(&archive);
	printf("Archive %s, has class %s\n", strerror(status),
		archive.HasString("class") ? "yes" : "no");
	BArchivable* object = BNetAddress::Instantiate(&archive);
	printf("Instantiate -> %s\n", object != NULL ? "object" : "NULL");

	// BNetAddress(BMessage*) leaves fInit unset when a field is missing.
	BMessage empty;
	for (int fill = 0; fill < 2; fill++) {
		void* memory = malloc(sizeof(BNetAddress));
		memset(memory, fill == 0 ? 0 : 0xff, sizeof(BNetAddress));
		BNetAddress* fromEmpty = new(memory) BNetAddress(&empty);
		printf("empty archive, memory filled 0x%02x: InitCheck %s\n",
			fill == 0 ? 0 : 0xff,
			fromEmpty->InitCheck() == B_OK ? "B_OK (wrong)" : "error (right)");
		fromEmpty->~BNetAddress();
		free(memory);
	}
	return 0;
}


static int
prefix()
{
	const int lengths[] = {48, 52, 60, 63, 64, 126, 128};
	for (size_t i = 0; i < sizeof(lengths) / sizeof(lengths[0]); i++) {
		BNetworkAddress mask;
		mask.SetToMask(AF_INET6, lengths[i]);
		printf("inet6 /%d -> %s -> PrefixLength %ld\n", lengths[i],
			mask.ToString().String(), (long)mask.PrefixLength());
	}
	BNetworkAddress mask;
	mask.SetToMask(AF_INET, 20);
	printf("inet /20 -> %s -> PrefixLength %ld\n", mask.ToString().String(),
		(long)mask.PrefixLength());
	return 0;
}


static int
linkparse(int octets)
{
	BString text;
	for (int i = 0; i < octets; i++) {
		if (i > 0)
			text << ":";
		char hex[4];
		snprintf(hex, sizeof(hex), "%02x", (i + 0x10) & 0xff);
		text << hex;
	}
	BNetworkAddress* address = new BNetworkAddress;
	status_t status = address->SetTo(AF_LINK, text.String(), (uint16)0);
	printf("%d octets: SetTo %s, LinkLevelAddressLength %lu\n", octets,
		strerror(status), (unsigned long)address->LinkLevelAddressLength());
	fflush(stdout);
	printf("  HostName() = \"%s\" (input was %ld chars)\n",
		address->HostName().String(), (long)text.Length());
	fflush(stdout);
	delete address;
	printf("  deleted ok\n");
	return 0;
}


static int
unflatten()
{
	uint8 raw[16];
	memset(raw, 0, sizeof(raw));
	raw[0] = 255;		// ss_len
	raw[1] = AF_INET;	// ss_family

	BNetworkAddress* source = new BNetworkAddress;
	status_t status = source->Unflatten(B_NETWORK_ADDRESS_TYPE, raw,
		sizeof(raw));
	printf("Unflatten 16 bytes with ss_len 255: %s, Length() %lu,"
		" FlattenedSize() %ld (sockaddr_storage is %lu)\n", strerror(status),
		(unsigned long)source->Length(), (long)source->FlattenedSize(),
		(unsigned long)sizeof(sockaddr_storage));
	fflush(stdout);

	BNetworkAddress* copy = new BNetworkAddress;
	*copy = *source;
	printf("  operator= copied %lu bytes into a %lu byte field\n",
		(unsigned long)source->Length(),
		(unsigned long)sizeof(sockaddr_storage));
	fflush(stdout);
	delete copy;
	delete source;
	printf("  deleted ok\n");
	return 0;
}


static int
less()
{
	const uint8 six[6] = {1, 2, 3, 4, 5, 6};
	const uint8 eight[8] = {1, 2, 3, 4, 5, 6, 7, 8};
	BNetworkAddress a, b;
	a.SetToLinkLevel(six, sizeof(six));
	b.SetToLinkLevel(eight, sizeof(eight));
	printf("a(6 bytes) < b(8 bytes): %s, b < a: %s (both true = not a"
		" strict ordering)\n", a < b ? "true" : "false",
		b < a ? "true" : "false");
	return 0;
}


struct server_args {
	BSocket*	listener;
	size_t		size;
	status_t	status;
	size_t		received;
};


static status_t
server_thread(void* data)
{
	server_args* args = (server_args*)data;
	BAbstractSocket* accepted;
	args->status = args->listener->Accept(accepted);
	if (args->status != B_OK)
		return args->status;

	BSocketMessenger messenger(*(BSocket*)accepted);
	delete accepted;
	BMessage message;
	args->status = messenger.ReceiveMessage(message, 20000000);
	const void* data2;
	ssize_t size = 0;
	if (args->status == B_OK)
		message.FindData("blob", B_RAW_TYPE, &data2, &size);
	args->received = size;
	return B_OK;
}


static int
sockmsg(size_t size)
{
	BSocket listener;
	BNetworkAddress local;
	local.SetToLoopback(AF_INET, 0);
	if (listener.Bind(local, true) != B_OK || listener.Listen() != B_OK) {
		printf("listen failed\n");
		return 1;
	}

	server_args args = {&listener, size, B_ERROR, 0};
	thread_id thread = spawn_thread(server_thread, "server", B_NORMAL_PRIORITY,
		&args);
	resume_thread(thread);

	BSocketMessenger client(listener.Local(), 5000000);
	char* blob = (char*)malloc(size);
	memset(blob, 'b', size);
	BMessage message('BLOB');
	message.AddData("blob", B_RAW_TYPE, blob, size, false);
	status_t sendStatus = client.SendMessage(message);

	status_t exitValue;
	wait_for_thread(thread, &exitValue);
	printf("%8lu byte message: SendMessage %s, receiver %s, received %lu"
		" bytes\n", (unsigned long)size, strerror(sendStatus),
		strerror(args.status), (unsigned long)args.received);
	free(blob);
	return 0;
}


static int
endpoint_bind()
{
	BNetEndpoint first;
	if (first.Bind(0) != B_OK) {
		printf("first bind failed\n");
		return 1;
	}
	unsigned short port = 0;
	in_addr addr;
	first.LocalAddr().GetAddr(addr, &port);
	first.Listen();

	BNetEndpoint second;
	status_t status = second.Bind(port);
	printf("second Bind(%u): %s, Error() %d = \"%s\" (want EADDRINUSE"
		" = \"%s\")\n", port, strerror(status), second.Error(),
		second.ErrorStr(), strerror(EADDRINUSE));
	return 0;
}


static int
bracket()
{
	const char* hosts[] = {"127.0.0.1:8080", "[::1]:8080", "[::1]", "::1"};
	for (size_t i = 0; i < sizeof(hosts) / sizeof(hosts[0]); i++) {
		BNetworkAddress address(hosts[i]);
		printf("%-16s InitCheck %s, ToString(true) %s\n", hosts[i],
			strerror(address.InitCheck()), address.ToString(true).String());
	}
	return 0;
}


int
main(int argc, char** argv)
{
	if (argc < 2)
		return 2;
	const char* name = argv[1];
	setvbuf(stdout, NULL, _IONBF, 0);

	if (!strcmp(name, "netbuf-msg")) {
		netbuf_msg(100);
		return netbuf_msg(4000);
	}
	if (!strcmp(name, "netbuf-archive"))
		return netbuf_archive();
	if (!strcmp(name, "netaddr-archive"))
		return netaddr_archive();
	if (!strcmp(name, "prefix"))
		return prefix();
	if (!strcmp(name, "linkparse"))
		return linkparse(argc > 2 ? atoi(argv[2]) : 6);
	if (!strcmp(name, "unflatten"))
		return unflatten();
	if (!strcmp(name, "less"))
		return less();
	if (!strcmp(name, "sockmsg"))
		return sockmsg(argc > 2 ? strtoul(argv[2], NULL, 10) : 1024);
	if (!strcmp(name, "endpoint-bind"))
		return endpoint_bind();
	if (!strcmp(name, "bracket"))
		return bracket();
	return 2;
}
