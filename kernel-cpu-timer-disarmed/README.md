# kernel: report unarmed CPU-time timers as disarmed

Found by stress-ng `syscall` (category F): one instance "terminated on signal 24 'SIGPROF'". The stressor does
getitimer() then setitimer() with the same value. On RenkuOS getitimer(ITIMER_VIRTUAL/ITIMER_PROF) of a timer that was
never armed returns it_value = 1 us (the CPU-time timers took "team/thread exists" as "armed", and _user_get_timer()
turns the resulting negative remaining time into 1 us), so writing it back arms the timer.

- POSIX.1-2017 getitimer()/timer_gettime(): a disarmed timer reads as zero; an expired one-shot timer's it_value is zero.
- Linux, FreeBSD: zero in both cases.
- Reproducer: itimer.c (prints the three timers, then get/set round trips; stock dies of SIGPROF).
