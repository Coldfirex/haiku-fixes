When the block bitmap of a damaged volume marks the block of an inode in use as free, creating a file can be given that block. The new inode then gets the ID of the inode in use, and publishing its vnode makes the VFS panic: "vnode 2:514 already exists".

Before InodeAllocator::New() publishes the new vnode, ask the VFS with get_vnode_removed() whether a vnode with that ID is loaded. If it is, fail with B_BAD_DATA and report that the bitmap is wrong; checkfs repairs it. get_vnode_removed() only looks the vnode up in the VFS hash table, so creating files does not get slower.

The vnode of a removed inode does not count: `bfs_remove_vnode()` frees the block before the VFS forgets the vnode, so a new inode can get that block on an undamaged volume, too. `new_vnode()` waits for such a vnode. The first version of this PR (d6430bdfe8) missed that: creating files while others were removed could fail with "Bad data".

Not detected, as before: an inode in use that is not loaded, and blocks that are given out for the contents of a file or directory. Both can still overwrite inodes in use when the bitmap is wrong, so such a volume should be repaired with checkfs before anything is written to it.

Found by fuzzing BFS images with bfs_shell: the bitmap marked the root directory's block free, and the next file created there got the root's ID.

Haiku has the same code.

## Update after review (2026-12-16)

Reading the code again after the review, which passed, showed a case on an undamaged volume: `bfs_lookup()` and the entry cache look up an inode by its ID without the directory's lock, so `get_vnode_removed()` can find a vnode that is just being loaded with the ID of a removed inode. A create that got the block of that inode would then fail with "Bad data". The added commit looks again for up to 2 s, as `new_vnode()` does for a busy vnode, before it refuses the new inode.

- **This case was not reproduced.** A test with added delays (a slow lookup of a removed file, then a create on a nearly full volume) never got the same block, 0 of 10 on both architectures, with or without the change. The change is based on reading the code.
- The fixes of this review round for #1495, #1496, #1502, #1504, #1506, #1511 and #1512 in one build: `stress-ng` filerace, dir, rename, xattr (which ended at once), dentry and metamix on a 4 GB volume with 2 KiB blocks, two runs of up to 60 s each, `checkfs -c` after every run. x86 gcc2 VM: 12 of 12 checks without a complaint. x86_64 VM: 24 of 24 (the series twice, on main 3e9fde9135), and 40 further runs of filerace, also without a complaint.
- An earlier x86_64 series stopped giving output in or after its second filerace run, until a time limit of 25 minutes ended it. No debugger output was taken, so the cause is not known; it did not happen again in the runs above.
- Each of these PRs also builds alone without warnings (x86_64, bfs of main c95e3026c6).
- Hard resets under the same kind of load: afterwards there are files that cannot be opened, on the x86 gcc2 VM with unchanged BFS as well as with these fixes; on x86_64 only the fixes were tested, with the same result. That is a separate problem which this PR does not change. The earlier results below ("no lost or doubly used blocks" after hard resets) do not cover it.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-15).

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

All BFS fixes from this fuzzing were tested together, with the first version of this one unless noted; that version also builds alone without warnings on x86 gcc2.

- `bfs_shell` with AddressSanitizer and UBSan: every saved crash and hang image now finishes without a report, undamaged volumes give the same output as before, new volumes (1 to 8 KiB blocks, with and without indices) can be created and used, and 240000 further damaged images gave no crash and no hang.
- Running kernel, x86_64 and x86 gcc2 VMs, 100 of the saved images mounted, listed, queried, checked and written to: none crashes the kernel. 5 of them still stop a nightly kernel in BFS's own `Volume::Panic()`, which enters the debugger on detected damage when the kernel is built with `KDEBUG`. That is intended and not changed here.
- Undamaged volumes, both VMs, BFS as the boot volume: the stress-ng file system stressors that finished give the same results with and without the changes (`revio` and `filerace` hung with and without them, so they gave no result; `revio` is what later showed the mistake above), and `checkfs` finds no lost or doubly used blocks after 4 hard resets each.
- Corrected version, x86 gcc2 VM, undamaged volumes with 2 and 4 KiB blocks, `stress-ng --revio 2`, 30 s: 6 of 6 runs pass, as without the BFS fixes; with the first version 0 of 6. The passing runs were on a kernel that also had a fix for the page writer hang.
- Corrected version, same VM, volume whose bitmap marks 5 inodes in use as free, one of them open: creating a file there fails with "Bad data" and the log line, the kernel goes on, and `checkfs` repairs the bitmap. Writing to such a volume before the repair can still overwrite inodes that are not loaded.
- Corrected version, x86_64 VM: `stress-ng --revio 2` as above, 6 of 6 runs pass; with the first version 0 of 6.
- Corrected version, x86_64 VM, the same damaged volume: creating a file whose inode would get the block of an open file fails with "Bad data"; all 20 files are intact after the repair, also when two more files were created before it. After creating two directories before the repair, 2 of the 20 files were lost: the contents of the new directories had been written over their inodes. That is the case described above that this PR does not cover.
- Corrected version, x86_64 VM, the 100 saved damaged images in the running kernel again: the same 5 stop in `Volume::Panic()`, the others finish.
- x86 gcc2 VM: 120 cycles of random appends, cuts and `fsync()` with remount, comparison and `checkfs`, 0 wrong bytes; 12 hard resets during writes, all 572 MB that `sync()` had written were right.

First version, on main ee10160f62 with all 20 BFS fixes, kernel from the nightly hrev60072+2732, built 2026-12-13:

| Test | x86 gcc2 VM | x86_64 VM | laptop (x86_64), USB disk |
|---|---|---|---|
| 113 saved damaged images in the running kernel | 108 finish, 5 stop in `Volume::Panic()` as above | the same 108 and 5 | not run |
| random appends, cuts and `fsync()`, remount, compare, `checkfs` | not repeated | 120 cycles, 0 wrong bytes | 150 cycles, 0 wrong bytes |
| hard resets during writes | not repeated | 13, all 763 MB that `sync()` had written were right, `checkfs` clean | not run |
| `stress-ng --filerace`, 3 runs of 90 s | no failed index lookups, `checkfs` clean | the same | the same |

80000 further damaged images with `bfs_shell` from the same sources: no crash and no hang.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
