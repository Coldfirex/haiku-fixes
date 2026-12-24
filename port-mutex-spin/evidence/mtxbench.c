/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mtxbench: kernel mutex contention from userland. N threads of one team do
 * the same kernel operation for a while; prints operations per second.
 *   usage: mtxbench <fault|stat|area|port> <threads> [seconds]
 * fault: each thread creates a 16 MiB area, touches every page, deletes it
 *        (the team's address space and cache locks); counts MiB per second.
 * stat:  stat() of one file (vnode and mount locks).
 * area:  create and delete a 64 KiB area.
 * port:  create_port() and delete_port().
 */

#include <OS.h>

#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>


static const char* sMode;
static bigtime_t sEnd;
static int64 sCount[64];


static void*
worker(void* arg)
{
	int index = (int)(addr_t)arg;
	int64 count = 0;
	while (system_time() < sEnd) {
		if (strcmp(sMode, "fault") == 0) {
			void* address;
			size_t size = 16 * 1024 * 1024;
			area_id area = create_area("mtxbench", &address, B_ANY_ADDRESS,
				size, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA);
			if (area < 0)
				break;
			for (size_t offset = 0; offset < size; offset += B_PAGE_SIZE)
				((volatile char*)address)[offset] = 1;
			delete_area(area);
			count += 16;
		} else if (strcmp(sMode, "stat") == 0) {
			struct stat st;
			stat("/boot/system/lib/libroot.so", &st);
			count++;
		} else if (strcmp(sMode, "area") == 0) {
			void* address;
			area_id area = create_area("mtxbench", &address, B_ANY_ADDRESS,
				64 * 1024, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA);
			if (area < 0)
				break;
			delete_area(area);
			count++;
		} else {
			port_id port = create_port(1, "mtxbench");
			if (port < 0)
				break;
			delete_port(port);
			count++;
		}
	}
	sCount[index] = count;
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc < 3) {
		fprintf(stderr, "usage: %s <fault|stat|area|port> <threads> "
			"[seconds]\n", argv[0]);
		return 1;
	}
	sMode = argv[1];
	int threads = atoi(argv[2]);
	int seconds = argc > 3 ? atoi(argv[3]) : 5;
	if (threads < 1 || threads > 64)
		return 1;

	pthread_t thread[64];
	sEnd = system_time() + seconds * 1000000LL;
	for (int i = 0; i < threads; i++)
		pthread_create(&thread[i], NULL, worker, (void*)(addr_t)i);
	int64 total = 0;
	for (int i = 0; i < threads; i++) {
		pthread_join(thread[i], NULL);
		total += sCount[i];
	}

	printf("%-5s threads %2d: %.0f %s/s\n", sMode, threads,
		(double)total / seconds,
		strcmp(sMode, "fault") == 0 ? "MiB" : "ops");
	return 0;
}
