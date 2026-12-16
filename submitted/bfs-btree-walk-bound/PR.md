Title: bfs: stop B+tree walks that run in a cycle
Branch: bfs-btree-walk-bound

A damaged B+tree can link its nodes into a cycle. Only _SeekDown() bounds how far it walks (by the header's level count); the other walks only stop when a node links to itself. A cycle through two or more nodes makes them run forever while they hold the inode's lock: listing a directory prints the same entries without end, and a query or lookup never returns.

Count the nodes each walk visits and give up with an error once it has visited more nodes than the tree can hold: nodes lie below the tree's maximum size, where its stream has blocks. A walk through an intact tree visits each node at most once, so it never reaches that bound.

This covers TreeIterator::Goto(), Traverse() (the leaf links and the duplicate links) and Find(), and BPlusTree::Find(), Replace(), _InsertDuplicate() and _RemoveDuplicate() (the duplicate links). _SeekDown() also stops after as many nodes: its bound, the level count from the header, can be damaged as well. A TreeIterator starts counting again after Goto() and Find(), and when Update() moves it to another node, since it may then pass nodes it has passed before.

Found by fuzzing BFS images with bfs_shell: a directory whose leaf nodes link to each other in a loop made "ls" list its entries forever. Duplicate nodes linked in a loop made creating a file hang in _InsertDuplicate().

Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** [R5OS PR #5512](https://github.com/r5-operating-system/r5os/pull/5512) (open) bounds the same walks in another way: by the tree's level count going down, and by key order and the number of nodes along the leaves and duplicates. Haiku master and air/OS have the same code as RenkuOS.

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

