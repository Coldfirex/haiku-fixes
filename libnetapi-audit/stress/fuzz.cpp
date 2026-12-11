/*
 * libnetapi fuzz: feed random input to the BNetworkAddress parsers and then
 * use every accessor on the result. Run under the guarded heap.
 * Usage: fuzz <iterations> <seed>
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <NetworkAddress.h>
#include <String.h>


static uint32 sState;

static uint32
rnd()
{
	// xorshift32, so runs are repeatable from the seed
	sState ^= sState << 13;
	sState ^= sState >> 17;
	sState ^= sState << 5;
	return sState;
}


static void
exercise(BNetworkAddress& address)
{
	// Every accessor, on a heap copy so the guarded heap sees overruns.
	BNetworkAddress* copy = new BNetworkAddress;
	*copy = address;
	BNetworkAddress constructed(address);

	volatile size_t sink = 0;
	sink += copy->Length() + copy->Family() + copy->Port();
	sink += copy->ToString(true).Length();
	sink += copy->HostName().Length();
	sink += copy->IsEmpty() + copy->IsWildcard() + copy->IsBroadcast()
		+ copy->IsMulticast() + copy->IsLinkLocal();
	sink += copy->PrefixLength();
	if (copy->Family() == AF_LINK) {
		sink += copy->LinkLevelAddressLength();
		sink += copy->LinkLevelInterface().Length();
	}
	sink += (*copy == constructed) + (*copy < constructed)
		+ (constructed < *copy);

	ssize_t size = copy->FlattenedSize();
	if (size >= 0 && size < 4096) {
		uint8* flat = (uint8*)malloc(size > 0 ? size : 1);
		if (copy->Flatten(flat, size) == B_OK) {
			BNetworkAddress back;
			back.Unflatten(B_NETWORK_ADDRESS_TYPE, flat, size);
			sink += back.Length();
		}
		free(flat);
	}
	delete copy;
	(void)sink;
}


static void
random_text(BString& text)
{
	static const char kChars[] = "0123456789abcdefABCDEF:.[]%/ xyz-";
	int length = rnd() % 400;
	char* buffer = text.LockBuffer(length + 1);
	for (int i = 0; i < length; i++)
		buffer[i] = kChars[rnd() % (sizeof(kChars) - 1)];
	buffer[length] = '\0';
	text.UnlockBuffer(length);
}


static void
random_link(BString& text)
{
	int octets = 1 + rnd() % 140;
	for (int i = 0; i < octets; i++) {
		char hex[4];
		snprintf(hex, sizeof(hex), "%02x", rnd() & 0xff);
		if (i > 0)
			text << ":";
		text << hex;
	}
}


int
main(int argc, char** argv)
{
	long iterations = argc > 1 ? atol(argv[1]) : 100000;
	sState = argc > 2 ? strtoul(argv[2], NULL, 10) : 1;
	if (sState == 0)
		sState = 1;

	uint8 raw[300];
	for (long i = 0; i < iterations; i++) {
		BNetworkAddress address;
		switch (rnd() % 5) {
			case 0:
			case 1:
			{
				// Unflatten random bytes, with a believable family half
				// the time.
				int size = rnd() % sizeof(raw);
				for (int j = 0; j < size; j++)
					raw[j] = rnd();
				if (size > 1 && (rnd() & 1)) {
					static const uint8 kFamilies[]
						= {AF_INET, AF_INET6, AF_LINK, AF_UNSPEC};
					raw[1] = kFamilies[rnd() % 4];
				}
				address.Unflatten(B_NETWORK_ADDRESS_TYPE, raw, size);
				break;
			}
			case 2:
			{
				BString text;
				random_link(text);
				address.SetTo(AF_LINK, text.String(), (uint16)0);
				break;
			}
			case 3:
			{
				BString text;
				random_text(text);
				static const int kFamilies[] = {AF_UNSPEC, AF_INET, AF_INET6};
				address.SetTo(kFamilies[rnd() % 3], text.String(),
					(uint16)(rnd() & 0xffff),
					B_NO_ADDRESS_RESOLUTION | B_UNCONFIGURED_ADDRESS_FAMILIES);
				break;
			}
			case 4:
			{
				uint8 link[200];
				size_t length = rnd() % sizeof(link);
				for (size_t j = 0; j < length; j++)
					link[j] = rnd();
				address.SetToLinkLevel(link, length);
				break;
			}
		}
		exercise(address);
		if (i % 20000 == 0)
			printf("  %ld\n", i);
	}
	printf("fuzz: %ld iterations, seed %s, no crash\n", iterations,
		argc > 2 ? argv[2] : "1");
	return 0;
}
