# rwlock-compete: rw_lock writers compete for the lock instead of being handed it

PR: RenkuOS/Source 2831 (draft). Owner perf-scaling (4b00da). Branch rwlock-compete = 7a3554a8e7, one commit on top of #2738 (1d348fe725), which is on #2055. Merge order: #2055, #2738, this.

- Ported from air/OS efabfee08d (jmgasper). Searched 2027-01-01: no RenkuOS PR or issue, not in Haiku or R5OS. #1770 (open) changes the same function: fits, but needs a small rebase.
- Reviews by the review agent (Opus): first one two findings, both corrected; /code-review one finding (a woken writer could be passed over without limit), corrected with the 2 ms limit; re-review of that change clean. Afterwards only comments changed.
- Tested on x86_64 (8 CPUs) and x86_gcc2h (2 CPUs), KDEBUG_LEVEL 2: alternating boots, lock driver, 30 minutes of stress-ng, checkfs without errors, no panics.
- checkfs on the x86_64 VM reports 1936 blocks that could be freed; an untouched install of the same build does, too.
- Known cost: 10% writes with 200 us holds, up to about 20% slower. An attempt to avoid it (evidence/long-hold-experiment.diff) cost up to 15% with more writes and was dropped.
- Open: #2055 and #2738 merged first, then rebase; real hardware; a kernel without KDEBUG; dupcheck before ready. High-risk path: two approvals.
