Title: random: seed Yarrow from RDSEED/RDRAND where the CPU has them
Branch: rng-yarrow-hardware-seed

Yarrow, behind `/dev/random`, `/dev/urandom` and `getentropy()`, collects no entropy of its own except the timing of `thread_yield()` and `system_time()` in `reseed()`. Hardware entropy only comes from the drivers for virtio-rng, the AMD CCP and the JH7110. So on most bare-metal x86 machines everything built on it (TLS and SSH keys, host keys made on first boot, random IDs) rests on scheduling timing alone, which is weakest right after boot. No code uses the CPU's RDSEED or RDRAND instructions.

This change:

- adds `hardware_random_value()` to the kernel's random utilities (`util/Random.h`): 64 bits from RDSEED, or from RDRAND when RDSEED is drained or missing, with the retries Intel recommends. It checks the CPUID feature bits, never blocks, and returns false without the instructions, on other architectures and in the userland builds of `Random.cpp` (userlandfs, kernelland_emu). Some AMD CPUs have returned all ones with success after a resume, so it checks once that the values change, and it ignores an all-ones result;
- makes `reseed()` seed up to 4 values per round from it before the timing loop: 32 at initialization and 4 at each reseed after reading. The timing collection is unchanged, so the hardware values are added to it, never trusted alone;
- logs once at start whether the CPU's instructions are used.

The instructions are emitted as `.byte` sequences because the gcc2 assembler doesn't know them.

Without the instructions nothing changes. Haiku master has the same Yarrow code.

## Revert plan

Revert the commit. Nothing else uses `hardware_random_value()` unless the follow-up PR (`kernel: mix real randomness into secure_get_random()`) is merged too. In that case revert that one first. Yarrow then seeds from timing alone again.

## How this was tested

**Real hardware with the instructions:** a Dell XPS 15 9560 (Intel i7-7700HQ, RDRAND and RDSEED), on the nightly hrev60072 (2027-18) with its kernel and `random` module replaced. The kernel was built from main f3139561f5 plus this change, the follow-up, and a test-only logging commit.
- The syslog shows `random: seeded from the CPU's random number instructions`.
- `/dev/urandom` was read 64 MiB at a time. Stock: 11.1 and 10.8 MiB/s, chi-square 227.8 and 221.7 (255 expected), one bits 0.50002. With the change: 10.9 MiB/s, chi-square 260.7 and 219.8, one bits 0.49998. These are only sanity checks: statistics can't measure entropy, but they show the output and its speed are unchanged.

**No instructions, no hardware source:** a QEMU x86_64 VM (Proxmox, `qemu64` CPU) on nightly 2027-1, which has neither instruction nor virtio-rng.
- It logs `random: no CPU random number instructions, seeded from timing only`, boots normally, and `/dev/urandom` behaves as before (12.8 vs 12.5 MiB/s, chi-square 259.3 vs 316.7 over 32 MiB).

**32-bit:** `kernel_x86` and `random` build with gcc2 on an x86_gcc2 hybrid system. The object code has the expected `0f c7 f8` (RDSEED) and `0f c7 f0` (RDRAND), each followed by a carry check. A QEMU x86_gcc2 VM (nightly 2027-1, no RDRAND) booted the changed kernel and `random` module, logged `random: no CPU random number instructions, seeded from timing only`, and `/dev/urandom` behaved as before (11.9 vs 12.2 MiB/s, chi-square 230.2 vs 252.8 over 32 MiB). Not run on 32-bit hardware with the instructions.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
