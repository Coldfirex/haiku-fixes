# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/vm: don't wire a file mapping's pages in mlock() only to fail

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 28 insertions(+).
Branch: Coldfirex/Source `kernel-mlock-no-file-wiring`. Part of the stress-ng batch.

### kernel/vm: don't wire a file mapping's pages in mlock() only to fail

mlock() and munlock() (user_set_memory_swappable()) wired the whole range with lock_memory_etc() first and only then looked at the areas' caches: anything but an anonymous cache fails with EINVAL. For a MAP_SHARED file mapping that meant faulting in and wiring pages of the file cache for the duration of a call that was going to fail anyway. A truncate of the file in that window frees the pages beyond the new end, and VMCache::_FreePageRange() finds one still wired:

```
PANIC: ASSERT FAILED (VMCache.cpp:1147): page->WiredCount() == 0
VMCache::_FreePageRange() <- VMCache::Resize() <- file_cache_set_size()
<- _user_write_stat() (ftruncate)
```

Check the cache types before wiring, and fail with EINVAL without touching the pages. The check after wiring stays, for areas replaced in between. (_FreePageRange() has a TODO about temporarily wired pages in general; this removes the way stress-ng reaches it.)

Found with stress-ng 0.21.04 mmaptorture, which mlock()s single pages of MAP_SHARED file mappings while it truncates the file: 2 of 9 runs on a stock kernel with 85c27c4f6 hit the assertion. Reproducer: two threads mlock()/munlock() pages of a shared file mapping while a third shrinks and grows the file; the stock kernel panicked 3 of 3 times within 30 s.


## How this was tested

stress-ng `mmaptorture` WiredCount assertion. mlockrace reproducer: stock 3/3 panics, patched 0/4; mmaptorture 12/12.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

The check runs before lock_memory_etc() without holding the address space lock, so a concurrent mmap(MAP_FIXED) from another thread could still briefly wire file pages (then EINVAL and unlock, as before). mlock() of a file mapping still returns EINVAL; Linux and FreeBSD allow it (feature gap).

Assisted-by: Claude Opus 5.5
