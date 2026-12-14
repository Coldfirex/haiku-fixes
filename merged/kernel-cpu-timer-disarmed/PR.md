# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel: report unarmed CPU-time timers as disarmed

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 81 insertions(+), 43 deletions(-).
Branch: Coldfirex/Source `kernel-cpu-timer-disarmed`. Part of the stress-ng batch.

### kernel: report unarmed CPU-time timers as disarmed

The CPU-time timers (ITIMER_VIRTUAL, ITIMER_PROF and timers on CLOCK_PROCESS_CPUTIME_ID or a thread's CPU-time clock) took a non-NULL team or thread as "armed": GetInfo() reported fNextTime minus the current CPU time whether or not the timer was set. fNextTime starts at 0 and keeps its value after a one-shot timer fired, so a timer that was never armed, or had expired, read as overdue, which _user_get_timer() turns into 1 us. getitimer(ITIMER_PROF) on a fresh process returned it_value = 1 us, and writing that value back with setitimer() armed the timer: stress-ng's syscall stressor, which does exactly that, dies of SIGPROF ("terminated on signal 24 'SIGPROF'"); a loop of getitimer()/setitimer() with the same value does too, at once. Schedule() had the opposite problem for the old value: it reported the timer as disarmed whenever its kernel timer was not scheduled, which for these timers also happens while none of the team's (or the thread's) threads is running.

Use fNextTime == B_INFINITE_TIMEOUT as "not armed", as Schedule() already sets for a disarm: initialize it so, set it when a one-shot timer fires, and test it in GetInfo(), in Schedule() for the old value, and in TimeWarped().

POSIX.1-2017 getitimer()/timer_gettime(): a disarmed timer reads as zero, and it_value of a one-shot timer is zero once it has expired. Linux and FreeBSD return zero for both.


## How this was tested

stress-ng `syscall` (SIGPROF from getitimer on a disarmed timer): laptop stock 0/3, patched 3/3; itimer.c test clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
