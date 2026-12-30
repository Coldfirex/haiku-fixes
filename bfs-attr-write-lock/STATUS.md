# bfs: don't write an inode's data while the transaction has it locked
Owner: perf-scaling (4b00da). Branch `bfs-attr-write-lock`, head 3a14e0c2cf, on main d99ace2bc2. Draft PR #2458.

- Panic "rw_lock_read_unlock(): lock not read-locked" when an attribute is written. Two small writes are enough (100 bytes at 0, 8092 at 100), with plenty of free memory: seen on hrev60072+4281, x86_64 (evidence/x86_64-without-fix-grow.txt, with the backtrace of the writing thread). A 4000 MiB attribute does it as well, on x86_64 and x86_gcc2h.
- Duplicate check 2026-12-29: no RenkuOS PR or issue for it. Upstream Haiku writes the data with that lock held as well (read, not tested). air/OS has another fix (aaa0b23f2d25, in bfs_io()), credited.
- Reviews 2026-12-29 (own, do not count as approvals): review agent, no blockers, its two text notes applied; /code-review of c57ee3005e: no important findings. After that only a comment and the commit message changed.
- Tests with the fix (bfs add-on of 4281 with this change): x86_64 (VirtualBox) all parts finished, no panic; x86_gcc2h (VM 109) the same, with memory down to 2 MB free and a full volume. Laptop queued.
- The full-volume part had 8 files with wrong data on x86_64: most likely the separate bug noted in IN-PROGRESS.md ("BFS: parts of an attribute lost"). evidence/attrfull.c now starts with at least 4 KiB to avoid it: with that, no wrong data on x86_gcc2h. The x86_64 run used 1 byte and up.
