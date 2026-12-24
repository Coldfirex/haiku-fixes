Title: bfs: say in checkfs when a check could not be completed
Branch: bfs-checkfs-incomplete-message (commit 0e4fc03f75 on #1959's befd6fcdfa, main f3caf70166)

## Summary

Follow-up to #1959, stacked on it: this branch contains #1959's commit, and only the last commit is new. Please review and merge #1959 first.

With #1959, a check that could not look at every inode no longer repairs the block bitmap and fails with the reason. But `checkfs` then only says "Repairing failed: Device/File/Resource busy", and the counters above it still say "0 blocks could be freed". 12akakor asked in the review of #1959 for a message that tells the user what this means.

Now the BFS disk system add-on and `checkfs` in `bfs_shell` print one more message after the counters when the check failed:

- The check stopped in the pass that checks the blocks: "The check could not be completed: <reason>. The number of blocks that could be freed is not known, and the block bitmap was not repaired completely." With `-c` the last part is left out, as nothing is repaired.
- The check stopped in the pass that rebuilds broken indices: "The broken indices could not be rebuilt completely: <reason>. They may lack some entries."

"Not repaired completely" rather than "not repaired": the bitmap is written in parts of 512 blocks, each in its own transaction, so a write error in a later part leaves the earlier parts written. A healthy check prints nothing new. The message goes to standard output with the rest of the report, so it stays after the counters when the output is saved to a file.

## Found by / Other systems

- **Found by:** 12akakor's review of #1959 (review 6496023138): "users see only Repairing failed plus a reason, not that the bitmap was left unchanged".
- **Other systems:** Haiku, air/OS and R5OS print nothing like this. Haiku's own version of #1959 (4f350f6a64) does not report the incomplete check to `checkfs` at all. No open or merged RenkuOS PR changes these two files; #1964 changes other files of the same add-on.

## Revert plan

Revert the single commit. Nothing depends on it; `checkfs` then again prints only "Repairing failed" and the reason.

## How this was tested

The tests use a test build of the `bfs` file system of #1959 that returns `B_BUSY` or `B_NO_MEMORY` for chosen names while checking (an injection used only for testing, not part of this PR), with the kernel of main f3caf70166. Each case makes a fresh BFS image. The test kernel, `bfs` and this disk system add-on were packaged, and after the reboot their md5 was compared with the installed files.

| Case | exit | new message |
|---|---|---|
| Repairing `checkfs`, broken size index, root directory tree can't be opened while the indices are rebuilt | 1 | "The broken indices could not be rebuilt completely: Bad data" |
| Same, one file can't be added to the rebuilt index | 1 | "The broken indices could not be rebuilt completely: Out of memory" |
| Same, nothing injected | 0 | none |
| `checkfs -c` on a read-only volume, 3 files can't be opened | 1 | "The check could not be completed: Device/File/Resource busy", without the bitmap part |
| Repairing `checkfs`, read-write volume, 3 files can't be opened | 1 | the same, with "and the block bitmap was not repaired completely" |
| Repairing `checkfs` on a healthy volume; `checkfs -c /boot` | 0 | none |

- x86_64 VM (VirtualBox), nightly hrev60072+3596 (built 2026-12-22): every row, with this commit (add-on e6a5593c).
- x86_64 VM (Proxmox, SSD), the same base: every row, with the commit before the message moved from standard error to standard output (only the stream differs).
- x86 gcc2 hybrid VM (Proxmox, spinning disk), the same base: every row, with this commit (add-on db84b8b5), and before that with the earlier version.
- `bfs_shell` (`<build>bfs_shell`) builds; no warnings in the two changed files.

No KDL, panic or assertion in any run.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
