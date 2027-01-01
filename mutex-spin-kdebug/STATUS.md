# mutex-spin-kdebug: the #2055 mutex algorithm for KDEBUG kernels

PR: RenkuOS/Source 2738 (draft). Owner perf-scaling (4b00da). Branch mutex-spin-kdebug = 4d406e1682, on top of #2055 (320fc8d0e4). Draft PR, must merge after #2055.

- Reviews: first version ca15c63444 and the changes up to 4d406e1682 by the review agent (Opus): no blockers. /code-review still to do, once at the end.
- x86_64 (4 CPUs): first version finished, 2/2 load rounds, checkfs clean. New version: page faults and lock test done, load running.
- x86_gcc2h (2 CPUs): first version finished, 2/2 load rounds, checkfs clean. New version queued.
- Open: new version on 32-bit, longer load, real hardware, revert check, dupcheck before ready.
