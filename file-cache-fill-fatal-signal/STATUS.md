# file_cache: let a fatal signal end a zero fill again (PR #2434, ready for review since 2026-12-30, needs 2 approvals)
Follow-up to #1772 (truncate-no-eintr). Owner: perf-scaling (4b00da). Branch `file-cache-fill-fatal-signal`, head ea81efd861, on main be6fed69b6.

- Two commits: a lock per FAT file against size changes during a fill, and the check for a fatal signal before each chunk.
- The tested version (older main) differs in one wrapped line, one comment and an early return in _dosfs_undo_grow() that became an ASSERT.
- Measured with BFS on x86_64 and x86_gcc2h, see PR.md and evidence/.
- Duplicate check 2026-12-29: no RenkuOS PR or issue for it. Upstream Haiku and air/OS still have the interruptible wait.
- **Kernel panic in the test series, cause unknown:** five times, a read lock (rw_lock) was released too often during large BFS fills: twice without this change, three times with it. 70 fills with extra checks and 40 on hrev60072+4281 did not bring it back. The cause is still open, see the next point.

Real hardware (laptop, main 2b1ab1a2f1) and FAT on x86_gcc2h (older main, the version before the rebase): done 2026-12-29, all passed, see evidence/. The checkfs results are for the BFS volume holding the image, not for FAT.
O_NOCACHE on x86_gcc2h: done 2026-12-29, passed (evidence/nocache-x86_gcc2h-with.txt).

- **Large attributes panic, also on hrev60072+4281:** a 4000 MiB attribute gives "rw_lock_read_unlock(): lock not read-locked" on x86_64 and x86_gcc2h. Separate BFS bug, see bfs-attr-write-lock in IN-PROGRESS.md. Not known if it is behind the five panics above: they came in fills of plain files, but any program that writes a new attribute outside of the inode while pages are low could trigger it (by reading, not confirmed).

Large attributes: done 2026-12-30 on hrev60072+4859 with #2458 on x86_64 and x86_gcc2h, passed (evidence/bfs-attr-*). Signals end the fill in 0.05 to 7.41 s instead of 21 to 123 s. /code-review of head 7b46cec682 (2026-12-29): no problems in the change.
Review 2026-12-29 (own agent, does not count as an approval): no blockers in the code; its corrections to figures and texts are applied.

## 2026-12-30: review by DruSatori (automated, PASS, one minor note), answered, no code change
Note: dosfs_create() with O_TRUNC waits for the size lock while it holds the directory lock. Can't happen: file_create_vnode() always
passes O_EXCL to create(), so an existing file returns B_FILE_EXISTS before the size lock; open(O_CREAT | O_TRUNC) goes through
dosfs_open(), without the directory lock. By reading, no separate test. Head still 7b46cec682, approval asked for, 2 needed.

## 2026-12-31: rebased, two lines added, tested again
ea81efd861 = 7b46cec682 plus rw_lock_destroy() of the new lock in the error paths of _dosfs_read_vnode() and dosfs_create(). Own review of the
two lines: no blockers (does not count as an approval). Retest on hrev60072+4859 with #2625 (and #2056 on x86_64): passed on x86_64 and
x86_gcc2h, fsck.fat -n of both images clean, see evidence/fat-retest-*. Tests: growrace.c, fatstress.c, memhog.c, run by fz.sh.
CI of ea81efd861 green on 2026-12-31, approvals asked for (2 needed).
