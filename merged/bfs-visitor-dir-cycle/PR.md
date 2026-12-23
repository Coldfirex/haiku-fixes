A directory has exactly one entry referring to it, but on a damaged volume another entry can refer to the same directory, even one inside the directory itself or below it. FileSystemVisitor pushed every directory it found on its stack, so such a cycle made checkfs (and resizing) walk the same directories forever, without an error and without any end.

Remember the block number of every directory pushed during a traversal in a small open addressing hash set, and push a directory only the first time it is found. Its other entries are reported by `checkfs` (see the update below). The set holds one off_t per directory, and is freed by Stop(); if it cannot grow, the traversal goes on as before.

The stored parent of the directory is not used to pick the right entry: with a wrong parent field (which checkfs could otherwise just report) a whole subtree would be skipped, and in repair mode its blocks would then be freed as unused.

The extra entry itself is left in place.

Found by fuzzing BFS images with bfs_shell; checkfs on such an image never returned, in fs_shell and in the kernel.

Rebased on 2026-12-16 on the extended version of #1511, which this PR contains. Please merge #1511 first. The rebased version was tested together with #1511 on x86 gcc2 and x86_64; on x86_64 also with the 100 saved damaged images (the same 5 stop in `Volume::Panic()`, the others finish).

## Update after review (2026-12-16)

The review found that `checkfs` no longer reported such damage: it used to notice it only because it visited the directory twice and found its blocks already set. The PR now has a hook, `DuplicateDirectoryFound()`, that is called instead of the second visit. `checkfs` reports the extra entry (or the inode that refers to a shared attribute directory) as having blocks already set, and counts the blocks of the directory's inode. The damage itself is not repaired, as before.

It is rebased on the updated #1511, which it contains. Please merge #1511 first.

| damage, x86_64 and x86 gcc2 | main | before this update | now |
|---|---|---|---|
| directory with a second entry | reported | `checkfs` only says that the names differ, the rest is in the syslog | reported |
| directory that contains itself | never ends, stopped after 45 s | ends, reported the same incomplete way | ends, reported |
| attribute directory shared by two files | reported | not reported | reported |

- The fixes of this review round for #1495, #1496, #1502, #1504, #1506, #1511 and #1512 in one build: `stress-ng` filerace, dir, rename, xattr (which ended at once), dentry and metamix on a 4 GB volume with 2 KiB blocks, two runs of up to 60 s each, `checkfs -c` after every run. x86 gcc2 VM: 12 of 12 checks without a complaint. x86_64 VM: 24 of 24 (the series twice, on main 3e9fde9135), and 40 further runs of filerace, also without a complaint.
- An earlier x86_64 series stopped giving output in or after its second filerace run, until a time limit of 25 minutes ended it. No debugger output was taken, so the cause is not known; it did not happen again in the runs above.
- Each of these PRs also builds alone without warnings (x86_64, bfs of main c95e3026c6).
- Hard resets under the same kind of load: afterwards there are files that cannot be opened, on the x86 gcc2 VM with unchanged BFS as well as with these fixes; on x86_64 only the fixes were tested, with the same result. That is a separate problem which this PR does not change. The earlier results below ("no lost or doubly used blocks" after hard resets) do not cover it.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-15).

Needs "bfs: put on the walker's stack only nodes it holds a reference to" (#1511) first; only the last commit is new here.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

All BFS fixes from this fuzzing were tested together; this change also builds alone without warnings on x86 gcc2.

- `bfs_shell` with AddressSanitizer and UBSan: every saved crash and hang image now finishes without a report, undamaged volumes give the same output as before, new volumes (1 to 8 KiB blocks, with and without indices) can be created and used, and 240000 further damaged images gave no crash and no hang.
- Running kernel, x86_64 and x86 gcc2 VMs, 100 of the saved images mounted, listed, queried, checked and written to: none crashes the kernel. 5 of them still stop a nightly kernel in BFS's own `Volume::Panic()`, which enters the debugger on detected damage when the kernel is built with `KDEBUG`. That is intended and not changed here.
- Undamaged volumes, both VMs, BFS as the boot volume: the stress-ng file system stressors that finished give the same results with and without the changes (`revio` and `filerace` hung with and without them and gave no result), and `checkfs` finds no lost or doubly used blocks after 4 hard resets each.
- Repeated on the x86 gcc2 VM on 2026-12-16 with all 20 BFS fixes and a fix for the page writer hang that had stopped `revio`: 50 of 50 stressors ran without a failure (17 of them have nothing to test on this system), including `revio` and `filerace`. `revio` had shown a mistake in the first version of #1502, which is corrected there; this run has the corrected version.
- x86 gcc2 VM: 120 cycles of random appends, cuts and `fsync()` with remount, comparison and `checkfs`, 0 wrong bytes; 12 hard resets during writes, all 572 MB that `sync()` had written were right.

On current main (ee10160f62) with all 20 BFS fixes, kernel from the nightly hrev60072+2732, built 2026-12-13:

| Test | x86 gcc2 VM | x86_64 VM | laptop (x86_64), USB disk |
|---|---|---|---|
| 113 saved damaged images in the running kernel | 108 finish, 5 stop in `Volume::Panic()` as above | the same 108 and 5 | not run |
| random appends, cuts and `fsync()`, remount, compare, `checkfs` | not repeated | 120 cycles, 0 wrong bytes | 150 cycles, 0 wrong bytes |
| hard resets during writes | not repeated | 13, all 763 MB that `sync()` had written were right, `checkfs` clean | not run |
| `stress-ng --filerace`, 3 runs of 90 s | no failed index lookups, `checkfs` clean | the same | the same |

80000 further damaged images with `bfs_shell` from the same sources: no crash and no hang.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
