# stress-ng filerace hangs in flock() (cause open)

Seen once, VM 109, 2026-12-16 05:00, kernel c95e3026c6 + fixes, after 32 rounds
of `timeout 100 stress-ng --revio 1 --filerace 2 -t 45s` (checkfs test of
#1511). One stress-ng process (1916, parent gone) was left, waiting without a
timeout: _user_flock -> acquire_advisory_lock -> switch_sem_etc, semaphore
"advisory lock" 126695 (109-2026-12-16-kdl.txt). It kept the volume busy.

What is known: the semaphore still exists, count -1, 1916 is the only waiter.
Vnode 1572913 (the one fs_unmount() complained about) has no advisory lock, but
it may not be the file 1916 waits for: release_advisory_lock() deletes the
semaphores together with the lock object, so the object must still exist.

Possible causes, none checked:
- a lost wakeup or a lock left behind by a closed descriptor (kernel bug; the
  folder name is only the first guess);
- the process waits for its own lock, taken through another descriptor of the
  same file: allowed for flock(), then Linux would hang as well; but then look
  at why SIGALRM/SIGTERM did not end the wait (B_CAN_INTERRUPT is set).
Next: what filerace does with flock() in 0.21.04; on the next hang, the fds of
the process and the lock list of their vnodes.
May explain the stall of the #1511 test at 04:10 (no stacks from that one).
