# rwlock-compete: rw_lock writers compete for the lock instead of being handed it

PR: RenkuOS/Source 2831 (draft). Owner perf-scaling (4b00da). Branch rwlock-compete = 7a3554a8e7, one commit on top of #2738 (1d348fe725), which is on #2055. Merge order: #2055, #2738, this.

- Ported from air/OS efabfee08d (jmgasper). Searched 2027-01-01: no RenkuOS PR or issue, not in Haiku or R5OS. #1770 (open) changes the same function: fits, but needs a small rebase.
- Reviews by the review agent (Opus): first one two findings, both corrected; /code-review one finding (a woken writer could be passed over without limit), corrected with the 2 ms limit; re-review of that change clean. Afterwards only comments changed.
- Tested on x86_64 (8 CPUs) and x86_gcc2h (2 CPUs), KDEBUG_LEVEL 2: alternating boots, lock driver, 30 minutes of stress-ng, checkfs without errors, no panics.
- checkfs on the x86_64 VM reports 1936 blocks that could be freed; an untouched install of the same build does, too.
- 2027-01-01 22:50: the lock driver comparison on the second x86_64 VM was NOT valid: the kernel before the change was built at KDEBUG_LEVEL 1, the new one and the driver at level 2. This concerns the speed factors, the slowdown with long holds, the longest writer wait before the change on 8 CPUs, and the panic of the old kernel. All removed from the PR, being repeated with a level 2 kernel. The areap results (x86_64 and x86_gcc2h) compared level 2 with level 2.
- Open: #2055 and #2738 merged first, then rebase; real hardware; a kernel without KDEBUG; dupcheck before ready. High-risk path: two approvals.
