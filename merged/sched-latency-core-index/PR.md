Title: scheduler: don't pick a negative core in the latency estimate
Branch: sched-latency-core-index

`_user_estimate_max_scheduling_latency()`, behind `estimate_max_scheduling_latency()`, needs a core to look at. A thread that has none yet (spawned but never run) gets a random one:

```
core = &gCoreEntries[get_random<int32>() % gCoreCount];
```

The random value is negative half the time, and in C++ so is the remainder. On a machine with more than one core, the syscall then reads a `CoreEntry` from before the start of the `gCoreEntries` array and uses its thread and CPU counts. Any team can trigger this for any thread ID; it's a read of kernel heap memory out of bounds, and the garbage thread count only shapes the returned estimate. It never caused a crash in testing.

This change uses an unsigned random value, so the index is always in range. Nothing else changes. On a single-core machine the result is the same as before.

The rest of the estimate is left as it is. For example, every priority below 120 currently gives the minimal quantum, whatever the load, because of the `threadCount -= threadCount * THREAD_MAX_SET_PRIORITY / priority` line. The intent of that formula is unclear, so it isn't touched here.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. The syscall then reads out of bounds again for threads without a core.

## How this was tested

Dell XPS 15 9560 (Intel i7-7700HQ, 4 cores, 8 logical CPUs), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its kernel replaced by one built from main f3139561f5, this change, the root check from "scheduler: only root may change the scheduler mode", and a test-only commit. The test-only commit computed both the old and the new index on every call for a thread without a core, and logged the counts at every power of two.

A test program spawned a thread that never runs and called `estimate_max_scheduling_latency()` on it 1,000,000 times, twice:

- The old expression gave a negative index on 393,433 of the first 1,048,576 calls (37.5%: half the values are negative, and a quarter of those still give 0). The new index was out of range 0 times.
- No panic. The returned value was 100 µs on every call, before and after, because of the priority formula above, so the out-of-bounds read never showed in the result.

32-bit: `kernel_x86` builds with gcc2 on an x86_gcc2 hybrid system (main f3139561f5 plus both scheduler changes and the test-only commit), with no warnings in `scheduler.cpp`. A QEMU x86_gcc2 VM with 2 cores (RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1) booted that kernel. The same test program, 200,000 calls twice: the old expression gave a negative index on 65,909 of the first 262,144 calls (25%: with 2 cores half of the negative values still give 0), the new index was out of range 0 times, no panic.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
