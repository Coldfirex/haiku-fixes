# fault-truncate-deadlock: truncating a file that is read through mmap() hangs

PR: RenkuOS/Source 2842 (ready for review since 2027-01-02). Owner perf-scaling (4b00da). Branch fault-truncate-deadlock = 9c0910a2c5, one commit on main d14aec5744.

- Searched 2027-01-02: no RenkuOS PR or issue for it. air/OS fixed it in 20b999f9be (ported); Haiku and R5OS still have the problem (by reading). #2669 and #2129 change the same functions, no conflicts.
- Review 2027-01-02 of the first version: freeing the vnode of an unlinked file no longer waits for the fault's page, so the fault now holds a store reference. Re-review and /code-review high of the corrected version: nothing left. The commit was then only rebased and its message corrected.
- mmap_truncate_test shows the hang only with -s and a file that is not cached. The 60 second mode passes on main too.
- The output of the test must not go to the same volume: the hang holds the BFS journal, so the FAILED line never got written in the first try.
- The first deleted-file test never reached the new code (mmap() prefetches small files) and is not counted. The replacement is in evidence/hang-and-deleted-files-*.txt.
- stress-ng mmapaddr gives up after 0.5 s on main as well.
- Not seen in any run: the reservation being refilled.
- Issues 2007, 1927 and 979 read: other problems. dupcheck: only shared files. CI 8/8 green on 9c0910a2c5.
- Open: reviews. High-risk path: two approvals. Next: vm-read-around on top of it.
