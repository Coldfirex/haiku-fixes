/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * BNetworkAddressResolver cache eviction order. The cache holds 256 entries
 * and evicts item 0 when full; a hit is meant to move its entry to the end
 * (most recently used). Each port number is its own cache entry, and
 * 127.0.0.1 resolves without DNS.
 *
 * Fill the cache with ports 1..256, hit port 1 again, add port 257 (one
 * eviction). LRU evicts port 2; FIFO evicts port 1. Then look up port 2
 * first and port 1 second: a hit returns the same resolver object (we keep
 * a reference, so the pointer cannot be reused).
 */

#include <stdio.h>
#include <sys/socket.h>

#include <NetworkAddressResolver.h>


typedef BReference<const BNetworkAddressResolver> Ref;


static Ref
Lookup(uint16 port)
{
	return BNetworkAddressResolver::Resolve(AF_INET, "127.0.0.1", port, 0);
}


int
main()
{
	Ref first = Lookup(1);
	Ref second = Lookup(2);
	if (first.Get() == NULL || second.Get() == NULL) {
		printf("FAIL: lookup failed\n");
		return 2;
	}
	for (uint16 port = 3; port <= 256; port++)
		Lookup(port);

	// The only lookup between filling and evicting: a hit on port 1, which
	// should make it the most recently used. Then force one eviction.
	bool hit1 = Lookup(1).Get() == first.Get();
	printf("full cache, port 1 hit: %s\n", hit1 ? "yes" : "no");
	Lookup(257);

	bool kept2 = Lookup(2).Get() == second.Get();
	bool kept1 = Lookup(1).Get() == first.Get();
	printf("after one eviction: port 2 %s, port 1 %s\n",
		kept2 ? "kept" : "evicted", kept1 ? "kept" : "evicted");

	bool lru = hit1 && !kept2 && kept1;
	printf("%s: cache is %s\n", lru ? "PASS" : "FAIL",
		lru ? "LRU" : (hit1 && kept2 && !kept1) ? "FIFO" : "?");
	return lru ? 0 : 1;
}
