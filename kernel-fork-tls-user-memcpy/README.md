# kernel: don't fault on the fork()ed thread's TLS without a handler

## Problem
Under memory exhaustion, `fork()` panics the kernel:

    VMAnonymousCache::Fault(): Failed to reserve 4096 bytes of RAM.
    vm_page_fault: vm_soft_fault returned error 'Out of memory' on fault at <TLS>, ... kernel
    PANIC: vm_page_fault: unhandled page fault in kernel space at <TLS>
    enter_userspace() + 0xda <- common_thread_entry()

In the child, `enter_userspace()` updates two TLS slots (thread ID, user_thread) by plain loads and stores between
`arch_cpu_enable_user_access()` and `arch_cpu_disable_user_access()`. The TLS page is still shared copy-on-write with the
parent; when the copy cannot reserve memory, the fault has no handler and becomes a kernel panic. The non-fork path of
the same function already uses `user_memcpy()`. (`user_thread` is in the B_FULL_LOCK team user area, so those writes
cannot fault this way.)

## Fix
`user_memcpy()` for the two slots and for the KDEBUG base check. On failure free the fork args and return
`B_BAD_ADDRESS`; `common_thread_entry()` then exits the thread (team exit info set on error), so the child dies instead of
the system.

## Test (stress-ng)
`stress-ng --resources 8 --fork 8 --vm 2 --vm-bytes 90% --timeout 180s`, VM 108 (x86_64, 4 GiB), hrev60072_2027:
- stock kernel: 3 of 4 runs panicked in enter_userspace() (results/forktls2.txt; first seen with `--resources` alone).
- with the fix (+ kernel-vfs-publish-vnode-cleanup): 0 panics in 8 runs; the syslog shows 14 "Failed to reserve"
  events survived; stress-ng exits 2 (EXIT_NO_RESOURCE) or 0. 20-run soak: 0 panics, 50 "Failed to reserve" events survived; 3 runs where stress-ng itself did not finish in 220 s, VM up throughout.

## Standards and other OSes
- POSIX.1-2017 fork(): may fail with [EAGAIN] or [ENOMEM] when resources are short; nothing allows the system to stop.
- Linux: kernel accesses to user memory go through put_user()/copy_to_user() with exception-table fixups; a failed
  copy-on-write under OOM ends in the OOM killer or SIGBUS/-EFAULT for the task, never an oops.
- FreeBSD: copyout()/suword() run with pcb_onfault set and return EFAULT; vm_forkproc() fails fork with ENOMEM.
