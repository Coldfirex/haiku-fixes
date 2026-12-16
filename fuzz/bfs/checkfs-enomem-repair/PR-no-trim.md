DRAFT, not submitted. Open: user approval. The injected "cannot start" case was only run on x86_64.
Title: bfs: don't wait for the journal in bfs_put_vnode() during a check
Branch: bfs-no-trim-during-check

`checkfs` locks the journal for the whole check. When the VFS frees an unused vnode meanwhile, `bfs_put_vnode()` starts a transaction to trim its preallocated blocks, and so waits for the end of the check with the vnode marked busy. When `checkfs` reaches that inode, `get_vnode()` gives up after 10 seconds with `B_BUSY`: the check stalls, reports a healthy inode as "could not be opened", and counts its blocks as free. A repairing `checkfs` would really free them.

Only the thread that runs the check skipped the trimming. Now every thread skips it during a check. The blocks still belong to the inode, and are trimmed when its vnode is freed the next time.

Starting a check could also fail and leave its visitor behind, and every later check then failed with `B_BUSY` until the volume was mounted again. The visitor is now deleted in that case, also because trimming would otherwise stay off.

Left over: a thread that saw no check yet, and is then overtaken by the start of one, still waits. "bfs: don't repair the block bitmap when inodes could not be checked" keeps a repair from doing harm in that case.

## Found by / Other systems

- **Found by:** `checkfs -c /boot` on an idle 32-bit VM with 300000 nodes; kernel debugger output showed the low resource manager waiting in `bfs_put_vnode()`.
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-16).

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

Together with the other open BFS fixes, kernel from the nightly hrev60072+2732, built 2026-12-13.

- x86 gcc2 VM, 10 times `checkfs -c /boot` each: the nightly's bfs missed a healthy inode in 9 of 10 checks, with up to 1168 blocks too many counted as "could be freed"; with the change 0 of 10, and the same 299701 nodes every time. That was the first version, without deleting the visitor.
- x86_64 VM: `checkfs -c /boot` complete 3 of 3 times.
- x86_64 VM, a check started with a bad buffer so that it fails: without the change the next `checkfs -c` fails with "busy", with it that one runs, exit code 0.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
