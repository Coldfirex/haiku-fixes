## Summary

This ports air/OS ea7797773e (jmgasper), unchanged except for one comment, so that allocating and freeing small kernel objects scales with the number of processors.

- Every allocation and free of a small object took the object depot's shared reader lock, only to keep object_depot_make_empty() out, which hardly ever runs. Now each processor's magazines have their own spinlock and cache line.
- Up to four processors' magazines used to share one cache line.
- Every free looked its address up in the slab area hash table under another shared reader lock. Now a bitmap with one bit per 8 MiB block of the kernel address space says whether the block is a slab area. It is read without a lock, because whoever frees an object owns it, so its block can't change.
- object_depot_make_empty() never reset the count of full magazines, which limits how many of them a depot keeps. After a few shortages of memory a depot kept none, and every magazine that overflowed went back to the slabs object by object. That is fixed as well.

Cost: 64 bytes per processor and cache on 64-bit instead of 16 (8 on 32-bit), and 16 KiB for the bitmap on x86_64.

## Speed

Real hardware, a laptop with 8 processors, x86_64: the same source without and with this change, two boots each, median of 5 runs. `poll()` on idle pipes allocates and frees kernel memory once per call.

| poll(), processes | without, million calls/s | with, million calls/s | change |
|---|---|---|---|
| 1 | 0.053 | 0.054 | about the same |
| 2 | 0.087 | 0.099 | +13 % |
| 4 | 0.146 | 0.172 | +18 % |
| 8 | 0.220 | 0.260 | +18 % |
| 16 | 0.220 | 0.261 | +19 % |

stress-ng's poll test with 8 workers was 8 % faster. Opening and closing /dev/null did not change (another lock limits it), and fork and pipe stayed within the noise.

air/OS measured 5.9-6.5 to 8.0-12.1 million calls per second for poll() with 17 descriptors in 16 processes on a VM with 16 processors.

## Order

No order needed: #2181, #2183, #2184, #2223 and #2224 are merged, and the VM runs below include them. #2182 is still open and only changes `Slab.cpp`, which this PR doesn't touch.

## Revert plan

One commit, no ABI or on-disk change: revert it to go back to the depot reader lock and the area table lock.

## How this was tested

- **Low-memory stress, x86_64 (4 processors, 2 GB) and x86_gcc2h (2 processors, 1.5 GB):** VMs with build hrev60072+4859, its slab folder replaced by the one of this branch (current main plus this change). A mix of stress-ng's poll, pipe, fork, sock, open, dentry and hdd tests with `--verify` ran for 5 minutes with normal memory, then three times for about 10 minutes while another program took all memory down to 0 MB free. No panic, no failed test, and checkfs found no errors.
- **Without the paranoid checks:** builds with a lower debug level use a different path in `ObjectDepot.cpp`. The same test passed on x86_64 with `PARANOID_KERNEL_MALLOC` and `PARANOID_KERNEL_FREE` set to 0.
- **Real hardware:** the laptop from the speed table, x86_64, booted twice with this change (the version before the comment was corrected, on an older main). No panic, and checkfs found no errors before or after.
- **Debug levels:** the x86_64 kernel also builds with `HAIKU_KDEBUG_LEVEL` 1 and 0. Those two were only built, not booted.

Not tested: riscv64, and arm64 beyond the CI boot test.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
