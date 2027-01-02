# mutex-spin-kdebug: the #2055 mutex algorithm for KDEBUG kernels, and waking one waiter at a time

PR: RenkuOS/Source 2738 (draft). Owner perf-scaling (4b00da). Branch mutex-spin-kdebug = 1d348fe725, on top of #2055 (320fc8d0e4). Must merge after #2055.

- Commit 1 (4d406e1682): KDEBUG mutexes spin and compete. Commit 2 (1d348fe725): one woken waiter at a time, debug and release.
- Reviews: both commits by the review agent (Opus), no blockers. /code-review at the end: two findings, both accepted limits, listed in PR.md.
- Commit 1: x86_64 (4 CPUs) and x86_gcc2h (2 CPUs), 2/2 load rounds each, checkfs without errors.
- Commit 2: x86_64 KDEBUG_LEVEL 2 (8 CPUs) 8/8 load rounds, x86_64 level 1 (8 CPUs) 4/4, x86_gcc2h level 2 (2 CPUs) 4/4. No panics, checkfs without errors.
- Speed, commit 2 against commit 1, alternating boots: 8 threads on 8 CPUs about 10 times faster, 1 to 4 threads no reliable difference, 8 threads on 2 CPUs about 12% slower.
- Side finding: a woken real-time thread can wait for a busy CPU (scheduler, also on main), see IN-PROGRESS.md.
- 2027-01-01 laptop: lock test and 5 x 1 min light stress-ng passed, checkfs without errors (evidence/laptop-x86_64.txt). No speed comparison there.
- Open: #2055 merged first, then rebase, dupcheck, ready.
- CI on 1d348fe725: all builds and boots pass. "policy checks" fails on the 1000-line cap only (1054 lines with the three commits of #2055, 461 without them); clears after #2055 is merged and the branch rebased.
