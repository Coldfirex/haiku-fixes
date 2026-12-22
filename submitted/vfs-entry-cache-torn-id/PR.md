Title: vfs: read and change a cached entry's node ID in one atomic step

Target: RenkuOS/Source `main`. One commit.

## What is wrong

`EntryCache::Add()` updates an entry that is already in the VFS entry cache while holding only the read lock. `EntryCache::Lookup()` reads entries under the read lock too, so the two run at the same time. The entry's node ID and its "missing" flag were changed and read with separate plain stores and loads:

- On 32-bit x86, a 64-bit `ino_t` is stored and loaded in two halves. A lookup that runs while a missing entry (node ID -1) gets its new node can see half of each. This showed up in a stress run as BFS logging "inode at -4293918710 requested!": 0xffffffff0010000a, the high half of -1 and the low half of the new inode's block.
- On every architecture, a lookup can see a node ID that doesn't match the flag beside it. On x86_64 this shows up as "bfs: inode at -1 requested!": node ID -1 read while the flag already said "not missing".

In both cases `get_vnode()` fails, and without #1738 the lookup returns "General system error".

## The change

A missing entry always has node ID -1: `entry_cache_add_missing()` passes -1 and `entry_cache_add()` passes the real ID. So the flag goes away, a missing entry is marked by its ID (`kMissingNodeID`), and the ID is changed and read in one atomic step. On 64-bit that is `atomic_set64()`/`atomic_get64()`, plain loads and stores, and the layout doesn't change. On 32-bit x86, gcc makes `atomic_get64()`/`atomic_set64()` an 8-byte x87 load and store (`fildll`/`fistpll`). In a syscall these run on the FPU state the user thread left: with a non-empty x87 stack (MMX code without `emms`) they give the integer-indefinite value 0x8000000000000000, and that wrong ID would go into a cache all teams share. So 32-bit uses `lock cmpxchg8b`: `atomic_test_and_set64(&id, 0, 0)` to read, `atomic_get_and_set64()` to write (the gcc 2 build already made `atomic_get64()` a cmpxchg8b). cmpxchg8b is only atomic on an 8-byte aligned address and the i386 ABI aligns an `int64` inside a struct to 4 bytes, so `node_id` is now aligned to 8 (kernel `malloc()` returns 8-byte aligned blocks). `Lookup()` derives "missing" from the one value it read, so the two can't disagree any more.

## Found by / Standard / Other systems

- **Found by:** an occasional "inode at N requested!" line during 32-bit runs of a create/unlink/open reproducer (1 in about 56 million operations). The test below, `entrytear.c`, triggers it reliably: one thread creates (`O_CREAT | O_EXCL`) and unlinks one name in a loop, three threads `stat()` it.
- **Standard:** POSIX `stat()`: the name exists and is found, or it doesn't and the call fails with `ENOENT`.
- **Other systems:** Haiku has the same code. Linux protects 64-bit values against the same tearing on 32-bit SMP with a seqcount (`i_size_read()`/`i_size_write()`). Its dentry cache sets a dentry's inode and its negative/positive type together under the dentry's sequence count (`__d_set_inode_and_type()`), so a lockless lookup doesn't use one without the other.

## Revert plan

Revert d32b366aac; nothing else depends on it and nothing on disk changes. Lookups racing with a create can then again see a torn or mismatched node ID.

## How this was tested

`entrytear.c` (attached below), 3 reader threads, 10 minutes per run, on BFS. The syslog's "requested!" lines were counted before and after each run.

| run | create/unlink cycles | lookups | "inode at ... requested!" |
|---|---|---|---|
| x86_64 stock | 178,041 | 761 M | 17 (all "-1") |
| x86_64 with the fix, run 1 | 173,626 | 794 M | 0 |
| x86_64 with the fix, run 2 | 169,777 | 808 M | 0 |
| 32-bit stock | 69,050 | 740 M | 38 (23 "-1", 15 torn) |
| 32-bit with the fix, run 1 | 164,417 | 771 M | 0 |
| 32-bit with the fix, run 2 | 159,818 | 788 M | 0 |
| laptop (x86_64, NVMe) stock | 2,446,747 | 500 M | 12 (all "-1") |
| laptop with the fix | 2,435,569 | 481 M | 0 |

- The x86_64 runs used stock build 3365 with only the kernel replaced (`main` 76688df9fd is build 3365), the 32-bit runs stock build 3092 (`x86_gcc2h`) with only the kernel replaced, each in a Proxmox/QEMU VM. The x86_64 `EntryCache.o` is byte-identical with and without the alignment attribute, so the x86_64 runs (made before it was added) hold for this version.
- An earlier version without the alignment still showed 4 and 5 torn IDs per 32-bit run: gcc makes the 64-bit atomics one x87 8-byte load or store (`fildll`/`fistpll`), which is only atomic on an 8-byte aligned address, and `node_id` was at offset 4. With the attribute the disassembly shows offset 8, and the torn IDs are gone.
- The laptop runs used stock build 3365 with only the kernel replaced, on the NVMe boot disk. After the fixed run, a stress-ng soak on a fresh BFS USB disk (`filerace`, `dir`, `rename`, `dentry`, `metamix`, two 1-minute runs each) passed 10 of 10, and `checkfs` after each run reported 0 blocks not allocated, already set or to free.
- **The 32-bit cmpxchg8b change (review):** the x86_64 code of this version is the tested one: `objdump -d` of `EntryCache.o` before and after differs only in one constant, a source line number shifted by the new helpers (0x52 vs 0x72). On 32-bit, `main` 4e920a21cf with this commit (and #1656) built for `x86_gcc2h`: the disassembly of `EntryCache::Lookup()` and `Add()` has one `lock cmpxchg8b` each and no `fild`/`fistp`, where the previous version had `fildll`/`fistpll`. Booted on stock build 3092 with only the kernel and bfs replaced (md5 checked at the loaded path), `entrytear <dir> 60 8`: 12,432 cycles, 65.7 M lookups, 0 "requested!"; with `mmx` (an MMX instruction without `emms` before every call): 8,559 cycles, 79.3 M lookups, 0 "requested!". The OTHER results of both runs (25 and 19) are all `EBUSY`, #1738's race. The previous version's kernel under the same `mmx` run is broken: every create fails with `ENOENT` (0 cycles, 530,638 create errors) and no lookup finds the file.
- Builds without warnings in `src/system/kernel/fs` on both.
- The test also reports `stat()` failing with `EBUSY` (a few hundred per run, with and without this change). That is the race #1738 fixes, reached through `stat()` instead of `open()`.

## The test

<details><summary>entrytear.c</summary>

```c
/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * SPDX-License-Identifier: MIT
 */

/*	entrytear <dir> <seconds> <readers> [mmx]

	One thread creates and removes <dir>/x in a loop, so that the VFS entry
	cache entry for "x" keeps changing between missing (node ID -1) and a
	real node. The reader threads stat() "x" without a pause. A correct
	lookup either finds the file or reports B_ENTRY_NOT_FOUND; anything else
	means a lookup saw a node ID that was only partly written, or one that
	did not match the entry's "missing" state.

	With "mmx" (32-bit x86), every thread runs an MMX instruction without
	emms before each call, so that the syscall starts with a full x87 tag
	word: a kernel that loads or stores the node ID through the x87 unit
	then gets the integer-indefinite value 0x8000000000000000.
*/

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>


static char sPath[1024];
static volatile int sStop;
static long sCycles;
static long sCreateErrors;
static int sFirstCreateError;
static int sMMX;


static inline void
leave_mmx_state(void)
{
#ifdef __i386__
	if (sMMX)
		__asm__ __volatile__("pxor %%mm0, %%mm0" ::: "memory");
#endif
}

struct reader {
	pthread_t	thread;
	long		found;
	long		notFound;
	long		other;
	int			firstOther;
};


static void*
creator(void* unused)
{
	while (!sStop) {
		leave_mmx_state();
		int fd = open(sPath, O_CREAT | O_EXCL | O_WRONLY, 0644);
		if (fd < 0) {
			if (sCreateErrors++ == 0)
				sFirstCreateError = errno;
			unlink(sPath);
			continue;
		}
		close(fd);
		unlink(sPath);
		sCycles++;
	}
	return NULL;
}


static void*
reader(void* _reader)
{
	struct reader* reader = (struct reader*)_reader;
	struct stat st;

	while (!sStop) {
		leave_mmx_state();
		if (stat(sPath, &st) == 0)
			reader->found++;
		else if (errno == ENOENT)
			reader->notFound++;
		else {
			if (reader->other++ == 0)
				reader->firstOther = errno;
		}
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc != 4 && !(argc == 5 && strcmp(argv[4], "mmx") == 0)) {
		fprintf(stderr, "usage: %s <dir> <seconds> <readers> [mmx]\n",
			argv[0]);
		return 1;
	}

	snprintf(sPath, sizeof(sPath), "%s/x", argv[1]);
	int seconds = atoi(argv[2]);
	int count = atoi(argv[3]);
	sMMX = argc == 5;
	if (seconds <= 0 || count <= 0 || count > 64)
		return 1;
	unlink(sPath);

	struct reader* readers = calloc(count, sizeof(struct reader));
	pthread_t creatorThread;
	pthread_create(&creatorThread, NULL, creator, NULL);
	for (int i = 0; i < count; i++)
		pthread_create(&readers[i].thread, NULL, reader, &readers[i]);

	sleep(seconds);
	sStop = 1;

	pthread_join(creatorThread, NULL);
	long found = 0, notFound = 0, other = 0;
	int firstOther = 0;
	for (int i = 0; i < count; i++) {
		pthread_join(readers[i].thread, NULL);
		found += readers[i].found;
		notFound += readers[i].notFound;
		other += readers[i].other;
		if (firstOther == 0)
			firstOther = readers[i].firstOther;
	}
	unlink(sPath);

	if (sCreateErrors != 0)
		printf("first create error: %s\n", strerror(sFirstCreateError));
	printf("cycles %ld create errors %ld lookups %ld: found %ld, not found "
		"%ld, OTHER %ld%s%s\n", sCycles, sCreateErrors,
		found + notFound + other, found, notFound, other,
		other != 0 ? " first: " : "", other != 0 ? strerror(firstOther) : "");
	return other != 0 ? 2 : 0;
}
```

Build: `gcc -O2 -Wall -o entrytear entrytear.c -lpthread` (on 32-bit: `setarch x86 gcc ...`). Run: `entrytear <dir on BFS> 600 3` (add `mmx` as a 5th argument on 32-bit to run with a dirty x87 state), then count the new "requested!" lines in `/var/log/syslog`.

</details>

## Known limits

- Without #1738, a lookup that finds a cached entry whose node is being deleted can still fail with `EBUSY`; that is #1738's fix, not this one.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


