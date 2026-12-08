# kernel/vm: don't wire a file mapping's pages in mlock() only to fail

## Problem
`ftruncate()` panics the kernel with `ASSERT FAILED (VMCache.cpp:1147): page->WiredCount() == 0` in
`VMCache::_FreePageRange()` <- `VMCache::Resize()` <- `file_cache_set_size()` <- `_user_write_stat()`.
`mlock()`/`munlock()` (`user_set_memory_swappable()`) wire the whole range with `lock_memory_etc()` before they look at
the areas' caches; for anything but an anonymous cache they then fail with EINVAL. For a MAP_SHARED file mapping that
faults in and wires file-cache pages for the duration of a call that fails anyway. A truncate of the file in that window
frees a page beyond the new end that is still wired.

## Fix
Check the cache types first and fail with EINVAL without wiring anything. The check after wiring stays (areas replaced in
between). `_FreePageRange()` keeps its upstream TODO about temporarily wired pages in general (e.g. a private file mapping,
or I/O into a buffer that maps the same file); this removes the path stress-ng reaches.

## Test (stress-ng)
- stress-ng 0.21.04 mmaptorture (mlock()s single pages of MAP_SHARED file mappings while it truncates the file): 2 of 9
  runs hit the assertion on a stock hrev60072_2027 kernel with upstream 85c27c4f6 (VM 108, results/wired85.txt).
- mlockrace.c (here): 2 threads mlock()/munlock() pages of a shared file mapping, 1 thread shrinks and grows the file.
  Stock VM 109 (x86): 3 of 3 runs panicked within 30 s. Fixed kernel: see STATUS.

## Standards and other OSes
- POSIX.1-2017 ftruncate(): if the file shrinks, data beyond the new end is discarded; mapped pages beyond it give SIGBUS
  on access. mlock(): may fail with ENOMEM/EPERM/EAGAIN (EINVAL only for alignment); nothing lets a truncate crash.
- Linux: mlock() works on file mappings (populate with FOLL_MLOCK); truncate_inode_pages() removes even pinned pages from
  the page cache and they are freed when the last reference goes, so a pinned page never blocks or crashes truncate.
- FreeBSD: vm_object_page_remove() waits for or skips wired pages (OBJPR_CLEANONLY / vm_page_wired()), unmapping them
  without freeing.
