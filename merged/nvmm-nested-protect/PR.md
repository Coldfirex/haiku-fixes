Title: kernel/x86: implement Protect() for the nested paging maps
Branch: nvmm-nested-protect

A guest with more than one vCPU can panic the host:

```
PANIC: ASSERT UNREACHABLE (../src/system/kernel/arch/x86/paging/nested/X86VMTranslationMapEPT.cpp:441)
X86VMTranslationMapEPT::Protect + 0x1e
vm_soft_fault + 0x12c4
os_vmspace_fault + 0x74   (nvmm)
nvmm_ioctl + 0x1084       (nvmm, vCPU run)
```

When a vCPU touches guest memory that is not mapped yet, NVMM resolves the EPT (or NPT) fault with `vm_soft_fault()` on the guest's address space. If the page `vm_soft_fault()` is about to map is already mapped at that address, it calls `ProtectPage()` instead of mapping it again. That is what happens when two vCPUs fault on the same guest page at the same time: the first maps it, and the second finds it mapped. `X86VMTranslationMapEPT::Protect()` and `X86VMTranslationMapRVI::Protect()` were `ASSERT_UNREACHABLE()` stubs, so on Intel and on AMD the second fault panics the host.

This change implements both:

- EPT: for each present entry in the range, set the read, write, execute and memory type bits from the new protection atomically, keeping the accessed and dirty flags, like the 64-bit `Protect()`. An entry is only invalidated if it changed. In the fault case above the protection is already right, so nothing is flushed.
- RVI (AMD nested paging uses the normal 64-bit page table format): call the 64-bit `Protect()`, adding `B_EXECUTE_AREA` as `X86VMTranslationMapRVI::Map()` already does, so that NX is never set.

`EPT_PTE_MEMORY_TYPE_MASK` is added to `paging.h` for the EPT version.

The remaining stub, `X86VMTranslationMapEPT::Unmap()`, is only called from `vm_init.cpp` on the kernel's own map, so it is never reached for a guest.

Haiku master has the same stubs.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, multi-vCPU guests can panic the host again when two vCPUs fault on the same page.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, 4 cores / 8 threads, CPUID 906E9, VMX with EPT), running a kernel built from main c7defe4247 with the open NVMM pull requests (#1223-#1227, #1234) and kernel pull requests #1083, #1084, #1086, #1087, #1088, #1092 (since closed) and #1094; none of them touch the nested paging code or `vm_soft_fault()`. The nested paging files and `vm.cpp` are the same on c7defe4247 and on main a294c42a31, the base of this branch. The kernel was built without and then with this change and installed in turn, with a reboot in between.

The test is `nvstress kickrace` (kept with the NVMM audit notes): up to 7 vCPUs run a real-mode loop that reads one word of guest RAM and reports each new value with an I/O exit, while another thread unmaps that guest page and maps a different host page with a new value in its place, a few thousand times per second. After every remap all vCPUs fault on the same page at once. The test checks that every vCPU sees the new value and never an older one again.

| | without | with |
|---|---|---|
| 4 vCPUs, 10 s | host panic (above) within the run | ok: 26,551 remaps |
| 2 vCPUs, 120 s | | ok: 327,561 remaps |
| 4 vCPUs, 300 s | | ok: 764,317 remaps |
| 7 vCPUs, 120 s | | ok: 265,807 remaps |
| stale values seen by a vCPU | | 0 |

With the change, the other NVMM tests all pass: the libnvmm io and mem assist tests, the CPUID mask test, machine create/destroy in a loop for 60 s, map/unmap against running vCPUs for 120 s, SIGKILL of a process with a running guest (20 times), guest FPU state, preemption of a running vCPU, and fresh-page faults in the guest (3.30 us per page, the same as without the change).

Real guests: Alpine Linux 3.25 (`alpine-virt` ISO) under QEMU 8.2.2 from HaikuPorts, `-accel nvmm`, 4 vCPUs, 1 GB: 2 boot + workload + poweroff runs, 2 runs killed with SIGKILL mid-workload, and 3 VMs at once, all ok; boot 9-10 s, as without the change.

AMD (the RVI half): built, not run; no AMD hardware with SVM was available.

32-bit: not applicable. The nested paging code is built for x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
