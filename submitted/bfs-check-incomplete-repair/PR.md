Title: bfs: don't repair the block bitmap when inodes could not be checked
Branch: bfs-check-incomplete-repair (commit e17b572b5e on main f3caf70166)

## Summary

A repairing `checkfs` replaces the block bitmap with the blocks of the inodes it visited. An inode that could not be opened for a passing reason (out of memory, or `B_BUSY` because the VFS is just freeing its vnode) was only printed as "could not be opened". Its blocks, and for a directory those of everything below it, were then marked as free, although `checkfs` reported success. After the next writes, healthy files are overwritten.

Now `checkfs` remembers that the check was incomplete:

- The bitmap and the indices are left alone, and `checkfs` fails with the reason, also with `-c`.
- If an inode cannot be opened in the later pass that rebuilds the indices, the rebuilt indices are kept, but `checkfs` fails too, because that inode may be missing in them.
- A damaged inode that stays in its directory, because it could not or must not be removed (`-c`, or the removal failed), counts as not checked too: its blocks are not known.
- If there is no memory to put a directory on the traversal stack, the traversal stops and `checkfs` fails, instead of silently skipping that directory.

Damaged inodes that a repair removes do not count as "not checked", so damaged volumes can still be repaired. A directory whose tree cannot be opened does count, as its contents are unknown.

Haiku made its own version in 4f350f6a64 ("Problem discovered via RenkuOS"): it counts failed opens, and `WriteBackCheckBitmap()` returns `B_PARTIAL_READ`. In Haiku's kernel interface that return value is ignored, so `checkfs` still exits 0 and prints nothing, there is no check in the index pass, and a failed push onto the stack is still skipped. This PR covers those cases; it took over Haiku's one extra case (a damaged inode left in its directory).

## Found by / Other systems

- **Found by:** `checkfs -c /boot` on a 32-bit VM after 50 stress-ng stressors: more than 70 healthy directories "could not be opened" (out of memory), and 816129 blocks "could be freed". Then also on an idle system, with `B_BUSY`.
- **Other systems:** Haiku: 4f350f6a64, see above. air/OS (airos-works/haiku master) and R5OS (r5-operating-system/r5os main) have the code as RenkuOS had it. No open or merged RenkuOS PR covers this.

## Revert plan

Revert the single commit. Nothing depends on it. Afterwards a repair after an incomplete check can again mark blocks in use as free.

## How this was tested

Test builds of this change and of main returned `B_BUSY` for chosen names while checking (an injection used only for testing, not part of this PR). Each test makes a fresh BFS image, so nothing depends on the system volume's state. The fresh test kernel and `bfs` were packaged and their md5 compared with the loaded files after each reboot.

| Test | main | this change |
|---|---|---|
| Repair while 10 of 13 files can't be opened, then remount, fill the volume, remount | exit 0, 10 of 13 files damaged | exit 1 ("Device/File/Resource busy"), 0 of 13 damaged |
| Index rebuild while one file can't be opened | exit 0, 600 of 601 names in the index, no message | exit 1, 600 of 601 reported |
| Same, nothing injected | exit 0, 601 of 601 | exit 0, 601 of 601 |
| One inode's magic zeroed, `checkfs -c` | exit 0 | exit 1 ("Bad data") |
| Same, repairing `checkfs` | entry removed, exit 0, other 5 files intact | the same |

This commit, on main f3caf70166 (rebased today over #1512, which also changed the walker's pushes; the conflict was resolved so both work together):
- x86_64 VM (VirtualBox, nightly hrev60072+3365, built 2026-12-19) with the kernel and `bfs` of main f3caf70166: every row above. `checkfs -c` under load: a fresh 4 GiB volume with stress-ng hdd, revio, filerace and dentry (2 each) for 480 s, `checkfs -c` every 20 s: 23 of 23 checks exit 0 with this change (22 of 22 on main); a repair after the load and a check after remounting were clean.
- x86 gcc2 hybrid VM (Proxmox, spinning disk), nightly hrev60072+3596 (built 2026-12-22) with the kernel of main f3caf70166: every row above, the same results.

The same change before the rebase, on main fe316a2968:
- x86_64 VM (Proxmox, SSD), nightly hrev60072+3596 (main 4e920a21cf, built 2026-12-22): every row above; under load 23 of 23 checks exit 0 (22 of 22 on main).
- Laptop (Dell XPS 15 9560, NVMe), the same base and kernel: every row above with the same results; under load 24 of 24 checks exit 0 (23 of 23 on main).
- x86 gcc2 hybrid VM, nightly hrev60072+3092 (built 2026-12-17): every row above.

On every system and build, `checkfs -c /boot` twice: exit 0. stress-ng's revio stressor reports "failed" on all builds, with and without this change: hdd fills the volume and revio's `ftruncate()` gets "No space left on device". In one laptop round and in one of eleven VM rounds on main, the volume could not be unmounted after the load ("Device/File/Resource busy"), with and without this change; that is looked into separately.
No KDL, panic or assertion in any run.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
