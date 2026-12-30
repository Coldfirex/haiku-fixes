# bfs: don't write an inode's data while the transaction has it locked
Owner: perf-scaling (4b00da). Branch `bfs-attr-write-lock`, head c57ee3005e, on main d99ace2bc2. Draft PR #2458.

- Panic "rw_lock_read_unlock(): lock not read-locked" when a large new attribute is written while memory is short. Seen on hrev60072+4281 (x86_64), and with #2434 on x86_64 and x86_gcc2h.
- Duplicate check 2026-12-29: no RenkuOS PR or issue for it. Upstream Haiku writes the data with that lock held as well (read, not tested). air/OS has another fix (aaa0b23f2d25, in bfs_io()), credited.
- Reviews 2026-12-29 (own, do not count as approvals): review agent, no blockers, its two text notes applied; /code-review of c57ee3005e: no important findings.
- Tests (evidence/): large attributes with signals, attribute stress with normal and low memory, full volume. Running on x86_64 (VirtualBox); x86_gcc2h (VM 109) queued; laptop still to do.
