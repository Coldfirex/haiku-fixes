# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/vm: wake the page daemon before preparing to wait for pages

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 7 insertions(+), 3 deletions(-).
Branch: Coldfirex/Source `kernel-vm-reserve-pages-wakeup`. Part of the stress-ng batch.

### kernel/vm: wake the page daemon before preparing to wait for pages

reserve_pages() called sPageDaemonCondition.WakeUp() between
thread_prepare_to_block() and thread_block(). WakeUp() locks the
BinarySemaphore's mutex; when the page daemon held it (Wait() and
ClearActivated() take it too), the reserving thread blocked on the mutex,
which used up the wait it had prepared. The mutex hand-off woke it with
B_OK, and the following thread_block() returned at once: the reservation
was unsatisfied and the waiter, a local variable, was still in
sPageReservationWaiters.

With KDEBUG this is "ASSERT FAILED: waiter.requested == waiter.reserved"
in reserve_pages(). Without it, reserve_pages() returns as if the pages
were reserved, and a later wake_up_page_reservation_waiters() writes to
the waiter in a stack frame that no longer exists.

It happens only when memory runs short (the first thread to wait wakes
the daemon). stress-ng --bigheap 2 --timeout 30s on a 2-CPU VM panicked
once in 6 to 8 runs. A debug kernel showed the waiter waking with B_OK,
unsatisfied and still at the head of the list, unblocked from
_mutex_unlock().

Wake the daemon first, still under sPageDeficitLock. That lock order is
safe: the BinarySemaphore's mutex is held only inside its own methods,
which take no other lock. low_resource() stays in the window: with a
relative timeout of 0 it does not wait.


## How this was tested

stress-ng `bigheap`: reserve_pages() ASSERT panic; found with a debug kernel (stale mutex wake-up). Patched: bigheap 10/10 on both VMs, no panic.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
