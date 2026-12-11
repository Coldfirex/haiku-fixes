/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * Preloaded (first) with nl2: answers some of libbnetapi's ioctls with
 * crafted replies, chosen by the NL2_FAKE environment variable. All other
 * requests go to the kernel.
 *   scan-hang   SIOCS80211 scan requests succeed; the end is never reported
 *   scan-leak   scan requests fail with ENXIO, bringing the WLAN up with EIO
 *   route-null  SIOCGETRT returns a route without a source address
 */


#include <errno.h>
#include <net/if.h>
#include <net/route.h>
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


extern "C" int
__ioctl(int fd, ulong op, void* argument, size_t length)
{
	const char* mode = getenv("NL2_FAKE");
	if (mode != NULL && op == SIOCS80211) {
		ieee80211req* request = (ieee80211req*)argument;
		if (strcmp(mode, "scan-hang") == 0
			&& request->i_type == IEEE80211_IOC_SCAN_REQ)
			return 0;
		if (strcmp(mode, "scan-leak") == 0) {
			if (request->i_type == IEEE80211_IOC_SCAN_REQ) {
				errno = ENXIO;
				return -1;
			}
			if (request->i_type == IEEE80211_IOC_HAIKU_COMPAT_WLAN_UP) {
				errno = EIO;
				return -1;
			}
		}
	}
	if (mode != NULL && op == SIOCGETRT && strcmp(mode, "route-null") == 0) {
		route_entry* route = (route_entry*)argument;
		route->mask = NULL;
		route->gateway = NULL;
		route->source = NULL;
		route->flags = 0;
		return 0;
	}

	status_t status = _kern_ioctl(fd, op, argument, length);
	if (status < B_OK) {
		errno = status;
		return -1;
	}
	return status;
}
