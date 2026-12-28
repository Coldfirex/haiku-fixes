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

- If the device of a volume is gone and there are unwritten changes, the first unmount fails with an error and the next one works.
- Any `sync` that failed before uses up this one error. The unmount after it then reports success, even if it is not forced, although the last changes are lost. Only the syslog says so, with a line for each failure.

The better solution is to return every error here, and to let `fs_unmount()` continue after a failed sync if the unmount is forced. That changes the VFS for all file systems and touches the same code as #1916, so it is left for a separate change after that one.

This change does not touch how the log is replayed.

Haiku has the same code. air/OS and R5OS already flush the log in `Sync()` instead of calling `Uninit()`.

The cost is one write of the journal super block for a sync that emptied the log, which `Uninit()` did before as well.

## Revert plan

Revert the commit. The format on disk does not change.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. **This is a draft:** it was only tested in VMs so far, on file system images. The hardware run (including a USB disk that is pulled while mounted) and the stress run are still open.

"Unfixed" is the unchanged system hrev60072+4281. "Fixed" is `main` at 7be645aa65 with only this change. Both were run on x86_64 and x86_gcc2h, and the checksums of the loaded files were compared with the build before the tests. The images are three ext4 volumes of 64 MB with 1 KiB blocks and a 4 MB journal, with and without `flex_bg` and `metadata_csum`.

| Test | Unfixed | Fixed |
|---|---|---|
| 1, 20 or 183 files created after a sync, then unmounted and mounted again; two syncs with changes in between; idle syncs must not write to the image | panic at the first unmount, on both systems | 27 of 27 checks right on both |
| Writing to the image starts to fail while there are unwritten changes, then sync and unmount (two of the images) | panic at the first unmount on x86_gcc2h; not run on x86_64 | 31 of 31 checks right on both (x86_64: see below) |
| `e2fsck -fn` after 20 files created after a sync | not reached | clean, all three images on both |

On x86_64, the second test did not run with only this change, but with a build that also has four other ext2 fixes (free counts after a failed transaction, uninitialized block groups, #2341 and #2342). It still has to be repeated there with this change alone.

In the second test, the syslog line about lost changes was there in all six rounds on each system, so the new code for a failed unmount did run.

Not tested yet: volumes without a journal, and an external journal device.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
