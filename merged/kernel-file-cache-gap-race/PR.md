# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: file_cache: write the pending gap before waiting for the modified quota

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 12 insertions(+).
Branch: Coldfirex/Source `kernel-file-cache-gap-race`. Part of the stress-ng batch.

### file_cache: write the pending gap before waiting for the modified quota

do_cache_io() collects a run of pages missing from the cache (the gap) and fills it with satisfy_cache_io() when it reaches a cached page or the end. Every 32 pages it waits in WaitIfOverQuota() with the cache unlocked. Meanwhile a page fault through a shared mapping of the same file can insert a page into that gap; write_to_cache() then inserts a second page at the same offset:

```
PANIC: VMCache::InsertPage(): there's already page 0x... with cache
  offset 14588 in cache 0x...; inserting page 0x...
```

Write the pages collected so far before unlocking, as is already done when a cached page ends the gap.

Found with stress-ng 0.21.04 mmaptorture (1 of 12 crashes on a kernel with the other fixes). Reproducer: shrink and grow a 64 MiB file with write() while 2 threads fault in a shared mapping of it: the stock kernel panicked 3 of 3 times (2 VMs) within 200 s; with this change 4 of 4 runs of 110 s (about 3600 rounds each) passed. The quota wait came with de0a0420a.


## Revert plan

Revert 4c75ae0. Nothing else depends on it.

## How this was tested

stress-ng `mmaptorture` InsertPage panic. Targeted reproducer: stock panics 3/3, patched 0/4; mmaptorture 12/12 clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
