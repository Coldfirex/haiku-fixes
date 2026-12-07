# Unit / regression tests for the BFS + block cache fixes (draft for review)

Goal: every change submitted upstream carries a test that fails before the
fix and passes after it, in a form upstream already uses. Our crash
campaigns and soaks stay as evidence in the commit message / review, but
they are not unit tests (they need a VM, resets, minutes to hours).

## Harnesses that already exist in the tree

1. src/tests/system/kernel/cache/block_cache_test.cpp (SimpleTest,
   libkernelland_emu). It #includes the real kernel block_cache.cpp and
   redirects write_pos/read_pos to test functions, then checks transaction
   and sub-transaction behaviour block by block. Ideal for kernel-side
   block cache changes: deterministic, no disk.
2. src/tests/add-ons/kernel/file_systems/bfs/ (SimpleTests run on Haiku
   against a real BFS volume). Recent precedent in our own fork:
   bfs_concurrent_grow_test.c (b37d5e6d, 2026-11-21) was added together
   with the BFS gap-zeroing fix, with a header comment explaining the bug
   and a usage line. Same pattern fits our fixes.
3. src/tools/bfs_shell (fs_shell): the real BFS sources built for the host,
   operating on an image file, with a checkfs command. Runs on Linux, no
   Haiku needed. Caveat: fs_shell has its own simplified block cache
   (no BlockWriter, no busy_writing_count) and file cache, so it exercises
   BFS logic, not kernel caching or timing.

## Proposed tests per fix

| Fix | Test | Where | Fails on stock by |
|---|---|---|---|
| block cache: sync in bounded runs (stalls) | `test_sync_does_not_block_transactions`: one closed transaction with ~1000 dirty blocks; thread A runs cache_sync_transaction(); the write_pos hook blocks on a semaphore after the first run; thread B calls cache_start_transaction() and must return while A is still writing. Also check: every block written exactly once with the right data, TRANSACTION_WRITTEN notified once, after the last run; a second case with blocks shared between two transactions (the hasLeftOvers path) and several transactions larger than one run. | block_cache_test.cpp (extend) | thread B waits until all ~1000 writes finish (time out -> fail) |
| BFS index updates at ENOSPC (#3) | Small BFS image filled to a few blocks free; loop create/close/rename/attribute writes (indexed attribute) until ENOSPC many times; unmount; checkfs must report 0 errors and every remaining file must be findable through the size/last_modified/name indices (query). | bfs/ SimpleTest on Haiku (mounts an image file); possibly also a bfs_shell script for host CI | stock: "invalid b+tree" / index lookups fail. Needs a check that the repro is deterministic on a small image (the soak needed minutes) |
| BFS journal I/O error (#2) | Needs injected write errors. Option A: bfs_shell build with an fssh command / env var that fails writes to a block range (the log area); then: write files, inject, sync, expect read-only volume, clean unmount, checkfs clean, no abort(). Option B: keep it a Haiku test using a test-only ioctl (not acceptable upstream as-is). Prefer A. | bfs_shell (host) | stock: superblock points at a broken log entry (checkfs/replay) |
| fsync durability + log wrap/full (fsync series) | "Crash" without a crash: in bfs_shell, after fsync() returns, copy the image file while the shell keeps its dirty cache, then mount the copy (journal replay) and check the fsynced data. Small log (mkfs option) to cover wrap/full. Real hardware resets stay as review evidence. | bfs_shell (host) | stock: fsynced data missing in the copy (stock fsync writes neither log nor data) |
| deferred frees (fsync series) | Same snapshot technique: free blocks in a transaction, reuse them, snapshot before the log entry is written; replay must not show the reused blocks as freed/overwritten. | bfs_shell | depends on reproducing the window deterministically; may stay campaign-only |
| #5 used-block count drift | Test once the cause is known (checkfs "volume reports N used blocks"). | - | - |

The stall itself is a latency property, not a pass/fail unit test. The
block cache test covers the mechanism; fsstall (create/delete N files,
print max op latency) could go in as a manual benchmark tool next to
bfs_concurrent_grow_test, without pass/fail.

## Open points to check before writing them

- block_cache_test currently builds and passes on our tree (not run yet:
  both VMs are busy with crash campaigns that reset them).
- libkernelland_emu supports spawning a second thread and semaphores in
  block_cache_test (it should: the cache already starts its notifier
  thread).
- fs_shell snapshot technique: fs_shell's file cache may write file data
  through immediately, which changes what a snapshot contains; the test
  must check only data fsync promises.
- Whether upstream wants tests in the same commit as the fix or as a
  preceding commit (precedent b37d5e6d: same commit).

## 2026-12-03: block_cache_test runs again

On the laptop, fresh RenkuOS clone at a44e5870 (~/t15585/ut/src, x86_64,
gcc 15.3), block_cache_test did NOT compile on stock (bit rot: IORequest.h
include, rw_lock, BOpenHashTable, writev_pos, IORequest link). Repaired:
local src branch block-cache-test-repair 2fda7039a (on a44e5870; patch
also t15585/lap/block-cache-test-repair.patch). Result:
  stock block_cache.cpp:              build ok, 10/10 tests, exit 0
  fix only (chunks e1ddd281 + bounded d9bda480, no timing code):
                                      build ok, 10/10 tests, exit 0
  (the timing branch itself does not build in userland: its STALL_REPORT
  dprintf() is POSIX dprintf there; investigation code only.)
Separate build issue found on the way: libroot's musl misc/ftw.c fails
with gcc 15 (-Wincompatible-pointer-types is an error since gcc 14); worked
around in the clone only with build/jam/UserBuildConfig
"TARGET_CCFLAGS_x86_64 += -Wno-error=incompatible-pointer-types ;".
Not fixed in any branch; candidate for its own small upstream fix.
Next: the new test (transaction start must not wait for a whole sync),
using a write_pos hook that sleeps per block.
2026-12-03 later: new test "Start transaction during sync" (branch
block-cache-test-repair 0942f2437). Results stock -> fix+handoff:
  laptop x86_64 (a44e5870): fail -> pass 20/20
  VM 108 x86_64 (clone 55c23a13): fail 10/10 -> pass 10/10
  VM 109 x86 (secondary arch of gcc2 hybrid, test-only Jamfile harness):
    fail 10/10 -> pass 10/10
