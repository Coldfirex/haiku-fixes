disk_super_block::IsValid() shifted by the block shift and the allocation group shift and divided by the group size before checking them. They come from the disk: a shift count of 64 or more is undefined (on x86 only its low bits are used, so a block shift of 0x4000000b passed the check as 11, and the bitmap buffer was then allocated with another size), and a group shift of 32 or more made the divisor of divide_roundup() 0. The log, root and index directory runs were never checked, so a run in an allocation group that does not exist (negative or past the last one) gave block numbers outside the volume, which the block cache answers with a panic(). log_start and log_end were not checked either: a log end far past the log overflowed the free log block count (Journal::FreeLogBlocks()) on the first transaction. And a log run that overlaps the block bitmap made the journal write its entries over bitmap blocks that the block cache holds, which panics when the volume is unmounted.

Now the block and group shifts are checked before they are used: a block is 1024 to 65536 bytes, as a B+tree node of 1024 bytes must fit in one, and a group has at most 65536 blocks, as a block_run's start has 16 bits. The volume size must fit in an off_t in bytes, a group must not have more bitmap blocks than it needs, and the log, root and index runs must lie on the volume, and log_start and log_end must not point past the end of the log (the journal takes them modulo the log size, and Volume::Initialize() stores the first block of the log in them). The log must start after the block bitmap, and the root and index directories after the log, as mkbfs lays them out and as the allocator reserves them; a zero run is accepted for both, as a volume made with "noindex" has no index directory, and Volume::Initialize() checks the super block before it creates the root directory. Volumes made by mkbfs (with and without indices) meet all of these.

Found by fuzzing BFS images with bfs_shell (built with AddressSanitizer and UBSan). Haiku has the same code.

## Update after review (2026-12-16)

The review was right: `log_start` and `log_end` may lie beyond the size of the log, as a new volume stores the number of the log's first block there. `ReplayLog()` takes them modulo the log size, but `Journal::FreeLogBlocks()` used them as they are. The second commit reduces both when the journal is created.

- Test: a volume with `log_start` 129 and `log_end` 4225 (log of 4096 blocks). Before: it mounts, and the first changes stop the system, on x86 gcc2 with the panic "no space in log after sync (0 for 2 blocks)!"; on x86_64 the test did not come back either, the message was not captured. Now, on both: it mounts, files can be written, all of them are there after mounting it again, and `checkfs` is clean.
- The case where the first block of the log has a higher number than the log has blocks was only checked by reading.
- The fixes of this review round for #1495, #1496, #1502, #1504, #1506, #1511 and #1512 in one build: `stress-ng` filerace, dir, rename, xattr (which ended at once), dentry and metamix on a 4 GB volume with 2 KiB blocks, two runs of up to 60 s each, `checkfs -c` after every run. x86 gcc2 VM: 12 of 12 checks without a complaint. x86_64 VM: 24 of 24 (the series twice, on main 3e9fde9135), and 40 further runs of filerace, also without a complaint.
- An earlier x86_64 series stopped giving output in or after its second filerace run, until a time limit of 25 minutes ended it. No debugger output was taken, so the cause is not known; it did not happen again in the runs above.
- Each of these PRs also builds alone without warnings (x86_64, bfs of main c95e3026c6).
- Hard resets under the same kind of load: afterwards there are files that cannot be opened, on the x86 gcc2 VM with unchanged BFS as well as with these fixes; on x86_64 only the fixes were tested, with the same result. That is a separate problem which this PR does not change. The earlier results below ("no lost or doubly used blocks" after hard resets) do not cover it.

## Update for growing volumes (2026-12-17)

Rebased on main 4015550761, which can grow a mounted volume (#965). `Volume::Grow()` stores the number of the log's first block in `log_start` and `log_end` when the block bitmap takes blocks from the log, so the positions are now also reduced in `Journal::LogResized()`. The check of the super block didn't need a change for grown volumes.

- `bfs_shell` (x86_64 Linux, AddressSanitizer and UBSan), a mounted volume with 1 KiB blocks grown from 4 GiB to 26.6 GiB, then 2400 files written. With main, `FreeLogBlocks()` returned more than the size of the log 7500 times, for example 3025 free blocks in a log of 1208. With this change: never. The files were right and `checkfs` was clean in both cases; too high a count matters if the system stops while log entries that are still needed are overwritten.
- `grow_test.sh` from #965 with 1, 2 and 4 KiB blocks, main with all 11 of my open BFS PRs merged: all files identical, growing and the refusals as expected.
- Running kernel, x86 gcc2 VM, main and main with these 11 PRs: a mounted volume grown from 1 GiB to 9 GiB, files written and compared, then `stress-ng` filerace, dir, rename and metamix: no failure, `checkfs` clean before and after mounting it again. The wrong count did not occur there with main either, so this run only shows that the change does no harm.

## Update after review (2026-12-22)

KevinAdams05 found that the log check refused intact volumes. `Volume::Initialize()` puts the log right after the block bitmap and lets it run on into the next allocation group, while `is_run_in_volume()` wanted every run to end in its group: with 1 KiB blocks, a volume of 480 to 512 GiB (and the 32 GiB below each further 512 GiB), and with 2 KiB blocks, one of 1,920 to 2,048 GiB, did not mount, and mkfs failed on it. Now only the log's start must lie in its group; its end is checked against the end of the volume, as before. The root and index runs still have to end in their group. `grow_super_block()` (from #965) moves only the log's start, within its group, and its `IsValid()` call goes through the same check, so it no longer refuses these volumes either. The fix is folded into the first commit; the second is unchanged.

Tested with sparse disks of 500 GiB (1 KiB blocks) and 2,000 GiB (2 KiB blocks) on both x86_64 (main 88374a7ef7 kernel, VM on SSD) and x86 gcc2 (built on the VM, VM on a spinning disk), each with main's bfs, this version, and the version before it; every bfs proven loaded by its md5. On both disks the log starts at block 64,001 of group 0 and runs 4,096 blocks into group 1.
- main: mkfs, mount, about 550 MiB (x86_64) or 230 MiB (x86 gcc2) written, remount, `checkfs -c`: clean, exit 0.
- the version before: the volumes do not mount ("invalid superblock!") and mkfs fails ("Initializing volume failed"), on both architectures.
- this version: the volumes main made mount; mkfs, write, remount, `checkfs -c` exit 0 on both disks and on a 4 GiB one. Damaged log fields written into the super block of the 500 GiB volume and refused: start in the last group past the volume's end, group = number of groups, group -1, start 0 (inside the bitmap), length 65,535 (over the root directory), `log_start` 2^31-1, `log_end` -5. A log length of 0 is not refused (neither before): the journal does not replay it and the volume is mounted read-only. After restoring the super block the volume mounts again with the same data and `checkfs -c` exit 0.
- No panics on either architecture.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, 80000 damaged images per final build); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** Haiku master and R5OS refuse an allocation group shift above 16; RenkuOS did not. air/OS and R5OS also check that the log and the root directory lie on the volume. This change was written without that code and checks more (the index directory, the order of bitmap, log and root).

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


