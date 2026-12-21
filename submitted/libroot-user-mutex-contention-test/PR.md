Split out of #1464 (merged 2026-12-21) to keep that one under the 1,000-line limit. Rebased onto main 223b885b70 after #1464 merged: the only commit is now 783fad2462 (2 files, +820), the same patch as before (identical `git patch-id`).

Port of the test from air/OS commit [bffd3e0](https://github.com/airos-works/haiku/commit/bffd3e09648129f74e2e97c850573db16b001f5c) by jmgasper. The commit keeps him as author.

`src/tests/system/libroot/posix/pthread_mutex_contention_test` checks contended user mutexes. Every phase has a deadline; the test prints what it checked and exits 1 on the first failure. It covers:
- normal, errorcheck and recursive mutexes, and libroot's `mutex`;
- 16 threads on 64 mutexes;
- condvar signal, broadcast and 1 ms timed waits;
- rwlocks and timed locks;
- 100 rounds of killed waiters;
- a starvation check next to two busy lockers (it fails only if the 2000 locks miss the phase deadline; the longest single wait is printed, not checked);
- process-shared mutexes across 4 teams.

Changes from the air/OS commit:
- SPDX line, and the copyright line names the author.
- The comment's "#226" is spelled out as [air/OS issue #226](https://github.com/airos-works/haiku/issues/226).
- The Jamfile entry is placed to fit RenkuOS's Jamfile.

## Revert plan

Revert 783fad2462. Nothing else uses the test.

## How this was tested

The test passes with and without #1464 on both machines below. Those runs are described in #1464's "How this was tested": kernel, libroot and runtime_loader built from main f3139561f5 with and without that change, installed and booted.
- **Laptop:** i7-7700HQ, 8 CPUs, RenkuOS nightly built 2026-12-08 (build number hrev60072+2027, package revision 18).
- **VM 109:** 2-vCPU x86_gcc2 hybrid VM, nightly built 2026-12-06 (same build number, package revision 1).

The only differences from the tested file are the copyright line and the comment above.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

