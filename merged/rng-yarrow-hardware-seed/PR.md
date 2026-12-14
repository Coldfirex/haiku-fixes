Title: random: seed Yarrow from RDSEED/RDRAND where the CPU has them
Branch: rng-yarrow-hardware-seed

Yarrow, behind `/dev/random`, `/dev/urandom` and `getentropy()`, collects no entropy of its own except the timing of `thread_yield()` and `system_time()` in `reseed()`. Hardware entropy only comes from the drivers for virtio-rng, the AMD CCP and the JH7110. So on most bare-metal x86 machines everything built on it (TLS and SSH keys, host keys made on first boot, random IDs) rests on scheduling timing alone, which is weakest right after boot. No code uses the CPU's RDSEED or RDRAND instructions.

This change:

- adds `hardware_random_value()` to the kernel's random utilities (`util/Random.h`): 64 bits from RDSEED, or from RDRAND when RDSEED is drained or missing, with the retries Intel recommends. It checks the CPUID feature bits, never blocks, and returns false without the instructions, on other architectures and in the userland builds of `Random.cpp` (userlandfs, kernelland_emu). Some CPUs return the same value and report success: some AMD CPUs return all ones after a resume with old firmware, and the 32-bit RDSEED of some AMD Zen 5 CPUs returns zero (AMD-SB-7055). So at its first use (during boot) it checks each instruction once and doesn't use one whose values never change. It also drops every zero from RDSEED, falling back to RDRAND, and every all-ones result. A real zero comes once in 2^32 values, so dropping it costs nothing. The one-time check can't see a CPU that only starts failing after a resume; the per-value tests catch that;
- makes `reseed()` seed up to 4 values per round from it before the timing loop: 32 at initialization and 4 at each reseed after reading. The timing collection is unchanged, so the hardware values are added to it, never trusted alone;
- logs once at start whether the CPU's instructions are used.

The instructions are emitted as `.byte` sequences because the gcc2 assembler doesn't know them.

Without the instructions nothing changes. Haiku master has the same Yarrow code.

## Revert plan

Revert the commit. Nothing else uses `hardware_random_value()` unless the follow-up PR (`kernel: mix real randomness into secure_get_random()`) is merged too. In that case revert that one first. Yarrow then seeds from timing alone again.

## How this was tested

**Real hardware with the instructions:** a Dell XPS 15 9560 (Intel i7-7700HQ, RDRAND and RDSEED), on the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its kernel and `random` module replaced. The kernel was built from main f3139561f5 plus this change, the follow-up, and a test-only logging commit.
- The syslog shows `random: seeded from the CPU's random number instructions`.
- `/dev/urandom` was read 64 MiB at a time. Stock: 11.1 and 10.8 MiB/s, chi-square 227.8 and 221.7 (255 expected), one bits 0.50002. With the change: 10.9 MiB/s, chi-square 260.7 and 219.8, one bits 0.49998. These are only sanity checks: statistics can't measure entropy, but they show the output and its speed are unchanged.

**No instructions, no hardware source:** a QEMU x86_64 VM (Proxmox, `qemu64` CPU) on the RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1, which has neither instruction nor virtio-rng.
- It logs `random: no CPU random number instructions, seeded from timing only`, boots normally, and `/dev/urandom` behaves as before (12.8 vs 12.5 MiB/s, chi-square 259.3 vs 316.7 over 32 MiB).

**32-bit:** `kernel_x86` and `random` build with gcc2 on an x86_gcc2 hybrid system. The object code has the expected `0f c7 f8` (RDSEED) and `0f c7 f0` (RDRAND), each followed by a carry check. A QEMU x86_gcc2 VM (RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1, no RDRAND) booted the changed kernel and `random` module, logged `random: no CPU random number instructions, seeded from timing only`, and `/dev/urandom` behaved as before (11.9 vs 12.2 MiB/s, chi-square 230.2 vs 252.8 over 32 MiB). Not run on 32-bit hardware with the instructions.


**RDSEED/RDRAND checks after review (2026-12-13):** I have no AMD CPU. A test program builds the real `#ifdef HARDWARE_RANDOM_X86` block of `Random.cpp` (copied out by a script, unchanged) with the CPU feature check replaced. It reads `hardware_random32(..., seed)` 1,000,000 times per mode:

| mode | instructions used | values returned | zero values returned |
|---|---|---|---|
| real instructions, i7-7700HQ | RDRAND and RDSEED | 1,000,000 | 0 |
| fake Zen 5: RDSEED always returns 0 | RDRAND only, logs `RDSEED gives no changing values` | 1,000,000 | 0 |
| fake Zen 5: every 3rd RDSEED returns 0 | both | 1,000,000 | 0 (500,000 zeros dropped) |
| fake all ones from both | neither, both logged | 0 | 0 |
| no instructions | neither | 0 | 0 |

The fake modes give the same results on the laptop (x86_64), and on the 32-bit VM with gcc2 and with the x86 gcc (`setarch x86`). The kernel build and a boot on x86_64 and x86_gcc2h come from this PR's CI. The laptop boot results above are from the first version of this change, which had the same RDRAND/RDSEED use but no zero check.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
