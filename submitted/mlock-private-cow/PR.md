kernel/vm: copy a private mapping's pages before mlock() wires them

Depends on #1088 (this branch is on top of it; the first commit is #1088's).
Follow-up to the MAP_PRIVATE route noted in #1088's review.

`mlock()` (`user_set_memory_swappable()`) wires its range only to fault
the pages in, then marks them unswappable in the area's top cache. For a
`MAP_PRIVATE` file mapping that top cache is anonymous, with the file's
cache as its source. So a read wiring reached the file's pages, and a
truncate of the file in the meantime freed a page that was still wired:

```
PANIC: ASSERT FAILED (VMCache.cpp:1147): page->WiredCount() == 0
```

This change handles the range one area at a time:

- An area with a source cache (copy-on-write) is wired for writing.
  That copies its pages into the area's own cache first, so the file's
  pages are never wired. Linux's `mlock()` does the same for private
  writable mappings (it populates them with `FOLL_WRITE`).
- A read-only copy-on-write area is not wired. Only the area's own cache
  can be marked anyway.
- `munlock()` no longer wires: clearing the bits needs no resident
  pages.
- Plain anonymous areas are wired as before.

This also makes `mlock()` effective after `fork()`. The page writer
checks the no-swap bits of the cache that holds the page
(`vm_page_writer.cpp`), and a copy-on-write area's pages used to stay in
the shared source cache, where the area's bits don't apply.

`mlock()`'s results don't change: private mappings still lock (POSIX
`mlock()`), writes to them stay private, and shared file mappings still
fail with `EINVAL` (#1088). Haiku has the same code.

## Known limits

- The range is handled area by area, so when a later area fails (for
  example `lock_memory_etc()` returns an error), the earlier areas are
  already marked. Before, a wiring error left everything unchanged; a
  failing `SetCanSwapPages()` already stopped partway. POSIX leaves the
  state after a failed `mlock()` unspecified, and Linux also stops
  partway.
- Other `lock_memory_etc()` callers that read-wire a private file mapping
  (drivers locking a user buffer) can still meet a concurrent truncate.
  `VMCache::_FreePageRange()` has a TODO about temporarily wired pages;
  this change only removes the `mlock()` route.

## Revert plan

One commit, `src/system/kernel/vm/vm.cpp` and a comment in the #1088
test: `git revert` it. Nothing depends on it. `mlock()` of a private file
mapping can then panic again under a concurrent truncate.

## How this was tested

`src/tests/system/kernel/mlock_truncate_race_test` (from #1088), private
and shared modes, on an x86_64 VM. The kernel was built from the
installed release plus #1096, 85c27c4f69 and #1083 (needed on that
older base) and #1088. `lock_memory_etc()`, `unlock_memory_etc()`,
`user_set_memory_swappable()` and `VMArea::Unwire()` are identical
between that tree and this branch on main.

| | stock | with #1088 + this |
|---|---|---|
| private, 120 s | panics (WiredCount), every run | 3/3 clean, ~1.5 M mlock() and ~3 M truncates each |
| shared, 60 s | panics | 2/2 clean (EINVAL, as #1088) |

A behaviour check (`mlock()`/`munlock()` on private read-write,
private read-only, shared, anonymous and forked copy-on-write memory;
file contents and privacy of writes) gives the same results before and
after.

`stress-ng --mlock 2 --mmaptorture 2 --mlockmany 1` runs the VM out of
memory, with and without this change (no panic). There is no
`RLIMIT_MEMLOCK` yet, so these stressors can lock all RAM.

x86_gcc2: `kernel_x86` builds with gcc 2.95.3, no warnings in vm.cpp.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Assisted-by: Claude Opus 5.5
