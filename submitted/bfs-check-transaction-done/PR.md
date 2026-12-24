Follow-up to #1959 (merged), from 12akakor's review there: `checkfs` reported a repaired block bitmap when the repair could not be written. One commit, 1 file, +9 −2 in `src/add-ons/kernel/file_systems/bfs/CheckVisitor.cpp`. Related: #1979 (nvmm-audit) changes the message `checkfs` prints for an incomplete check, in other files (`BFSAddOn.cpp`, `command_checkfs.cpp`); it merges cleanly with this one, and the two together are not tested. This PR does not need #1855 to build or merge; it was tested with #1855 because on `main` a failed log write panics before `checkfs` can report anything.

`CheckVisitor::WriteBackCheckBitmap()` writes the repaired bitmap in transactions and ignored the result of `transaction.Done()`. When the log write fails there (a failing disk; with #1855 the volume then becomes read-only), the bitmap is not repaired, but `checkfs` still exits 0 as if it were. `_RemoveInvalidNode()` ignored the result the same way, so a directory entry to an inode that cannot be opened counted as removed although it stayed on disk.

- `WriteBackCheckBitmap()` now returns the error of `transaction.Done()`. #1959 stores it as the status of the bitmap pass, so `checkfs` fails with it ("Repairing failed: I/O error").
- `_RemoveInvalidNode()` now returns it as well. For an entry to an inode that cannot be opened, #1959 then counts the check as incomplete and leaves the bitmap alone: the entry still refers to that inode, whose blocks are not known.

Nothing changes while the log can be written.

## Found by / Other systems

- **Found by:** 12akakor in the review of #1959.
- **Other systems:** Haiku master (`CheckVisitor.cpp`, last changed in 4f350f6a64, 2026-12-16) has the same unchecked `transaction.Done()` calls.

## Revert plan

Revert the commit; nothing else depends on it, and the on-disk format does not change.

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

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
