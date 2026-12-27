# block_cache: resize the hash tables without waiting for memory (branch block-cache-hash-no-wait, d21730778e)

State 2026-12-26: written, not run yet, no PR. On top of #2232 (vnode-table-no-wait) and #2183; both have to be merged first.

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
  happens without the change too: comparison running (bhb-vbox.sh, two runs each). NOT ready.
