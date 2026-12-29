# file_cache: let a fatal signal end a zero fill again (draft PR #2434)
Follow-up to #1772 (truncate-no-eintr). Owner: perf-scaling (4b00da). Branch `file-cache-fill-fatal-signal`, head 7b46cec682, on main 2b1ab1a2f1.

- Two commits: a lock per FAT file against size changes during a fill, and the check for a fatal signal before each chunk.
- The tested version (older main) differs in one wrapped line, one comment and an early return in _dosfs_undo_grow() that became an ASSERT.
- Measured with BFS on x86_64 and x86_gcc2h, see PR.md and evidence/.
- Duplicate check 2026-12-29: no RenkuOS PR or issue for it. Upstream Haiku and air/OS still have the interruptible wait.
- **Kernel panic in the test series, cause unknown:** five times, a read lock (rw_lock) was released too often during large BFS fills: twice without this change, three times with it. 70 fills with extra checks and 40 on hrev60072+4281 did not bring it back. Whether hrev60072+4281 can panic like this is not known.

Real hardware (laptop, main 2b1ab1a2f1) and FAT on x86_gcc2h (older main, the version before the rebase): done 2026-12-29, all passed, see evidence/. The checkfs results are for the BFS volume holding the image, not for FAT.
Still to do: large attributes (first try on VM 108: the VM, on the stock kernel, stopped answering; no log, repeated), O_NOCACHE on x86_gcc2h. /code-review of head 7b46cec682 (2026-12-29): no problems in the change.
Review 2026-12-29 (own agent, does not count as an approval): no blockers in the code; its corrections to figures and texts are applied.
