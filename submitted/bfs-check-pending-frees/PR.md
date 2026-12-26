# bfs: fix the number of blocks checkfs says could be freed

On a damaged volume where files share blocks, `checkfs` can report that 18446744073709551488 blocks could be freed. This makes it report 0 in that case, and say that the stored number of used blocks is too low.

## What is wrong

`used_blocks` in the super block is reduced for each file that is deleted. When files share blocks, the blocks are subtracted more than once, or while another file still uses them. `CheckVisitor::WriteBackCheckBitmap()` then gets a negative number of blocks that could be freed. It has a test for that, but stores the number in `check_control::stats.freed` first, which is unsigned, so the test never applies.

Only the report is wrong. The repair itself does the right thing on `main`, and it still does with this change: no data is lost either way. BFS also corrects `used_blocks` when it mounts a volume, so this shows only until the volume is mounted again.

## What changes

- The number is computed signed. If it is negative, `checkfs` reports 0 blocks.
- `checkfs` and `bfs_shell` also print "The number of used blocks stored on the volume is too low." ("was", after a repair). Without that, `checkfs -c` could print only zeros for a volume that needs a repair. The kernel reports it with a new error flag, `BFS_USED_BLOCKS_TOO_LOW`, when the check is stopped. The size of `check_control` does not change, so an old `checkfs` works with a new kernel, and the other way around.
- The syslog has both numbers, for example `bfs: used_blocks is 654, but 782 blocks are in use`.
- The condition for the repair compares `used_blocks` with the counted blocks directly. Until now, a repair without missing blocks ran only because the wrong number was not 0, so fixing the test alone would have stopped `checkfs` from repairing `used_blocks`. The new condition gives the same answer as the old one in all cases: with missing blocks, both are true; without, the old number was exactly the difference that is compared now.

The change is +33 −5 lines. Haiku has the same bug.

It does not depend on another PR. #2049 and #2090 add a member to `CheckVisitor` in the same place, so whichever is merged later needs a trivial rebase (keep both members).

## Revert plan

Revert the commit. Nothing on disk changes, and the new flag is only used by `checkfs` and `bfs_shell`, so nothing else is needed. `checkfs` would print the huge number again.

## How this was tested

Change class: file system, repair path. Tested in VMs only, on x86_64 and x86_gcc2h, on file system images; there was no run on real hardware. The change does no disk I/O of its own.

`main` (c639abb951) and this change were built and run on the same VMs. The checksums of the loaded files were compared with the build before each run. Files that share blocks were made by editing an image. Three cases, three trials each, with the volume staying mounted:

| Case | `main`, could be freed | This change |
|---|---|---|
| One of two files that share blocks is deleted | 18446744073709551488 | 0, and "too low" |
| Both are deleted | 18446744073709551488 | 0, and "too low" |
| Two of three are deleted | 18446744073709551360 | 0, and "too low" |

The results were the same in all nine trials on both architectures. "Too low" was printed in every check where the count was wrong, and in no other. If the missing blocks explain the difference, `checkfs` reports those, as before, and the new line is not printed. After a repair, the next `checkfs` found nothing, with `main` and with this change, and the remaining files were intact.

`bfs_shell` was run on 32-bit: both files were deleted in it, then `checkfs -c` said "is too low", `checkfs` "was too low", and the next `checkfs -c` neither. It builds without warnings on both architectures, as do `bfs` and the disk system add-on. After these runs, only a comment and the line break inside a string were changed.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
