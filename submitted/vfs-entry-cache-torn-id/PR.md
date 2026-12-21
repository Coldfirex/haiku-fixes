Title: vfs: read and change a cached entry's node ID in one atomic step

Target: RenkuOS/Source `main`. One commit.

## What is wrong

`EntryCache::Add()` updates an entry that is already in the VFS entry
cache while holding only the read lock. `EntryCache::Lookup()` reads
entries under the read lock too, so the two run at the same time. The
entry's node ID and its "missing" flag were changed and read with
separate plain stores and loads:

- On 32-bit x86, a 64-bit `ino_t` is stored and loaded in two halves. A
  lookup that runs while a missing entry (node ID -1) gets its new node
  can see half of each. This showed up in a stress run as BFS logging
  "inode at -4293918710 requested!": 0xffffffff0010000a, the high half
  of -1 and the low half of the new inode's block.
- On every architecture, a lookup can see a node ID that doesn't match
  the flag beside it. On x86_64 this shows up as
  "bfs: inode at -1 requested!": node ID -1 read while the flag already
  said "not missing".

In both cases `get_vnode()` fails, and without #1738 the lookup returns
"General system error".

## The change

A missing entry always has node ID -1: `entry_cache_add_missing()`
passes -1 and `entry_cache_add()` passes the real ID. So the flag goes
away, a missing entry is marked by its ID (`kMissingNodeID`), and the
ID is changed with `atomic_set64()` and read with `atomic_get64()`. On
64-bit these are plain loads and stores. On 32-bit x86, gcc makes them a
single 8-byte x87 load or store, which is only atomic on an 8-byte
aligned address; the i386 ABI aligns an `int64` inside a struct to 4
bytes, so `node_id` is now aligned to 8 (kernel `malloc()` returns
8-byte aligned blocks). The layout on 64-bit doesn't change.
`Lookup()` derives "missing" from the one value it read, so the two
can't disagree any more.

## Found by / Standard / Other systems

- **Found by:** an occasional "inode at N requested!" line during
  32-bit runs of a create/unlink/open reproducer (1 in about 56 million
  operations). The test below, `entrytear.c`, triggers it reliably: one
  thread creates (`O_CREAT | O_EXCL`) and unlinks one name in a loop,
  three threads `stat()` it.
- **Standard:** POSIX `stat()`: the name exists and is found, or it
  doesn't and the call fails with `ENOENT`.
- **Other systems:** Haiku has the same code. Linux protects 64-bit
  values against the same tearing on 32-bit SMP with a seqcount
  (`i_size_read()`/`i_size_write()`). Its dentry cache sets a dentry's
  inode and its negative/positive type together under the dentry's
  sequence count (`__d_set_inode_and_type()`), so a lockless lookup
  doesn't use one without the other.

## Revert plan

Revert 6e2310a1fa; nothing else depends on it and nothing on disk changes.
Lookups racing with a create can then again see a torn or mismatched node
ID.

## How this was tested

`entrytear.c` (attached below), 3 reader threads, 10 minutes per run,
on BFS. The syslog's "requested!" lines were counted before and after
each run.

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

- The x86_64 runs used stock build 3365 with only the kernel replaced
  (`main` 76688df9fd is build 3365), the 32-bit runs stock build 3092
  (`x86_gcc2h`) with only the kernel replaced, each in a Proxmox/QEMU VM.
  The x86_64 `EntryCache.o` is byte-identical with and without the
  alignment attribute, so the x86_64 runs (made before it was added)
  hold for this version.
- An earlier version without the alignment still showed 4 and 5 torn
  IDs per 32-bit run: gcc makes the 64-bit atomics one x87 8-byte load
  or store (`fildll`/`fistpll`), which is only atomic on an 8-byte
  aligned address, and `node_id` was at offset 4. With the attribute
  the disassembly shows offset 8, and the torn IDs are gone.
- The laptop runs used stock build 3365 with only the kernel replaced, on
  the NVMe boot disk. After the fixed run, a stress-ng soak on a fresh
  BFS USB disk (`filerace`, `dir`, `rename`, `dentry`, `metamix`, two
  1-minute runs each) passed 10 of 10, and `checkfs` after each run
  reported 0 blocks not allocated, already set or to free.
- Builds without warnings in `src/system/kernel/fs` on both.
- The test also reports `stat()` failing with `EBUSY` (a few hundred per
  run, with and without this change). That is the race #1738 fixes,
  reached through `stat()` instead of `open()`.

## The test

<details><summary>entrytear.c</summary>

```c
/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * SPDX-License-Identifier: MIT
 */

/*	entrytear <dir> <seconds> <readers>

	One thread creates and removes <dir>/x in a loop, so that the VFS entry
	cache entry for "x" keeps changing between missing (node ID -1) and a
	real node. The reader threads stat() "x" without a pause. A correct
	lookup either finds the file or reports B_ENTRY_NOT_FOUND; anything else
	means a lookup saw a node ID that was only partly written, or one that
	did not match the entry's "missing" state.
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
		int fd = open(sPath, O_CREAT | O_EXCL | O_WRONLY, 0644);
		if (fd < 0) {
			sCreateErrors++;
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
	if (argc != 4) {
		fprintf(stderr, "usage: %s <dir> <seconds> <readers>\n", argv[0]);
		return 1;
	}

	snprintf(sPath, sizeof(sPath), "%s/x", argv[1]);
	int seconds = atoi(argv[2]);
	int count = atoi(argv[3]);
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

	printf("cycles %ld create errors %ld lookups %ld: found %ld, not found "
		"%ld, OTHER %ld%s%s\n", sCycles, sCreateErrors,
		found + notFound + other, found, notFound, other,
		other != 0 ? " first: " : "", other != 0 ? strerror(firstOther) : "");
	return other != 0 ? 2 : 0;
}
```

Build: `gcc -O2 -Wall -o entrytear entrytear.c -lpthread` (on 32-bit:
`setarch x86 gcc ...`). Run: `entrytear <dir on BFS> 600 3`, then count
the new "requested!" lines in `/var/log/syslog`.

</details>

## Known limits

- Without #1738, a lookup that finds a cached entry whose node is being
  deleted can still fail with `EBUSY`; that is #1738's fix, not this
  one.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
