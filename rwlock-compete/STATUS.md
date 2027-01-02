# rwlock-compete: rw_lock writers compete for the lock instead of being handed it

PR: RenkuOS/Source 2831 (draft). Owner perf-scaling (4b00da). Branch rwlock-compete = 82d591eb13, one commit on top of #2738 (1d348fe725), which is on #2055. Merge order: #2055, #2738, this.

- Ported from air/OS efabfee08d (jmgasper). Searched 2027-01-01: no RenkuOS PR or issue, not in Haiku or R5OS. #1770 (open) changes the same function: fits, but needs a small rebase.
- Reviews by the review agent (Opus): first one two findings, both corrected; /code-review one finding (a woken writer could be passed over without limit), corrected with the 2 ms limit; re-review of that change clean. Afterwards only comments changed.
- Tested on x86_64 (8 CPUs) and x86_gcc2h (2 CPUs), KDEBUG_LEVEL 2: alternating boots, lock driver, 30 minutes of stress-ng, checkfs without errors, no panics.
- checkfs on the x86_64 VM reports 1936 blocks that could be freed; an untouched install of the same build does, too.
- 2027-01-01: the first lock driver comparison was not valid (kernel before the change at KDEBUG_LEVEL 1, after it at 2) and was removed from the PR. Repeated with both at level 2, 8 runs per kernel, 768 test lines with broken 0, lost 0: 10% writes with 200 us holds 5 to 18% slower, 1% writes 2 to 9% slower, everything else equal or faster.
- The kernel before the change panics in the timed reader test at level 2, too (evidence/before-panic-timed-reader.txt).
- Handing over sooner after long holds (evidence/long-hold-experiment.diff) was dropped: up to 10% faster with 10% writes, up to 15% slower with more.
- 2027-01-02: repeated with both kernels at KDEBUG_LEVEL 1 on x86_64 (evidence/x86_64-without-kdebug.txt; driver 2 runs per kernel, 212 test lines with broken 0, lost 0): same result, 30 minutes of stress-ng and checkfs clean, no panics.
- 2027-01-02: laptop (4 cores, 8 threads), 4 alternating boots (evidence/laptop-x86_64.txt): areas 2.4x/1.6x and programs 1.4x/1.5x with 4/8 processes, but the lock test is slower with 8 mostly reading threads (10% writes 20 to 30%, 1% writes 8 to 16%). Not seen in the VMs for short holds. Cause not known yet. No panics, no lost updates.
- 2027-01-02: cause found with a kernel with switchable parts (evidence/reader-rule-variants.*): readers that took a just released lock one by one while others stayed queued behind the writer. New rule: only when no reader is queued or the writer was woken 25 us ago or earlier; readers may join others for at most 2 ms. Slowdown gone on the laptop (8 threads: 10% writes 1.05 to 1.08x, 1% writes 1.01 to 1.02x), gains kept.
- New version 82d591eb13: review agent (Opus, changes only) and /code-review without findings. All tests repeated on x86_64, x86_gcc2h and the laptop: no lost updates, no panics, stress-ng and checkfs clean. Not repeated: KDEBUG_LEVEL 1. Page faults looked up to 22% slower in 4 boots, not confirmed over 12 alternating boots.
- Open: #2055 and #2738 merged first, then rebase; dupcheck before ready. High-risk path: two approvals.
