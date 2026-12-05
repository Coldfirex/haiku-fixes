tests: make block_cache_test build and pass again

block_cache_test #includes the kernel's block_cache.cpp and had fallen behind
it (IORequest.h include path, rw_lock, BOpenHashTable, writev_pos() in the
block writer, prefetcher stubs). Test-only; no shipped code changes.

VM 108 (x86_64), RenkuOS main's cache code and tests:
- before: does not compile (block_cache.cpp: fatal error: IORequest.h: No such
  file or directory)
- after: builds; 10 runs, 10 pass, 10 tests per run

VM 109 (x86_gcc2 hybrid, test built for the secondary arch x86 with a
multi-arch copy of the Jamfile; that wrapping is test harness only, not part
of the change):
- before: does not compile (block_cache_test.cpp: no matching AutoLocker
  constructor, the cache lock is an rw_lock now)
- after: builds; 10 runs, 10 pass, 10 tests per run
