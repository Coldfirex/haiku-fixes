DRAFT, not submitted. Open: user approval; #1511 must be merged first. The index-pass case is not shown on 32-bit.
Title: bfs: don't repair the block bitmap when inodes could not be checked
Branch: bfs-check-incomplete-repair

A repairing `checkfs` replaces the block bitmap with the blocks of the inodes it visited. An inode that could not be opened for a passing reason (out of memory, or `B_BUSY` because the VFS is just freeing its vnode) was only printed as "could not be opened". Its blocks, and for a directory those of everything below it, were then marked as free, although `checkfs` reported success. After the next mount, new files are written over them.

Now `checkfs` remembers that the check was incomplete:

- The bitmap and the indices are left alone, and `checkfs` fails with the reason, also with `-c`.
- If an inode cannot be opened in the later pass that rebuilds the indices, the rebuilt indices are kept, but `checkfs` fails too, because that inode may be missing in them. The next check does not notice such an index.
- If there is no memory to remember a directory for later, the check stops.

Inodes that are damaged (`B_BAD_VALUE`, `B_BAD_DATA`) do not count as "not checked", so damaged volumes can still be repaired. A directory whose tree cannot be opened does count, as its contents are unknown.

This builds on #1511 and contains its commit.

## Found by / Other systems

- **Found by:** `checkfs -c /boot` on a 32-bit VM after 50 stress-ng stressors: more than 70 healthy directories "could not be opened" (out of memory), and 816129 blocks "could be freed". Then also on an idle system, with `B_BUSY`.
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-16). R5OS pull request #5512 (open) has the same idea for directories whose tree cannot be read to the end.

## Revert plan

Revert the commit. Nothing depends on it; a repair after an incomplete check is then dangerous again.

## How this was tested

x86_64 VM, kernel from the nightly hrev60072+2732, built 2026-12-13, bfs with this change and the other open BFS fixes. Test builds returned `B_BUSY` for chosen names while checking:

| Repair, remount, fill the volume, remount (one round each) | without this change | with it |
|---|---|---|
| exit code of the repairing `checkfs` | 0 | 1 |
| blocks of healthy files marked as free | 4413 | none, nothing repaired |
| damaged files afterwards | 10 of 13 | 0 of 13 |

- An inode that cannot be opened only in the index pass: exit code 1, 600 of 601 names in the index. Without the injected error: exit code 0, 601 of 601.
- Builds without injected errors: `checkfs -c /boot` complete 3 of 3 times; 8 rounds of `stress-ng --revio`, `rm -rf` and a repairing `checkfs` at the same time: volume clean, all 80 files right. In one round the stress-ng load ended with exit code 2; its output was lost, so the reason is not known.
- 100 saved damaged images in the running kernel: 5 stop in BFS's own `Volume::Panic()`, as without this change; the others finish.
- x86 gcc2 VM, the same nightly kernel, the repair, remount, fill, remount test with the same injected errors, 2 rounds each: without this change 10 of 13 files damaged in both rounds, exit code 0; with it 0 of 13 in both rounds, exit code 1. The injected error in the index pass was only tested on x86_64.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
