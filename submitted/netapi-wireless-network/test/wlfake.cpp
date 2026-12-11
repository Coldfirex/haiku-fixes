/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * Preloaded with wlnet: answers libbnetapi's SIOCG80211 requests with
 * crafted replies, chosen by the WLNET_FAKE environment variable (the
 * wlnet mode). Without it, or for other requests, the kernel answers.
 */


#include <errno.h>
#include <net/if.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sockio.h>
#include <unistd.h>

#include <SupportDefs.h>

extern "C" {
#	include <compat/sys/cdefs.h>
#	include <compat/sys/ioccom.h>
#	include <net80211/ieee80211_ioctl.h>
}


extern "C" status_t _kern_ioctl(int fd, uint32 op, void* buffer,
	size_t length);


static const char* sMode = "";
static const uint8 kBSSID[6] = {0x02, 0x11, 0x22, 0x33, 0x44, 0x55};
static const char* kLongSSID = "ABCDEFGHIJKLMNOPQRSTUVWXYZ012345";


static size_t
make_station(uint8* buffer, size_t size)
{
	ieee80211req_sta_req* request = (ieee80211req_sta_req*)buffer;
	ieee80211req_sta_info* info = &request->info[0];
	memset(info, 0, sizeof(*info));
	memcpy(info->isi_macaddr, kBSSID, 6);
	info->isi_rssi = 40;
	info->isi_capinfo = 0;
	info->isi_ie_off = sizeof(*info);

	uint8* ie = (uint8*)info + info->isi_ie_off;
	size_t ieLength = 0;
	if (strcmp(sMode, "longssid") == 0) {
		ie[0] = 0;
		ie[1] = 32;
		memcpy(ie + 2, kLongSSID, 32);
		ieLength = 34;
	} else if (strcmp(sMode, "flags") == 0) {
		ie[0] = 0;
		ie[1] = 4;
		memcpy(ie + 2, "Open", 4);
		ieLength = 6;
		// a NUL after the element, so that the old strlcpy() stops there
		memset(ie + ieLength, 0, 4);
	} else {
		// "noname": only a vendor element, no SSID
		ie[0] = 221;
		ie[1] = 3;
		ie[2] = 0x00; ie[3] = 0x11; ie[4] = 0x22;
		ieLength = 5;
	}
	info->isi_ie_len = ieLength;
	info->isi_len = (info->isi_ie_off + ieLength + 3) & ~3;
	return (uint8*)info - buffer + info->isi_len;
}


static size_t
make_scan(uint8* buffer, size_t size)
{
	ieee80211req_scan_result* result = (ieee80211req_scan_result*)buffer;
	memset(result, 0, sizeof(*result));
	memcpy(result->isr_bssid, kBSSID, 6);
	result->isr_rssi = 40;
	result->isr_ssid_len = 32;
	result->isr_ie_off = sizeof(*result);
	memcpy(result + 1, kLongSSID, 32);
	result->isr_len = (sizeof(*result) + 32 + 3) & ~3;
	return result->isr_len;
}


extern "C" int
__ioctl(int fd, ulong op, void* argument, size_t length)
{

	const char* mode = getenv("WLNET_FAKE");
	sMode = mode != NULL ? mode : "";
	if (mode == NULL || op != SIOCG80211) {
		status_t status = _kern_ioctl(fd, op, argument, length);
		if (status < B_OK) {
			errno = status;
			return -1;
		}
		return status;
	}

	ieee80211req* request = (ieee80211req*)argument;
	uint8* buffer = (uint8*)request->i_data;
	size_t size = request->i_len;
	size_t used = 0;
	if (request->i_type == IEEE80211_IOC_STA_INFO) {
		if (strcmp(sMode, "scan") == 0) {
			errno = B_ENTRY_NOT_FOUND;
			return -1;
		}
		used = make_station(buffer, size);
	} else if (request->i_type == IEEE80211_IOC_SCAN_RESULTS) {
		if (strcmp(sMode, "scan") == 0)
			used = make_scan(buffer, size);
	} else {
		fprintf(stderr, "wlnet: unexpected i_type %u (op 0x%lx)\n",
			request->i_type, (unsigned long)op);
		errno = B_BAD_VALUE;
		return -1;
	}
	// What follows the reply in the caller's buffer is whatever the heap
	// handed out; make it a run without a NUL.
	if (strcmp(sMode, "longssid") == 0 || strcmp(sMode, "scan") == 0)
		memset(buffer + used, 'x', size - used);
	request->i_len = used;
	return 0;
}
