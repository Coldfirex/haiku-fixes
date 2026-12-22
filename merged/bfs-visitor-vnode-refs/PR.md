FileSystemVisitor (used by checkfs and when resizing) keeps a reference to every node on its stack, and puts it when it pops the node. It pushed the root, the index directory, removed inodes and an inode's attribute directory after Vnode::Keep() without checking that get_vnode() had succeeded. When it had not, popping the node put a vnode the walker never got, and the VFS panicked: "put_vnode(...): not found!" on a damaged volume (an attribute directory run that points to no valid inode), and "ASSERT FAILED: oldRefCount > 0" on an undamaged one, when checkfs ran while deleted files were still being freed.

Now a node is pushed only when its reference was taken. An attribute or index directory that cannot be opened is reported and not visited.

A removed inode that cannot be opened anymore must not just be skipped, as the first version of this PR (a1b12803a8) did: the VFS is freeing it, and `bfs_remove_vnode()` waits for the journal that checkfs holds. A repairing checkfs would mark its blocks as free, and they would be freed a second time afterwards, when they could be in use by another file. So `CheckVisitor` now takes the blocks of such an inode from the list of removed inodes, which only changes with the journal locked. If that fails, or the root directory cannot be opened, the check does not start.

Found by mounting fuzzed BFS images in the kernel, and with checkfs directly after `stress-ng --revio --filerace` and `rm -rf`. Haiku has the same code.

## Update after review (2026-12-16)

`checkfs` did not report an attribute or index directory it could not open; that only went to the syslog, or nowhere. With the added commit, such a directory is put on the stack as well, but without a reference. `Next()` tries to open it again and lets `checkfs` report it if that fails.

Test: the block that should hold the directory's inode holds file data instead, on both architectures.

| | main | before this update | now |
|---|---|---|---|
| attribute directory | x86 gcc2: panic "put_vnode(...): not found!"; x86_64: the test stopped, no message captured | not in the report | "could not be opened" |
| index directory | not reached | not in the report | "could not be opened" |

- The panic on an undamaged volume is now captured on x86_64 too: main's BFS, `stress-ng --filerace 2` for 60 s, then `checkfs -c`: "ASSERT FAILED (vfs.cpp:1072): oldRefCount > 0", from `FileSystemVisitor::Next()` through `put_vnode()`, after the first run. With the fixes, on the same kernel, 8 of 8 such runs pass.
- Not changed here: for an entry of a directory that cannot be opened, `checkfs` still shows the error under the next name, or not at all if none follows. That is an old bug.
- The fixes of this review round for #1495, #1496, #1502, #1504, #1506, #1511 and #1512 in one build: `stress-ng` filerace, dir, rename, xattr (which ended at once), dentry and metamix on a 4 GB volume with 2 KiB blocks, two runs of up to 60 s each, `checkfs -c` after every run. x86 gcc2 VM: 12 of 12 checks without a complaint. x86_64 VM: 24 of 24 (the series twice, on main 3e9fde9135), and 40 further runs of filerace, also without a complaint.
- An earlier x86_64 series stopped giving output in or after its second filerace run, until a time limit of 25 minutes ended it. No debugger output was taken, so the cause is not known; it did not happen again in the runs above.
- Each of these PRs also builds alone without warnings (x86_64, bfs of main c95e3026c6).
- Hard resets under the same kind of load: afterwards there are files that cannot be opened, on the x86 gcc2 VM with unchanged BFS as well as with these fixes; on x86_64 only the fixes were tested, with the same result. That is a separate problem which this PR does not change. The earlier results below ("no lost or doubly used blocks" after hard resets) do not cover it.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-15).

## Revert plan

Revert the commit, and first "bfs: do not walk a directory twice in FileSystemVisitor" if that is merged, which is built on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

All BFS fixes from this fuzzing were tested together, with the first version of this one unless noted; that version also builds alone without warnings on x86 gcc2.

- `bfs_shell` with AddressSanitizer and UBSan: every saved crash and hang image now finishes without a report, undamaged volumes give the same output as before, new volumes (1 to 8 KiB blocks, with and without indices) can be created and used, and 240000 further damaged images gave no crash and no hang.
- Running kernel, x86_64 and x86 gcc2 VMs, 100 of the saved images mounted, listed, queried, checked and written to: none crashes the kernel. 5 of them still stop a nightly kernel in BFS's own `Volume::Panic()`, which enters the debugger on detected damage when the kernel is built with `KDEBUG`. That is intended and not changed here.
- Undamaged volumes, both VMs, BFS as the boot volume: the stress-ng file system stressors that finished give the same results with and without the changes (`revio` and `filerace` hung with and without them and gave no result), and `checkfs` finds no lost or doubly used blocks after 4 hard resets each.
- Repeated on the x86 gcc2 VM on 2026-12-16 with all 20 BFS fixes and a fix for the page writer hang that had stopped `revio`: 50 of 50 stressors ran without a failure (17 of them have nothing to test on this system), including `revio` and `filerace`. `revio` had shown a mistake in the first version of #1502, which is corrected there; this run has the corrected version.
- Extended version, x86 gcc2 VM, undamaged 4 GB volume: `stress-ng --revio 1 --filerace 2` for 45 s, then `rm -rf` with a repairing `checkfs` three times right behind it while other files are written. 20 rounds: `checkfs` always clean, the files of the 14 rounds that were compared are right. With the first version, 6 rounds left a negative count of used blocks, blocks of inodes in use marked as free, and 6 of 60 files could not be created. These kernels also had a fix for the page writer hang.
- One of the two runs of that test stopped for more than 4 minutes after 6 rounds; the cause is not known yet.
- Extended version, x86_64 VM: the same load and a repairing `checkfs` at the same time, 8 rounds: `checkfs` clean, all 80 files right. In one round the stress-ng load ended with exit code 2; its output was lost, so the reason is not known. The 100 saved damaged images in the running kernel: the same 5 stop in `Volume::Panic()`, the others finish.
- Not tested: a removed inode that has attributes and cannot be opened while `checkfs` runs.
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
