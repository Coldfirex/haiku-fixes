Follow-up to #1959 (merged), from 12akakor's review there: `checkfs` reported a repaired block bitmap when the repair could not be written. Two commits, 3 files, +37 −3 in `src/add-ons/kernel/file_systems/bfs/` (commit 1 +9 −2 in `CheckVisitor.cpp`; commit 2, from 12akakor's review here, +28 −1). Related: #1979 (merged since) changed the message `checkfs` prints for an incomplete check, in other files (`BFSAddOn.cpp`, `command_checkfs.cpp`); this branch merges cleanly with current `main` (bac79fed01), and the two together are not tested. This PR does not need #1855 to build or merge; it was tested with #1855 because on `main` a failed log write panics before `checkfs` can report anything.

`CheckVisitor::WriteBackCheckBitmap()` writes the repaired bitmap in transactions and ignored the result of `transaction.Done()`. When the log write fails there (a failing disk; with #1855 the volume then becomes read-only), the bitmap is not repaired, but `checkfs` still exits 0 as if it were. `_RemoveInvalidNode()` ignored the result the same way, so a directory entry to an inode that cannot be opened counted as removed although it stayed on disk.

- `WriteBackCheckBitmap()` now returns the error of `transaction.Done()`. #1959 stores it as the status of the bitmap pass, so `checkfs` fails with it ("Repairing failed: I/O error").
- `_RemoveInvalidNode()` now returns it as well. For an entry to an inode that cannot be opened, #1959 then counts the check as incomplete and leaves the bitmap alone: the entry still refers to that inode, whose blocks are not known.

- Commit 2: when `checkfs` could not rename an entry whose name does not match its inode, or could not remove an entry of the wrong type, it stored the error in `Control().status`, where `VisitInode()` (or the next node) overwrote it, so `checkfs` still reported success. `CheckVisitor` now keeps the first such error and the check returns it when it ends, unless writing the bitmap or an incomplete check already gave an error. The inode stays where it is and is still visited, so the bitmap repair goes on as before.

Nothing changes while the log can be written.

## Known limits

- `transaction.Done()` only reports an error when it actually writes the log. Below the journal's batch limit (`fMaxTransactionSize`), `Journal::_TransactionDone()` only adds the transaction to the current batch and returns `B_OK`. So a small bitmap repair, the last batches of a large one, and most single removals or renames can still fail after `checkfs` has reported success: the log write happens later, and the volume then goes read-only (with #1855). A follow-up could write the log at the end of the repair and use that result; on `main`, `Journal::_FlushLog()` replaces a log write error with the result of the drive cache flush, so that needs fixing first. Not part of this PR.

## Found by / Other systems

- **Found by:** 12akakor in the review of #1959.
- **Other systems:** Haiku master (`CheckVisitor.cpp`, last changed in 4f350f6a64, 2026-12-16) has the same unchecked `transaction.Done()` calls.

## Revert plan

Revert the two commits (commit 2 first); nothing else depends on them, and the on-disk format does not change.

## How this was tested

Kernel and `bfs` built from main 8b52506f3f (committed 2026-12-24) with #1959 (merged since) and #1855 ("before"; #1855 makes a failed log write leave the volume read-only instead of panicking) and with this commit on top ("after"), installed on nightly hrev60072+3596 (built 2026-12-22); the loaded files were checked against the build after every reboot, and the two `bfs` builds differ in the size of `WriteBackCheckBitmap()`.

QEMU `blkdebug` fails writes to the next four log blocks of a 20 GiB BFS volume with 1 KiB blocks on an emulated NVMe disk. Its 2560 bitmap blocks make the repair large enough to be written to the log at once. Before the error boot, 1 KiB of the bitmap that covers unused blocks is set to 0xff, so `checkfs -c` counts 8192 blocks that could be freed. Then `checkfs` (with repair) runs on the mounted volume, and after a plain reboot `checkfs -c` again:

| | before | after |
|---|---|---|
| syslog during `checkfs` | "writing the log failed (I/O error), the volume is now read-only" | the same, and "could not write bitmap: I/O error" |
| `checkfs` | **exit 0**, "8192 blocks could be freed" | exit 1, "Repairing failed: I/O error" |
| after the reboot, `checkfs -c` | exit 0, still 8192 blocks could be freed: not repaired | the same |
| file written before | intact | intact |

The same on x86_gcc2h (VM on a spinning disk) and on x86_64 (VM on an SSD), both Proxmox/QEMU.

Success path (the log can be written), "after" build only: the same volume and extra bits, `checkfs` with repair exits 0 and frees the 8192 blocks, a write afterwards works, and after a reboot the data is intact and `checkfs -c` exits 0 with 0 blocks that could be freed; on x86_64 and on x86_gcc2h. On real hardware (laptop, Dell XPS 15 9560, Seagate Backup Plus Slim 2 TB USB disk; the same "after" kernel and `bfs` installed on nightly hrev60072+3596, loaded files checked): the same repair test with 2 KiB blocks, 2 rounds, exit 0 and a clean recheck; then 10 rounds of a stress soak on the USB disk (directory-entry churn, directories, racing file writes, mixed metadata, renames), `checkfs` exit 0 with nothing to fix after every round, no panic, assert or bfs error in the syslog.

Rebased onto main cf3514884f after #1959 merged (the commit is unchanged). Main has gained #1933 (block cache), #1852 and #1834 since the base above, so the failure and success paths were run once more on x86_64 with "before" = cf3514884f + #1855 and "after" = this branch + #1855: the same results as in the table and above (syslog lines from the serial log), both `bfs` builds without warnings.

The `_RemoveInvalidNode()` change is not tested on its own: it needs an inode that cannot be opened and a failing log write at the same time.

Commit 2, in `bfs_shell` built from `main` cf3514884f with this PR (x86_64 in VirtualBox, and on the x86_gcc2h VM). A file's name in its inode is changed by one byte, so its directory entry no longer matches, and `checkfs` runs with repair and then with `-c`. Test-only changes in every build: `checkfs` prints its final status, as `bfs_shell` does not show a command's result; in the "fault" builds the rename is forced to fail with an I/O error.

| | `checkfs` (repair) | `checkfs -c` afterwards |
|---|---|---|
| commit 1 only, rename forced to fail | "names don't match", status **No error** | still "names don't match" |
| with commit 2, rename forced to fail | "names don't match", status **I/O error** | still "names don't match" |
| with commit 2, no fault | renamed, No error | clean, No error |

The same on both architectures. The BFS sources build without warnings in `bfs_shell` on both architectures and as the x86_gcc2 kernel add-on. The wrong-type removal is not tested this way (it needs a crafted entry of the wrong type); it goes through the same code as the rename.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

