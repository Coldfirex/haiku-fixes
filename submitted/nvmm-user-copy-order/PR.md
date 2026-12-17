Title: nvmm: copy to and from user memory in the right direction
Branch: nvmm-user-copy-order

NVMM copies some ioctl structures in and out of user memory with `os_copy_from_user()` and `os_copy_to_user()`. On NetBSD these are `copyin()` and `copyout()`, which take the source first. `nvmm_os.h` defined them on Haiku as plain `user_memcpy()`, which takes the destination first, so every one of these copies went the wrong way:

- `NVMM_IOC_VCPU_CONFIGURE` wrote its uninitialized kernel buffer over the caller's configuration, then applied that buffer to the vCPU, and returned success. CPUID masks, CPUID exits and TPR exits (`NVMM_VCPU_CONF_CPUID`, `NVMM_VCPU_CONF_TPR`) have never taken effect, and the caller got kernel heap contents back.
- `NVMM_IOC_CTL` (`NVMM_CTL_MACH_INFO`) wrote its uninitialized kernel stack structure to the caller, then read the reply back from user memory instead of writing it there. The caller got kernel stack contents and the call failed.
- `NVMM_IOC_MACH_CONFIGURE` has the same problem, but x86 has no machine configuration operations yet, so it always returns EINVAL before the copy.

The two helpers now pass their arguments to `user_memcpy()` in the right order. The ioctl argument copies in `nvmm_haiku.cpp`, which call `user_memcpy()` directly, were already right.

They are inline functions and return `B_BAD_ADDRESS` unless `IS_USER_ADDRESS(uaddr)` (added after review). `user_memcpy()` only rejects ranges that cross the user/kernel boundary, and `args->conf` and `args->data` come straight from the caller, so with the direction fixed a caller could have made `NVMM_IOC_VCPU_CONFIGURE` read kernel memory and `NVMM_IOC_CTL` write the reply to a kernel address. NetBSD's `copyin()` and `copyout()` refuse such addresses. NVMM has no in-kernel callers. `nvmm_control_hook()` in `nvmm_haiku.cpp` has the same missing check on the ioctl argument pointer (pre-existing); that will be a separate pull request.

It was found with the DragonFly BSD NVMM demo (toyvirt, a toy VMM, running smallkern): toyvirt hides the NX bit from the guest with a CPUID mask, and smallkern still saw NX.

Haiku master has the same code.

## Revert plan

Revert the one commit. Nothing depends on it. Do not remove only the address check: with the copy direction fixed, callers could then pass kernel addresses. QEMU's guests behaved the same with and without it in every test below.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, CPUID 906E9, VMX with EPT), running a kernel built from main c7defe4247 with the other open NVMM pull requests (#1223-#1227) and kernel pull requests #1083, #1084, #1086, #1087, #1088, #1092 and #1094. The nvmm driver was built without and then with this change, each installed in turn as the only nvmm driver, with a reboot in between.

A small test program (`cpuidmask.c`, kept with the audit notes) runs a real-mode guest that executes `cpuid; hlt`:

| | without | with |
|---|---|---|
| leaf 0x80000001, delete the XD bit | XD still set | XD clear |
| leaf 0x80000001, set bit 0 | not set | set |
| leaf 1, delete the SSE bit | SSE still set | SSE clear |
| leaf 0x80000001, exit to the VMM | no exit | exit, the VMM's answer reaches the guest |
| caller's configuration changed by the kernel | 4 of 4 calls | 0 of 4 |
| `NVMM_CTL_MACH_INFO` on a 2-vCPU machine with 12 KB of RAM | EINVAL | 2 vCPUs, 12288 bytes |

The DragonFly BSD NVMM demo, built on RenkuOS: without the change smallkern reports "PG_NX is enabled!"; with it, the output matches the expected output in the demo's README line for line (NX hidden, #UD, injected #GP, NMI and interrupt, NMI blocking, shutdown after six traps). calc-vm: 200 of 200 runs correct.

Real guests: Alpine Linux 3.25 (`alpine-virt` ISO) under QEMU 8.2.2 from HaikuPorts, `-accel nvmm`, 4 vCPUs, 1 GB. With the change: 2 boot + workload + poweroff runs, 2 runs killed with SIGKILL mid-workload, and 3 VMs at once, all ok. Timings with and without the change were the same (boot 9-10 s, 1000 fork+exec 0.43 s, 20000 serial console lines 2.55 s). kvm-unit-tests (1ec8933) under QEMU `-accel nvmm`: the same results with and without the change.

The user address check, on the same laptop with the same kernel (`haiku-nvmmP` package): the driver with only the copy direction fixed vs. with the whole change. The two parts were separate commits when this was tested and are now squashed. A second test program (`kaddr.c`, kept with the audit notes) passes the kernel text address (`0xffffffff80000000`, `kernel_x86_64_text`) where a user pointer belongs, then repeats the calls with user addresses:

| | direction fix only | whole change |
|---|---|---|
| `NVMM_IOC_VCPU_CONFIGURE`, `conf` = kernel address | EINVAL (kernel memory read, then rejected as a configuration) | EFAULT, nothing read |
| `NVMM_IOC_CTL` (`NVMM_CTL_MACH_INFO`), `data` = kernel address | EINVAL (kernel memory read as the request) | EFAULT, nothing read |
| the same two calls with user addresses | ok | ok |

`cpuidmask` with the whole change: the same results as in the table above (masks, exit, configuration unchanged 0 of 4, 2 vCPUs, 12288 bytes).

32-bit: not applicable. NVMM is built and packaged for x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

