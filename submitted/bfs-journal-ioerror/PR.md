Follow-up to #1855: three journal failure cases that #1855 leaves open. Stacked on #1855 and #1718; the last five commits are this PR (3 files, +62 −13 in `src/add-ons/kernel/file_systems/bfs`). The size check counts the stack until those merge.

#1855 turns a failed log write into a read-only volume instead of the "last transaction still open" panic. With a disk that starts failing writes (QEMU `blkdebug`), three things still go wrong:

- **`fsync()` reports success after the failure.** The volume is read-only by then, and `bfs_fsync()` returns `B_OK` for read-only volumes before it gets to the journal, so a program is told its data is safe when the change will never reach the disk.
- **A log write that stops partway counts as written.** The kernel's `writev_pos()` returns the bytes written, not an error, when a device fails in the middle of a request; the journal only checked for a negative result. The superblock then covers an entry whose last blocks never reached the disk, and a replay copies stale log blocks over the file system.
- **"no space in log after sync" is still a panic.** When the log is full, the journal syncs earlier transactions to free space; if their blocks cannot be written back (the device is gone), the space stays in use and BFS panics. Seen while removing a USB disk during a copy (#1448): `rm -> bfs_unlink -> Journal::Unlock`.

Changes:

- **Commit 1** fails the journal (#1855's `_Fail()`) instead of the panic when a sync frees no log space.
- **Commit 2** adds `write_log_vecs()`, which compares the result of `writev_pos()` with the length of the entry, and fails the journal like any other log write error otherwise.
- **Commit 3** adds `Journal::Failed()` and makes `bfs_fsync()` return `B_IO_ERROR` for an open file once the journal failed. Volumes mounted read-only are not affected.
- **Commit 4** (review) also fails the `fsync()` whose own log write fails the journal: `_FlushLog()` returns `B_OK` once the journal failed (so that the volume can be unmounted), so `bfs_fsync()` checks `Failed()` again after the flush.
- **Commit 5** (review) drops the pending frees of the transaction that `_FlushLog()` aborts after a failure, as `_TransactionDone()` does, so `used_blocks` stays right.

Nothing changes while writes succeed.

## Found by / Other systems

- **Found by:** QEMU `blkdebug` write errors on the block bitmap and the root inode of an emulated NVMe test disk, and removing a USB disk during a copy (#1448).
- **Other systems:** POSIX requires `fsync()` to fail when the data cannot be made durable; Linux ext4 returns `EIO` from `fsync()` once its journal is aborted (jbd2). Haiku master (e3bcdcaf98, 2026-12-23) has the same `writev_pos() < 0` checks and the same panic when a sync frees no log space; its `bfs_fsync()` does not involve the journal at all (#1718 adds that here).

## Revert plan

Revert the five commits; they do not depend on each other beyond `Journal::Failed()` (commits 3 and 4) and `DiscardPendingFrees()` from #1718 (commit 5). The on-disk format does not change.

## How this was tested

Kernel and `bfs` built from main e9177c259c (committed 2026-12-23) with #1718 (r4) and #1855 ("before") and with this PR on top ("after"), x86_64 VM on SSD; the loaded files were checked against the build before every case. QEMU `blkdebug` fails every write to the block bitmap and the root inode of a 256 MiB test volume on an emulated NVMe disk; after each case the VM boots without errors, the volume is replayed and checked.

| | before (#1718 + #1855) | after (+ this PR) |
|---|---|---|
| A: copy, sync, more files, then `fsync()` | no panic, read-only; **`fsync()` returns success** | no panic, read-only; `fsync()` returns an I/O error |
| A: after the replay | data intact, `checkfs` clean | data intact, `checkfs` clean |
| B: 3000 creates, no sync | no panic, read-only | no panic; "could not write log area: I/O error!" (the partial log write is caught), read-only |
| B: after the replay | 1805 files, `checkfs`: **1 block could be freed** | 906 files, `checkfs` clean |

32-bit (x86_gcc2h, VM on a spinning disk), same build steps, after only: A: no panic, read-only, `fsync()` returns an I/O error, data intact, `checkfs` clean. B: the partial log write is caught, 906 files after the replay, `checkfs` clean.

Real hardware (laptop, USB hard disk, Seagate Backup Plus Slim 2 TB, kernel and `bfs` of the after build installed on nightly hrev60072+3596 built 2026-12-22, loaded files checked): 10 rounds of a stress soak on the USB disk (directory-entry churn, directories, racing file writes, mixed metadata, renames; 2 rounds each), `checkfs` exit 0 and nothing to fix after every round; 10 rounds each of filling a volume with FIFOs and with attributes, `checkfs` exit 0 every time; no panic, assert or bfs error in the syslog. This only shows that nothing changes while writes succeed; the failure cases need the emulated disk.

**Review fixes (commits 4 and 5)**, built the same way on top of #1718 r5 (its unmount fix) and #1855, "before" = commits 1-3, "after" = all five, on x86_64 (VM on SSD) and x86_gcc2h (VM on a spinning disk). Case C: `blkdebug` fails the writes to the next four log blocks, then a program writes a 300 KB file and calls `fsync()` twice right away, before the idle flush, so that the first `fsync()` writes the log itself:

| | before (commits 1-3) | after (all five) |
|---|---|---|
| C: first `fsync()` | **returns success** | returns an I/O error |
| C: second `fsync()` | I/O error | I/O error |
| C: after the replay | file not there, `checkfs` clean | file not there, `checkfs` clean |

The same on both architectures. Case A again with all five commits: as above (`fsync()` fails, data intact, `checkfs` clean), on both. The real-hardware run above is of commits 1-3; commits 4 and 5 only change what happens after a failed log write, which needs the emulated disk.

The `bfs_shell` journal error test cannot judge #1855's design: the fs_shell block cache calls `panic()` for any failed block write-back (its `FATAL()`), which the kernel block cache only logs.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

