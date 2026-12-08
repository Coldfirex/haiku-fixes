# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel: don't fault on the fork()ed thread's TLS without a handler

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 19 insertions(+), 6 deletions(-).
Branch: Coldfirex/Source `kernel-fork-tls-user-memcpy`. Part of the stress-ng batch.

### kernel: don't fault on the fork()ed thread's TLS without a handler

A fork()ed thread's TLS page is still shared copy-on-write with the parent. enter_userspace() updated two of its slots by plain stores between arch_cpu_enable_user_access() and arch_cpu_disable_user_access(), so if the copy fails because memory is short, the fault is an unhandled page fault in kernel space and the kernel panics:

```
VMAnonymousCache::Fault(): Failed to reserve 4096 bytes of RAM.
vm_page_fault: vm_soft_fault returned error 'Out of memory' ...
PANIC: vm_page_fault: unhandled page fault in kernel space at <TLS>
... enter_userspace() <- common_thread_entry()
```

Seen with stress-ng --resources (it fork()s while it exhausts memory). Use user_memcpy(), as the non-fork path already does: the copy then fails, enter_userspace() returns B_BAD_ADDRESS, and the child thread exits instead of taking the system down.


## How this was tested

stress-ng `resources` (fork under memory exhaustion): stock panics 3/4, patched 0/28.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
