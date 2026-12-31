## Summary

`fat_test.sh` and `extents_test.sh` format `/dev/disk/ata/1/master/raw` without asking, whatever disk that is on the machine. They can also print `PASSED` when nothing was tested.

- **Device:** it is now a required argument. The scripts refuse to run without one, and if the disk or one of its partitions is mounted.
- **Result:** they now stop if formatting or mounting fails, and if `fsx` or `fstorture` reports an error. Before, only unmounting and the file system check counted.
- **FAT, formatting:** `mkfs` asks before it formats, so the script now passes `-q`.
- **FAT, `fsx`:** it is now started from `/bin`. The copy on the FAT volume could never be started ("Permission denied"), as the FAT driver doesn't make a file with such a short name executable.

## Revert plan

Revert commit 47053a0440. Nothing else depends on it.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with an empty 4 GB disk. For the old scripts, only the device name was changed. The results were the same on both architectures:

| Case | Before | With this change |
|---|---|---|
| No argument, or a device that doesn't exist | formats the fixed disk (from the code, not run) | usage, exit status 1 |
| The boot disk, its partition, or the same with another spelling of the path | not possible | refused, exit status 1 |
| Formatting fails (stub) | not tested | stops, exit status 1 |
| FAT, real `fsx` and `fstorture` | `PASSED`, but none of the 24 `fsx` runs could start | `PASSED`, with all `fsx` runs completed |
| ext2, one `fsx` always fails (stub) | `PASSED` | "fsx fail", exit status 1 |
| ext2, `fsx` always succeeds (stub), real `fstorture` | not tested | `PASSED` |
| ext2, real `fsx` | "e2fsck fail" | "e2fsck fail" |

## Known limits

- **ext2 still fails with the real `fsx`,** before and with this change: `e2fsck` finds wrong block counts (`i_blocks`) afterwards. That is a problem of the file system or of its test, not of these changes, and was not looked into here.
- **`mkfs.ext3` from the current HaikuPorts package doesn't start,** as the installed `libuuid` lacks the symbol version it needs. For these tests, the `libuuid` of `util_linux` was used. Without it, the script now stops with "mkfs.ext3 fail".
- The block size in `fat_test.sh` is still only printed, as before.
- Not tested: a whole disk with several partitions, arm64, and riscv64.
- #2450 adds a test to `fat_test.sh`. Both merge without conflicts.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
