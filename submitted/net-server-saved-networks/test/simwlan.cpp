// Makes the device in $SIMWLAN look like a wireless one without a link. The
// networks "in range" are the lines "name mode mac" of ~/nsd/air.
#include <NetworkDevice.h>
#include <NetworkInterface.h>
#include <NetworkNotifications.h>
#include <Looper.h>
#include <Message.h>
#include <OS.h>
#include <net/if.h>
#include <net/if_media.h>
#include <new>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static bool sim(const char* n)
{ const char* s = getenv("SIMWLAN"); return s != NULL && strcmp(s, n) == 0; }

static uint32 air(wireless_network* list)
{
	FILE* f = fopen("/boot/home/nsd/air", "r");
	if (f == NULL) return 0;
	uint32 n = 0; char name[32], mac[32]; unsigned mode;
	while (n < 8 && fscanf(f, "%31s %u %31s", name, &mode, mac) == 3) {
		wireless_network& w = list[n++];
		strlcpy(w.name, name, sizeof(w.name)); w.address.SetTo(AF_LINK, mac);
		w.noise_level = 0; w.signal_strength = 50; w.flags = mode != 0 ? B_NETWORK_IS_ENCRYPTED : 0;
		w.authentication_mode = mode == 9 ? 0 : mode; w.cipher = w.group_cipher = w.key_mode = 0;
	}
	fclose(f);
	return n;
}

bool BNetworkDevice::IsWireless()
{ return sim(Name()); }
bool BNetworkDevice::HasLink() const
{ return !sim(Name()) && (Flags() & IFF_LINK) != 0; }
bool BNetworkInterface::HasLink() const
{ return !sim(Name()) && (Flags() & IFF_LINK) != 0; }

status_t BNetworkDevice::Scan(bool, bool)
{
	if (!sim(Name())) return B_ERROR;
	printf("SIM scan\n");
	BLooper* looper = BLooper::LooperForThread(find_thread(NULL));
	if (looper != NULL) {
		BMessage m(B_NETWORK_MONITOR);
		m.AddInt32("opcode", B_NETWORK_WLAN_SCANNED);
		m.AddString("device", Name());
		looper->PostMessage(&m);
	}
	return B_OK;
}

status_t BNetworkDevice::GetNetworks(wireless_network*& networks, uint32& count)
{
	if (!sim(Name())) return B_ERROR;
	networks = new wireless_network[8]; count = air(networks);
	return B_OK;
}
status_t BNetworkDevice::GetNetwork(const char* name, wireless_network& network)
{
	wireless_network l[8]; uint32 n = sim(Name()) && name != NULL ? air(l) : 0;
	for (uint32 i = 0; i < n; i++)
		if (strcmp(l[i].name, name) == 0) { network = l[i]; return B_OK; }
	return B_ENTRY_NOT_FOUND;
}
status_t BNetworkDevice::GetNetwork(const BNetworkAddress& a, wireless_network& network)
{
	wireless_network l[8]; uint32 n = sim(Name()) ? air(l) : 0;
	for (uint32 i = 0; i < n; i++)
		if (l[i].address == a) { network = l[i]; return B_OK; }
	return B_ENTRY_NOT_FOUND;
}
