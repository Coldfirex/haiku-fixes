If files on an ext4 volume are changed after a `sync` and the volume is then unmounted, those changes can be lost, or the kernel panics while unmounting.

## What is wrong

`Volume::Sync()` calls `Journal::Uninit()`, which writes everything but also marks the log as not started. The log is only started again when the next transaction is written to it, and small transactions are collected first. Until then, another sync or the unmount sees a log that is not started, returns right away and writes nothing. `block_cache_delete()` then finds a transaction that is still open:

```
PANIC: block_cache::FreeBlock(): 1, original 0xffffffffaec08c00, parent 0xffffffffaec0a000
```

One file created after a `sync`, followed by an unmount, is enough. `Sync()` also changed the state of the log without holding its lock.

## What changes

- `Sync()` only flushes the log and the blocks, and leaves the log started. If no transaction is left in the log then, the log is marked as clean on disk, unless it already is. Further syncs without changes write nothing.
- For volumes without a journal, `Uninit()` did nothing, so a sync did not write the block cache. Now it does.
- If a transaction cannot be written to the log, `_FlushLog()` returns the error instead of calling `panic()`.
- If this happens while unmounting, the transaction is aborted, so that `block_cache_delete()` does not panic. The changes in it are lost, and the syslog says so.

`Sync()` can now return an error where it was hidden before, and `fs_unmount()` stops if the sync fails, even for a forced unmount. So only the first failure in a row is returned. Two effects of this:

- If writing to the device fails and there are unwritten changes, the first unmount fails with an error and the next one works. This is different for a USB disk that is pulled: the system then tries to unmount the volume itself, once. If that attempt gets the error, the volume stays mounted, and every later unmount fails with "General system error". The unchanged system gets into the same state (see the tests).
- Any `sync` that failed before uses up this one error. The unmount after it then reports success, even if it is not forced, although the last changes are lost. Only the syslog says so, with a line for each failure. If the block cache is just writing the blocks when the disk is pulled, the sync skips them and does not see their error, so it succeeds; then only the block cache logs the failed writes ("could not write back").

The better solution is to return every error here, and to let `fs_unmount()` continue after a failed sync if the unmount is forced. In a test build with that change, 10 of 14 volumes of a pulled USB disk were unmounted and none got into this state; in the other 4 rounds `unmount` did not return, which also happens without that change. That changes the VFS for all file systems and touches the same code as #1916, so it is left for a separate change after that one.

This change does not touch how the log is replayed. By reading, a log written by this driver is currently not replayed at the next mount (a separate bug, also on `main`), so changes that are only in the log are lost.

Haiku has the same code. air/OS and R5OS already flush the log in `Sync()` instead of calling `Uninit()`.

The cost is one write of the journal super block for a sync that emptied the log, which `Uninit()` did before as well.

## Revert plan

Revert the commit. The format on disk does not change.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested on file system images and an emulated USB disk, in VMs, and on a laptop, there also with a real USB stick that was pulled while mounted.

"Unfixed" is the unchanged system hrev60072+4281. "Fixed" is `main` at 7be645aa65 with only this change. Both were run on x86_64 and x86_gcc2h, and the checksums of the loaded files were compared with the build before the tests. Unless noted, the images are three ext4 volumes of 64 MB with 1 KiB blocks and a 4 MB journal, with and without `flex_bg` and `metadata_csum`.

| Test | Unfixed | Fixed |
|---|---|---|
| 1, 20 or 183 files created after a sync, then unmounted and mounted again; two syncs with changes in between; idle syncs must not write to the image | panic at the first unmount, on both systems | 27 of 27 checks right on both |
| Writing to the image starts to fail while there are unwritten changes, then sync and unmount (two of the images) | panic at the first unmount on x86_gcc2h; not run on x86_64 | 31 of 31 checks right on both |
| Volumes without a journal (1 KiB and 4 KiB blocks): 1, 20 or 183 files created after a sync, then unmounted and mounted again; idle syncs must not write to the image | not run | 18 of 18 checks right on both |
| `e2fsck -fn` after 20 files created after a sync | not reached | clean, all three images on both |

`e2fsck -fn` is also clean for the two images without a journal (checked on x86_64).

In the second test, the syslog line about lost changes was there in all six rounds on each system, so the new code for a failed unmount did run.

Run on real hardware (laptop, x86_64): the first test was repeated, all 27 checks were right, and `e2fsck -fn` was clean on the three images. The second test was repeated, too: all 31 checks were right. Stress run there: `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on an ext4 and an ext3 volume of 1 GiB: all 14 runs and all 42 checks of the volume passed, without a panic, and `e2fsck -fn` found no errors on either volume. The build was `main` (7be645aa65) with this change, the other open ext2 changes and fixes that are not submitted yet, so this change was not tested alone there. The checksums of the loaded files were compared with the build before the run. The volumes were image files on the laptop's internal drive.

USB disk pulled while mounted: an emulated USB disk (QEMU) with one of two ext4 images was removed from the running VM, then plugged in again. There were seven rounds on each of the two systems: nothing to write; 120 new files, then an unmount; 120 new files, then a sync and an unmount; a forced unmount after the pull with 120 new files. The last three were done with and without `flex_bg`.

| Result of the 14 rounds | Unfixed | Fixed |
|---|---|---|
| Kernel panic | 8 | 0 |
| Volume could not be unmounted any more | 4 | 9 |
| `unmount` did not return within 90 seconds | 2 | 2 |
| Unmounted | 0 | 3 |
| `e2fsck -fn` of the disk afterwards | errors in 4 of 4 | clean in 12 of 12 |

The disk was only checked and plugged in again in rounds without a panic or a hanging `unmount`. In all of those, the files written and synced before the disk was pulled were intact. The 120 new files had not been synced before the disk was pulled, and were lost with both builds.

More volumes stay mounted with this change because the unfixed system panicked in most of those rounds. The `unmount` that did not return was the round with nothing to write, on both systems and with both builds. Its cause is not known yet.

Real USB stick (USB 3) pulled by hand on the laptop, one round each, with the same two images and test script. The build was `main` (7be645aa65) with this change, #2396, #2401 and #2402; the checksums of the loaded files were compared with the build before. The unfixed system was not run there. The new files were made 0.1 seconds apart, without a sync, and the stick was pulled after that. Where the system unmounted the volume itself, the `sync` and `unmount` of the test had nothing left to do.

| Round | Volume after the pull | New files on the stick |
|---|---|---|
| `flex_bg`, 120 new files, then an unmount | unmounted by the system | 0 of 120 |
| `flex_bg`, 120 new files, then a sync and an unmount | unmounted by the system | 0 of 120 |
| `flex_bg`, nothing to write | unmounted by the system | - |
| no `flex_bg`, 120 new files, then an unmount | could not be unmounted any more | 120 of 120 |
| no `flex_bg`, 120 new files, then a sync and an unmount | could not be unmounted any more | 120 of 120 |

There was no panic, and no `unmount` hung. In all five rounds, the stick could be mounted again after plugging it in, the files written and synced before the stick was pulled were intact, and `e2fsck -fn` exited with 0, both before and after that mount. In the four rounds with new files, `e2fsck` also said that the journal still had data before that mount, as the disk was pulled before the log could be marked as clean. The two volumes that stayed mounted are the known limit described above. In the rounds that lost the new files, the block cache logged the failed writes.

Not tested: an external journal device.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
