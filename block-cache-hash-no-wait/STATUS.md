# block_cache: resize the hash tables without waiting for memory (branch block-cache-hash-no-wait, d21730778e)

State 2026-12-26: written, not run yet, no PR. On top of #2232 (vnode-table-no-wait) and #2183; both have to be merged first.

- The low memory handler shrinks the block hash table under cache->lock. Its malloc() could wait for memory that only this handler can free.
- The allocator now uses HEAP_DONT_WAIT_FOR_MEMORY. The first table of a new cache may still wait.
- /code-review medium: no important findings.
- Build check on x86_64 is running (VBox VM). Missing: tests on both architectures, the other reviews.
- Part 2, not started: the handler's other work under cache->lock, in a thread of its own as in #2249.
