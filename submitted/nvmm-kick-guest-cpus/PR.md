Title: nvmm: kick only the CPUs running the guest when its EPT/NPT changes
Branch: nvmm-kick-guest-cpus

When a machine's nested page tables change (a guest page is unmapped or remapped), NVMM's TLB flush callback bumps the machine's hTLB generation and kicks CPUs out of the guest, so that each vCPU loop sees the new generation and flushes before it enters the guest again. On Haiku the kick was `call_all_cpus_sync()`: every CPU in the system was interrupted, and the caller waited for all of them, including idle ones in deep C-states.

Only CPUs that are running one of the machine's vCPUs need the interrupt. A CPU that isn't flushes anyway the next time a vCPU enters the guest on it, because it then reads the new generation. So:

- The VMX and SVM vCPU loops mark their CPU in a new `CPUSet` in the machine's address space right after disabling interrupts (before they read the generation), and clear it just before enabling them again.
- `os_ipi_kick(vm)` replaces `os_ipi_kickall()` in the flush callbacks. On Haiku it interrupts only the marked CPUs other than the current one, with `smp_multicast_ici(..., SMP_MSG_FLAG_SYNC)`, and still waits for them, so no CPU uses the old mappings when it returns.
- Both sides use locked atomic operations (the generation increment, and `SetBitAtomic()`), so either the flush sees the CPU in the set, or the vCPU loop sees the new generation.

NetBSD and DragonFly keep their behaviour: the new hooks are empty there and `os_ipi_kick()` is `os_ipi_kickall()`.

## Revert plan

Revert the commit. Nothing else depends on it; NVMM goes back to interrupting every CPU on each nested page table change.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, 4 cores / 8 threads, CPUID 906E9, VMX with EPT), running a kernel built from main c7defe4247 with the open NVMM pull requests (#1223-#1227, #1234), kernel pull requests #1083, #1084, #1086, #1087, #1088, #1092 (since closed) and #1094, and the nested paging `Protect()` fix from the pull request "kernel/x86: implement Protect() for the nested paging maps" (without it, the multi-vCPU test below panics the host with or without this change). The nvmm driver was built without this change (U) and with it (K), and installed in turn as the only nvmm driver, with a reboot in between. As a check that the test can see a missing kick, a third build (Kn) has this change with `os_ipi_kick()` returning at once.

`nvstress kickrace` (kept with the NVMM audit notes) runs up to 7 vCPUs that spin in the guest reading one word of guest RAM and report each new value with an I/O exit, while another thread remaps that guest page to a host page with a new value. It measures how long until every vCPU has seen the new value, and fails on any stale value, any value not seen within 50 ms, or more than a fifth of the remaps taking over 500 us:

| | without (U) | with (K) | no kick (Kn) |
|---|---|---|---|
| 2 vCPUs: mean time until all see the new value | 8.2 us | 8.9 us | 3827 us |
| 4 vCPUs | 27.7 us | 19.4 us | 3867 us |
| 7 vCPUs | 91.5 us | 120.5 us | 3959 us |
| remaps over 500 us (4 vCPUs) | 0.4% | 0.3% | 99% |
| stale values | 0 | 0 | 0 |
| result | ok | ok | FAIL |

Without a kick, a vCPU sees the change only at its next timer exit, milliseconds later; with the change the kick still arrives within microseconds.

`nvstress maplock`, one vCPU taking memory exits while another thread unmaps and maps its guest page for 30 s: 1.995 million remaps without the change, 2.355 million with it (+18%; on the same kernel without the `Protect()` fix: 2.006 and 2.336 million). Guest page faults on fresh RAM: 3.30 us per page without, 3.12 us with.

With the change, the other NVMM tests all pass: the libnvmm io and mem assist tests, the CPUID mask test, machine create/destroy in a loop for 60 s, map/unmap against running vCPUs for 120 s, SIGKILL of a process with a running guest (20 times), guest FPU state, and preemption of a running vCPU.

Real guests: Alpine Linux 3.25 (`alpine-virt` ISO) under QEMU 8.2.2 from HaikuPorts, `-accel nvmm`, 4 vCPUs, 1 GB: 2 boot + workload + poweroff runs, 2 runs killed with SIGKILL mid-workload, and 3 VMs at once, all ok. Timings are the same with and without the change (boot 9-10 s, 1000 fork+exec 0.41-0.42 s, sha1 of 256 MB 1.52-1.56 s, 20000 serial console lines 2.59-2.60 s, after one first run with the change at 3.27 s that two reruns did not repeat); QEMU guests rarely change their memory map, so they see no difference.

AMD (SVM): built, not run; no AMD hardware with SVM was available.

32-bit: not applicable. NVMM is built and packaged for x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
