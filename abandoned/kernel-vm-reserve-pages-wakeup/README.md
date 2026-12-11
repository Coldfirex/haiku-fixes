# kernel/vm: wake the page daemon before preparing to wait for pages

Found by stress-ng `bigheap` (2 instances, 30 s) on VM 108: kernel panic "ASSERT FAILED (vm_page.cpp:2422):
waiter.requested == waiter.reserved" in reserve_pages() <- vm_soft_fault (once in 6-8 runs). This was the open
"reserve_pages race".

Cause: reserve_pages() calls sPageDaemonCondition.WakeUp() between thread_prepare_to_block() and thread_block().
BinarySemaphore::WakeUp() locks a mutex. When it is contended (the page daemon holds it in Wait()/ClearActivated()), the
thread blocks on the mutex, which uses up the prepared wait; the mutex hand-off (_mutex_unlock -> thread_unblock(B_OK))
wakes it, and the following thread_block() returns immediately: unsatisfied, waiter (a local) still in the list.
Without KDEBUG: reserve_pages() reports success with pages missing, and a later wake-up writes into a dead stack frame.

Evidence (debug kernel, debug-hooks-segvdbg.pl): "woke unsatisfied: status 0x0, requested 5, reserved 3 ... head ==
self, unblocked from 0xffffffff800a378f" = return address in _mutex_unlock() after its call to thread_unblock().

Origin: the mutex-based BinarySemaphore came with the code imported from Haiku (initial import 2026-07-09); upstream Haiku
likely has the same ordering -- check before submitting, and offer it upstream too.

General rule (thread.h, "thread_prepare_to_block"): nothing that can block may run between thread_prepare_to_block() and
thread_block(). Linux has the same rule for set_current_state() ... schedule() (a sleeping lock in that window triggers
"do not call blocking ops when !TASK_RUNNING" warnings, kernel/sched/core.c __might_sleep).
