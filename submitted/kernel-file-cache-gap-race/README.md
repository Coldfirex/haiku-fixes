# file_cache: write the pending gap before waiting for the modified quota

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## file_cache: write the pending gap before waiting for the modified quota

do_cache_io() collects a run of pages missing from the cache (the gap)
and fills it with satisfy_cache_io() when it reaches a cached page or
the end. Every 32 pages it waits in WaitIfOverQuota() with the cache
unlocked. Meanwhile a page fault through a shared mapping of the same
file can insert a page into that gap; write_to_cache() then inserts a
second page at the same offset:

  PANIC: VMCache::InsertPage(): there's already page 0x... with cache
    offset 14588 in cache 0x...; inserting page 0x...

Write the pages collected so far before unlocking, as is already done
when a cached page ends the gap.

Found with stress-ng 0.21.04 mmaptorture (1 of 12 crashes on a kernel
with the other fixes). Reproducer: shrink and grow a 64 MiB file with
write() while 2 threads fault in a shared mapping of it: the stock
kernel panicked 3 of 3 times (2 VMs) within 200 s; with this change
4 of 4 runs of 110 s (about 3600 rounds each) passed. The quota wait
came with de0a0420a.


