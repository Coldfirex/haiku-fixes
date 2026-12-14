Title: kernel: mix real randomness into secure_get_random()
Branch: rng-secure-random-sources

Depends on the PR "random: seed Yarrow from RDSEED/RDRAND where the CPU has them": it uses its `hardware_random_value()` helper, and its commit is the first one on this branch. Only the second commit is new here.

Updated 2026-12-13: rebased onto the reviewed #1288 (now 1115f0afb2; this commit is f92471a7a6). #1288 now checks RDRAND and RDSEED separately and drops zero RDSEED values (AMD Zen 5), so the RDRAND value mixed in here passes the same checks. The comment about AMD CPUs after a resume is part of #1288, and is reworded there.

`secure_random_value()`, behind `secure_get_random()`, is a simplified MD4 over a counter, `system_time()`, the thread ID, the CPU number, `real_time_clock()` and the previous outputs of the kernel's generators. It has no entropy pool and gets nothing from Yarrow, which lives in a module loaded later. Most of its inputs can be guessed or narrowed down. It picks:

- the kernel's stack protector value (`stack_protector_init()`),
- user address space randomization (`VMUserAddressSpace`),
- `arc4random()` of the FreeBSD network compatibility layer (used by the WLAN and network drivers),
- tunnel MAC addresses.

This change:

- mixes a value from RDRAND into every call where the CPU has it, from the very first one (the stack protector, before any module is loaded). One RDRAND per call is as much as the 32 bits a call returns, and cheaper than RDSEED;
- adds `secure_random_add_entropy()`, which folds values into a small pool that every call mixes in. The random driver feeds it 4 outputs of Yarrow when it starts, one at each reseed after reading, and every value from a hardware entropy source (virtio-rng, AMD CCP, JH7110). So machines without the instructions get real randomness once the driver is up.

`secure_random_value()` stays lock-free and never blocks, because callers run with interrupts disabled or with an address space locked. As before, concurrent callers may race on the static state, which at worst loses an update. On a machine with neither the instructions nor a hardware source, calls before the random driver is up behave as before; that is where the stack protector value comes from on such machines.

Haiku master has the same `Random.cpp`.

## Revert plan

Revert this commit, which removes `secure_random_add_entropy()` and its callers in the random driver, and so restores the old `secure_random_value()`. The first PR can stay.

## How this was tested

All runs used a kernel and `random` module built from main f3139561f5 plus both changes and a test-only commit. That commit logged each `secure_random_value()` call at every power of two (the RDRAND value, the pool and the result) and every `secure_random_add_entropy()` call.

**Dell XPS 15 9560 (i7-7700HQ, RDRAND/RDSEED), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18):**
- Call #1 (the stack protector) already had an RDRAND value: `secure_random_value #1: rdrand 0xab4ba214, pool 0x0 0x0`.
- The random driver then fed the pool (`secure_random_add_entropy #1`, `#2`, `#4`, `random: seeded from the CPU's random number instructions`) before `app_server` and the other user teams started. Calls after that show a non-zero pool that keeps changing.
- About 4.2 million calls in the session, with no panic or stack-protector failure.
- Randomization: 300 runs of a program that prints the address of a stack variable, a `malloc()` block, `strlen()` and an anonymous `mmap()`. All four columns had 300 distinct values, stock and changed.
- Cost, measured 3 times each:
  - single-thread `mmap()` + touch + `munmap()` of 64 KiB: stock 4.27/4.36/4.50 µs, changed 4.58/4.71/4.80 µs. That's about 0.3 µs, two RDRANDs per randomized 64-bit address;
  - 8 threads: 133.6/141.1 against 134.8/136.3 µs per pair (no difference within noise);
  - 1000 `/bin/true` launches: 1.299/1.310/1.318 s against 1.308/1.318/1.335 s.

  A first version that tried RDSEED first and used two values per call cost about twice as much; this version uses one RDRAND.

**QEMU x86_64 VM without RDRAND or virtio-rng, RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1:**
- Calls before the driver had no hardware value and an empty pool (as before this change).
- The driver logged `random: no CPU random number instructions, seeded from timing only`, and the pool was non-zero and changing from then on.
- Address randomization gave 200 of 200 distinct values per column.

**32-bit:** `kernel_x86` and `random` build with gcc2 on an x86_gcc2 hybrid system. A QEMU x86_gcc2 VM (RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1, no RDRAND) booted the changed kernel and `random` module normally. Address randomization over 200 runs gave 200/195/197/171 distinct values per column, against 200/194-198/196-200/180-182 on the stock kernel: 32-bit address spaces have fewer positions, so repeats are expected either way. Not run on 32-bit hardware with RDRAND.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
