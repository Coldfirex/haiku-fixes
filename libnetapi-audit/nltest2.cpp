/* libnetapi audit follow-up tests: nltest2 <name> */
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <Message.h>
#include <NetBuffer.h>
#include <NetworkAddress.h>
#include <String.h>

static int
netbuf_bytes(int size)
{
	BMessage in('TEST');
	BString payload;
	payload.SetTo('x', size);
	in.AddString("payload", payload);
	ssize_t flatSize = in.FlattenedSize();
	char* flat = (char*)malloc(flatSize);
	in.Flatten(flat, flatSize);

	BNetBuffer buffer;
	buffer.AppendMessage(in);
	printf("payload %d (flattened %ld, %s path): buffer bytes %s the"
		" flattened message; first 4 bytes '%.4s'\n", size, (long)flatSize,
		flatSize > 2048 ? "heap" : "stack",
		buffer.Size() == (size_t)flatSize
			&& memcmp(buffer.Data(), flat, flatSize) == 0 ? "EQUAL" : "DIFFER from",
		(const char*)buffer.Data());
	free(flat);
	return 0;
}

static int
unflatten32()
{
	uint8 raw[32];
	memset(raw, 0, sizeof(raw));
	raw[0] = 255;
	raw[1] = AF_INET;
	BNetworkAddress address;
	status_t status = address.Unflatten(B_NETWORK_ADDRESS_TYPE, raw,
		sizeof(raw));
	printf("Unflatten 32 bytes with ss_len 255: %s, Length() %lu\n",
		strerror(status), (unsigned long)address.Length());
	return 0;
}

static int
v6()
{
	const char* hosts[] = {"::1", "[::1]", "[::1]:8080", "[fe80::1]:22"};
	for (size_t i = 0; i < 4; i++) {
		BNetworkAddress address(AF_INET6, hosts[i], (uint16)0,
			B_UNCONFIGURED_ADDRESS_FAMILIES | B_NO_ADDRESS_RESOLUTION);
		printf("AF_INET6 %-14s InitCheck %s, ToString(true) %s\n", hosts[i],
			strerror(address.InitCheck()), address.ToString(true).String());
	}
	return 0;
}

static int
stale()
{
	// A constructor whose lookup fails leaves fAddress uninitialised.
	char junk[sizeof(BNetworkAddress)];
	memset(junk, 0, sizeof(junk));
	{
		BNetworkAddress good(AF_INET, "10.1.2.3", 99, B_NO_ADDRESS_RESOLUTION);
		printf("good: %s\n", good.ToString(true).String());
	}
	BNetworkAddress bad(AF_INET, "not an address", 7, B_NO_ADDRESS_RESOLUTION);
	printf("failed lookup: InitCheck %s, Family %d, ToString(true) \"%s\"\n",
		strerror(bad.InitCheck()), bad.Family(), bad.ToString(true).String());
	return 0;
}

int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	if (argc < 2)
		return 2;
	if (!strcmp(argv[1], "netbuf-bytes")) {
		netbuf_bytes(100);
		return netbuf_bytes(4000);
	}
	if (!strcmp(argv[1], "unflatten32"))
		return unflatten32();
	if (!strcmp(argv[1], "v6"))
		return v6();
	if (!strcmp(argv[1], "stale"))
		return stale();
	return 2;
}
