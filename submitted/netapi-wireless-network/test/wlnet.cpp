/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * BNetworkDevice wireless_network test. libwlfake.so (wlfake.cpp), loaded
 * with LD_PRELOAD, gives libbnetapi's SIOCG80211 requests crafted replies.
 * Run under the guarded heap with the library chosen through LIBRARY_PATH.
 *   wlnet flags      station without privacy, caller's flags all ones,
 *                    a NUL after the SSID
 *   wlnet noname     station without an SSID element, looked up by name
 *   wlnet longssid   station with a 32-byte SSID, rest of the buffer
 *                    not zero
 *   wlnet scan       no station; scan result with a 32-byte SSID, rest of
 *                    the buffer not zero
 *   wlnet real <dev> the real device, read-only: cached scan results and
 *                    the associated network by address and by name
 */


#include <NetworkDevice.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>



static const uint8 kBSSID[6] = {0x02, 0x11, 0x22, 0x33, 0x44, 0x55};


//! Leave copies of \a pattern every 8 bytes, starting at \a shift, in the
//! stack below the caller, where the next calls' locals will live.
static void __attribute__((noinline))
prime_stack(const char* pattern, size_t shift)
{
	volatile char area[16384];
	size_t length = strlen(pattern) + 1;
	for (size_t i = shift; i + length <= sizeof(area); i += 8)
		for (size_t j = 0; j < length; j++)
			area[i + j] = pattern[j];
}


static void
print_network(const char* what, status_t status, wireless_network& network)
{
	if (status != B_OK) {
		printf("%s: %s\n", what, strerror(status));
		return;
	}
	printf("%s: name \"%s\" (%zu chars), flags 0x%" B_PRIx32 ", address %s\n",
		what, network.name, strlen(network.name), network.flags,
		network.address.ToString().String());
}


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	if (argc < 2)
		return 2;
	const char* mode = argv[1];

	if (strcmp(mode, "real") == 0 && argc > 2) {
		BNetworkDevice device(argv[2]);
		printf("IsWireless %d\n", device.IsWireless());
		wireless_network* networks = NULL;
		uint32 count = 0;
		status_t status = device.GetNetworks(networks, count);
		printf("GetNetworks (cached scan results): %s, %" B_PRIu32
			" network(s)\n", strerror(status), count);
		for (uint32 i = 0; i < count; i++) {
			printf("  \"%s\" (%zu chars), flags 0x%" B_PRIx32 "\n",
				networks[i].name, strlen(networks[i].name),
				networks[i].flags);
		}
		delete[] networks;

		wireless_network network;
		BNetworkAddress address;
		uint32 cookie = 0;
		if (device.GetNextAssociatedNetwork(cookie, address) == B_OK) {
			memset(network.name, 'z', sizeof(network.name));
			network.flags = 0xffffffff;
			status = device.GetNetwork(address, network);
			print_network("GetNetwork(associated)", status, network);
			if (status == B_OK) {
				char name[32];
				strlcpy(name, network.name, sizeof(name));
				network.flags = 0xffffffff;
				status = device.GetNetwork(name, network);
				print_network("GetNetwork(name)", status, network);
			}
		}
		return 0;
	}

	setenv("WLNET_FAKE", mode, 1);
	BNetworkDevice device("/dev/net/fake/0");
	wireless_network network;
	memset(network.name, 'z', sizeof(network.name));
	network.flags = 0xffffffff;

	if (strcmp(mode, "flags") == 0 || strcmp(mode, "longssid") == 0) {
		BNetworkAddress address;
		address.SetToLinkLevel(kBSSID, 6);
		status_t status = device.GetNetwork(address, network);
		print_network("GetNetwork(address)", status, network);
		return 0;
	}
	if (strcmp(mode, "noname") == 0) {
		// The station has no SSID; whether the old code's uninitialised name
		// buffer reads "Ghost" depends on where it lies, so try all shifts.
		int matches = 0;
		for (size_t shift = 0; shift < 8; shift++) {
			prime_stack("Ghost", shift);
			memset(network.name, 'z', sizeof(network.name));
			network.flags = 0xffffffff;
			status_t status = device.GetNetwork("Ghost", network);
			if (status == B_OK) {
				matches++;
				print_network("GetNetwork(\"Ghost\") matched", status,
					network);
			}
		}
		printf("GetNetwork(\"Ghost\"): %d of 8 shifts matched the station "
			"without an SSID\n", matches);
		return 0;
	}
	if (strcmp(mode, "scan") == 0) {
		wireless_network* networks = NULL;
		uint32 count = 0;
		status_t status = device.GetNetworks(networks, count);
		printf("GetNetworks: %s, %" B_PRIu32 " network(s)\n",
			strerror(status), count);
		for (uint32 i = 0; i < count; i++)
			print_network("  network", B_OK, networks[i]);
		delete[] networks;
		return 0;
	}
	return 2;
}
