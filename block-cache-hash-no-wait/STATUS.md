# block_cache: resize the hash tables without waiting for memory (branch block-cache-hash-no-wait, c2c9f2a21f)

State 2026-12-29: PR #2427 ready for review (needs 2 approvals), one commit on main 2b1ab1a2f1. All testing and reviews are done.

- The low memory handler shrinks the block hash table under cache->lock. Its malloc() could wait for memory that only this handler can free.
- The allocator now uses HEAP_DONT_WAIT_FOR_MEMORY. The first table of a new cache may still wait.
- /code-review medium: no important findings.
- Compiles on x86_64. Missing: tests on both architectures, with counters for grown, shrunk and failed resizes.
- Code reviewer, 2026-12-26: code correct. Merge order: also needs #2184 (freeing a buffer can shrink a slab hash table and wait, same lock), and #2183
  (a failed no-wait allocation can panic without it; #2183 is NOT in this branch, only in the test builds). Checked in the code.
- The PR must only claim the resize: NewBlock(), BlockWriter::Add() and others still wait with the lock held (part 2).
- Nits: comment says both tables are resized by the low memory handler, only the block table is; failed resizes are retried at every insert or remove.
- Part 2, not started: the handler's other work under cache->lock, in a thread of its own as in #2249.
- 2026-12-26, x86_64 (VBox), with #2183 and #2184, 3 of 4 resizes made to fail: 148 calls, 111 forced failures, no real one; 8,000 files the same after five
  mounts, checkfs exit 0. Memory did NOT get low and the low resource manager never resized a table, so shrinking is not tested. Repeated in bcy-vbox.sh (queued).
- 2026-12-27, memory really low (2 to 3 MB free): rounds 1 to 3 passed and the low resource manager shrank tables (59 times). Round 4 FAILED: mkdir failed, files
  differed or could not be read (not recorded which), and the volume could not be unmounted ("inode is still referenced"). The log has block reads and a log write that
  failed with "out of memory", and before that BFS index errors on the test volume after an index node could not be read. Not known yet if this
  happens without the change too: comparison queued (bhb-vbox.sh, two runs each). NOT ready.
- 2026-12-27 03:31-05:24, same test, 8 rounds, 1 to 4 MB free, two runs each of the same source without and with the change. The failed round did not come back:
  - Without, run 1: all 8 rounds passed, checkfs clean. With, run 4: all 8 rounds passed, checkfs clean.
  - With, run 2: lost the connection after round 3, not a freeze: sshd crashed (memory short) and my setting closed it; the screen clock was still right.
  - Without, run 3: stopped after the mount of round 5. The screen clock stood still for about 4 min, both CPUs still ran, no panic. Looks like a real freeze. Cause unknown.
  - The unchanged build also logs failed block reads, "inode tree corrupt", and a failed superblock write when memory is out, so such errors don't come from this change.
    Whether the failed files of the first run do was open then, see the last entry. Repeat (bhc) queued, with a restart of sshd and a memory image of a frozen machine.
- 2026-12-27 06:52-08:41, repeat (bhc), 8 rounds each: without the change 2 of 2 runs passed, with it 2 of 2 passed. checkfs clean in all four. All logs: evidence/bfs-low-memory-*.
  Totals of all low memory runs: with the change 3 full runs (24 rounds) passed, 1 lost its connection, 1 failed in round 4 (the first one). Without: 3 full runs passed, 1 froze.
  mkdir, which failed in that first round, did not fail in any of the later runs.
  The "volume can't be unmounted" of the first run was probably only slow: the log shows the unmount getting further and the image being released soon after the test gave
  up. Why mkdir failed and which files differed was not recorded; failed reads and writes without memory happen without the change too. Not proven harmless.
- Running: six more runs without the change to catch the freeze (memory image tried, works).
- 2026-12-27, x86_gcc2h (VM 109), 8 rounds with 0 to 3 MB free: passed without and with the change, checkfs clean, no panic or crash. With it, 885 of 1,180 table allocations
  were made to fail (test only) and 295 resizes worked, 114 of them in the low resource manager. One run each.
- 2026-12-27 09:08-11:14, four more runs WITHOUT the change: 3 passed, the 4th failed in round 5 exactly like the first run with the change, with the same wrong sum 886f4202.
  That is the sum of an empty file list: the volume had been unmounted by force during the round, all 8,000 files were gone from the mount point. So the failure is
  not caused by this change. Likely cause: a separate bug in the check of disk images (IN-PROGRESS.md, image-media-check-low-memory), being proven.
  The runner counted this run as "stopped" only because its own check for the end of the log matched twice. No freeze in these four runs.
- The cause of the failed rounds is proven: image-media-check-low-memory. This change is cleared. Before a PR: #2183, #2184, #2232 merged, reviews, real hardware.
- Duplicate check 2026-12-29: no RenkuOS PR or issue for it, Haiku and R5OS have plain malloc() here, AirOS has non-waiting allocations in this file but not for these tables.
- Review 2026-12-29 (Opus agent, f04857d5f5): no blocker. A code comment and the PR text were made more exact, no code change. Still to do: low memory runs on current main, real hardware. /code-review of head c2c9f2a21f (2026-12-29): no important findings.
- 2026-12-29, real hardware (Intel laptop, main 2b1ab1a2f1 with this change and #2434), 2 to 12 MB free: 8 of 8 rounds with the same contents, checkfs clean, no panic. The same again with 1,299 of 1,732 table
  allocations made to fail: 433 resizes worked, 158 in the low resource manager. ls failed a few times with "General system error" while memory was used up (3 and 1 times); not compared without the change.
- 2026-12-29, x86_gcc2h (VM 109), main 2b1ab1a2f1, 0 to 3 MB free: 8 of 8 rounds with and without the change, checkfs clean, no panic. With it, 870 of 1,160 allocations were made to fail; 290 resizes worked, 111 in the low resource manager.
- Still running: the same test on x86_64 (VirtualBox) on current main. Then ready for review.
- 2026-12-29, x86_64 (VirtualBox) on current main: 8 of 8 rounds in three runs with the change and one without, 0 to 4 MB free, checkfs exit 0, no panic. After the third run with the change the shutdown did not finish within 3 minutes; no log of it, cause unknown. Laptop and x86_gcc2h runs on current main passed too, see PR.md.
