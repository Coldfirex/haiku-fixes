
The seven commits are on `main` e9177c259c (they merge cleanly with current `main`); #1495, #1563 and #1717, which this was stacked on, are merged.

**Size:** 1,372 hand-reviewable lines (+1248 -124): commit 1 +23 -1, commit 2 +80 -15, commit 3 +795 -30 (about half comments), commit 4 +228 -90, commit 5 +12 -5, commit 6 +48 -1, commit 7 +104 -52. That is over the 1,000 lines of REVIEW.md section 2. It cannot be split safely: commit 1 without commit 3 makes the early reuse of freed blocks much more likely (see the revert plan), and commits 4 to 7 are review and test fixes for commits 1 and 3. It has the `oversize-approved` label; I am glad to walk through any part.

After a crash, BFS replays its log and goes back to the state of the last log entry. Two things made that state lose data that had been written and synced:

1. `fsync()` did not write the log. The file size, its block allocations and new directory entries stayed in the journal's current transaction for up to 2 seconds or longer, so a crash right after `fsync()` returned lost them (0 of 200 fsynced appends and 0 of 200 fsynced new files survived a reset).
2. Freed blocks could be used again at once, while the change that freed them was not in the log yet. File data is written in place, not through the log, so after the replay the old owner of those blocks was back, now with another file's data in it. Old, synced files silently had foreign contents, and directory entries pointed at blocks without a valid inode.

Making `fsync()` write the log (commit 1) makes the second problem much more likely, as the log is written far more often, so the two go together.

- **Commit 1** writes the log in `bfs_fsync()`.
- **Commit 2** skips that log write for nodes that are not open: the VFS also calls `fsync()` from `free_vnode()` for every unused vnode, and after every `unlink()` for the directory, which made deleting many files about 30 times slower.
- **Commit 3** keeps freed blocks in a pending list until the log entry that frees them is written. Blocks allocated since the last log write are freed at once, as no state on disk owns them. Freed blocks that may still have an old copy in a log entry that can be replayed are not used for file data until that entry is retired. When the disk is otherwise full, the pending frees are applied for metadata, and `bfs_write()` writes the log and tries again; `truncate()`, attributes and symbolic links write the log first when the delayed space could matter.
- **Commit 4** has the fixes from 12akakor's review: the journal retires log entries (and flushes the drive) in its log flusher thread, no longer in the block cache's notifier, which could deadlock with a sync on the host volume of a mounted image file; a failed log write now undoes all pending frees of the batch, and `KeepAppliedFrees()` moves both list positions; `fsync()` marks data as flushed only after a flush succeeded, counts writes when they finish, and `FlushLog()` reports a flush only when the log write ended with one (a transaction without changed blocks does not).
- **Commit 5** has the fixes from 12akakor's second review: `BlockAllocator::Uninitialize()` no longer keeps the allocator lock (unmount could hang with the log flusher, which needs that lock since commit 4); when the freed blocks need a second log entry and its write fails, the runs not applied yet stay pending; and the `HasRoomFor()` comment is back above its function.
- **Commit 6** fixes `checkfs` with pending frees: when `checkfs` wrote its block bitmap back, blocks freed but not yet applied went to disk as free, while the pending list still applied them later. A file written in between could get those blocks, and the next check reported them as "not allocated" (1536 blocks in the test below). `checkfs` now marks the runs that are still pending as used in its bitmap before writing it back.
- **Commit 7** fixes KevinAdams05's review point: `ftruncate()` and `truncate()` (and the rest of `write_stat`), attribute writes and long symbolic links returned ENOSPC on a full volume while the space was only waiting in pending frees. They now write the log once and retry, as `write()` already did.

Commit 3 is about 830 lines (half of them comments) and cannot be split further without making things worse: deferring the frees alone spreads new files over the disk and fills it with pending frees (worse than before in our tests), and the busy blocks are needed for the replay to stay correct.

## Found by / Other systems

- **Found by:** crash tests for Haiku ticket #15585 (hard resets under stress-ng load, then `checkfs` and reading every file back); the lost fsync data in a durability test that reports each fsync to another machine before the reset.
- **Other systems:** ext4 and XFS make `fsync()` durable by committing the journal (jbd2 commit, log force), as POSIX requires for the metadata needed to read the data back. ext4 keeps freed blocks out of use until the transaction that freed them has committed (`ext4_mb_free_metadata()` puts them on a list per transaction, `ext4_process_freed_data()` releases them after the commit; fs/ext4/mballoc.c). Haiku master has the same BFS code as before this PR. air/OS writes the log in `fsync()` too (d7d74d7f1b), but not for `fdatasync()`, and has no deferred frees; in our crash tests, writing the log from `fsync()` without the other fixes corrupted volumes. R5OS has neither change.

## Revert plan

Revert the seven commits together, newest first: commit 1 without commit 3 makes the early reuse of freed blocks much more likely. The on-disk format does not change; a volume written with these changes mounts and checks clean without them.

## How this was tested

**Earlier revisions** (the first three commits, before the review fixes): on main 76688df9fd with #1495, #1563 and #1717, the kernel built from the same main, on x86_64 (VM on SSD, and a Dell XPS 15 9560 with a USB hard disk) and x86 gcc2 (VM on a spinning disk). The loaded kernel and BFS add-on were checked against the build before every step.

- **Hard resets:** 12 VM resets in a row under stress-ng load (filerace, rename, dentry, metamix) on a 4 GiB volume that was never repaired in between, then `checkfs` and reading every directory entry:

| names that could not be read | before (main f64d4b9480) | with this PR |
|---|---|---|
| x86_64 | 1910 of 13291 | 0 of 9399; again 0 of 8726 (final code) |
| x86 gcc2 | 941 of 10070 | 0 of 15548; again 0 of 9768 (final code) |

  `checkfs` found no used block marked free and no block marked twice in any round. Blocks that "could be freed" after the resets belong to files deleted while still open, as before this PR.
- **Old files with foreign data after a reset:** 500 synced 4 MiB files on a nearly full volume (150 MiB free), replaced one after the other while new data is written, reset after 2, 3, 4 and 6 seconds, then every old file is read back. With this PR: 0 files with foreign data in all 8 runs (x86_64 and x86 gcc2). Before: up to 377 of 500 files held another file's data.
- **Power cuts under an append + truncate load** (4 writers append to files and truncate them, then the VM is powered off with no shutdown; a fresh volume every 5 cuts; `checkfs` before anything is read back): on main with #1495, #1657 and #1772 but without this change, 2 of 31 series left a corrupt volume (a freed block of a truncated file came back as its indirect block array, then `Volume::Panic` on read). The older stock build 3365 without any of these PRs showed no corruption in 16 series (80 cuts); at 2 in 31 that can be chance, so these runs do not show whether stock has the same window. With this change, 120 cuts in 24 series (80 cuts on Proxmox/QEMU, 40 on VirtualBox) left no metadata damage: `checkfs` exit 0 in 120 of 120, 0 panics. This means "not reproduced", not proof: the change shrinks the window but does not wait for a data page write that is still queued behind the log write. Cuts can still leave zero runs or old disk contents in file data; that is the separate, known stale-data issue and is not changed here.
- **Nearly full disk** (5 MiB free, 240 s of deleting 1 MiB and then writing data, truncating, 200 KiB attributes and 400 character symbolic links): no false "no space", no wrong contents, `checkfs` clean, on both architectures. Without the handling for `truncate()`, attributes and symbolic links this ended in the panic "transaction aborted, inode ... still around".
- **Growing a mounted volume** (`BFS_IOCTL_RESIZE` into new allocation groups, then writing and deleting there), 1, 2 and 4 KiB blocks: `checkfs -c` clean mounted and after a remount, on both architectures. Without the per-group tables growing, nearly all added space stayed marked as used on disk.
- **stress-ng soak** (filerace, dir, rename, xattr, dentry, metamix, 2 runs of 1 minute each): all completed, `checkfs` clean after each, on both architectures. On x86_64 the final code ran with #1511, #1532 and #1657 added: without them the soak hit the `checkfs` panic #1511 fixes and the page-quota deadlock #1657 fixes, both also on main.
- **Speed with normal free space** (fresh volume each run, alternating with main):

| seconds (mean of 2) | create 20000 files | delete them | write 1 GiB | copy a header tree | remove it |
|---|---|---|---|---|---|
| laptop, USB hard disk: main / this PR | 14.2 / 15.0 | 6.2 / 6.8 | 14.8 / 14.9 | 11.2 / 12.1 | 6.3 / 5.0 |
| VM, SSD: main / this PR | 5.9 / 5.8 | 1.3 / 1.3 | 5.2 / 4.9 | 1.8 / 2.1 | 0.4 / 0.3 |

  Creating and deleting many files costs about 5 to 10 % on the USB disk, about the cost of the drive cache flush in #1717 alone; writing large files is unchanged. A loop of 1 MiB writes, truncates, attributes and symbolic links did 9 % more steps on the laptop and 4 % fewer on the VM. The laptop runs used the code before the last fix (freeing the busy tables of groups without busy blocks), which only changes memory use.
- Both architectures build without warnings in `src/add-ons/kernel/file_systems/bfs`.

**This revision (r7, commits 6 and 7 on top of r5):** kernel and BFS add-on built from `main` e9177c259c plus the seven commits, installed on nightly hrev60072+3596 (built 2026-12-22). The md5 of the loaded kernel and BFS add-on was checked after every reboot, and the function sizes in the BFS add-on showed the new code was built in.

- `checkfs` repair with pending frees (commit 6): remove files, run `checkfs` repair, write a 3 MiB file, sync, check again. In `bfs_shell`, r5 reported 1536 blocks "not allocated" and commit 6 none. In the kernel, the same steps on a 64 MiB image on /boot (2 KiB blocks, 300 small files, a stray bitmap bit): x86_64 VM r5 5 of 5 rounds with 1536 blocks not allocated, commit 6 0 of 7; x86_gcc2h VM r5 5 of 5, commit 6 0 of 7; laptop (USB hard disk) commit 6 0 of 7.
- Laptop with commit 6: stress-ng soak 10 of 10 rounds with all `checkfs` counters 0, the nearly-full FIFO and attribute rounds 10 of 10 each, the unmount loop 60 of 60, no errors in the syslog.
- Full volume with ftruncate (commit 7): a test program with 4 files, each with a writer (64 KiB writes, fsync every 8), a thread that ftruncates to random sizes up to 16 MiB, one that writes and removes attributes up to 256 KiB and one that makes symbolic links with 999-character targets; 2 runs of 55 s on a 600 MiB image. x86_64 (VirtualBox): `main` 0 ENOSPC; commit 6 alone: ftruncate ENOSPC 2 and 7 times; commit 7: 0 and 0. x86_gcc2h (VM on a spinning disk): 0 ENOSPC with commit 6 alone as well as with commit 7 (that slower disk did not hit the race, so there this only shows that commit 7 passes), and with commit 7 the `checkfs` steps above again 0 of 7 rounds with blocks not allocated. The attribute and symlink threads hit no ENOSPC even without commit 7, so those two retries are not shown by a failing case.

**r5 (commit 5 on top of r4):** kernel and BFS add-on built from `main` e9177c259c plus the five commits, installed on nightly hrev60072+3596 (built 2026-12-22); x86_64 in VirtualBox (the loop) and in a Proxmox/QEMU VM on SSD (the hook), x86_gcc2h in a Proxmox/QEMU VM on a spinning disk. The md5 of the loaded kernel and BFS add-on was checked after every reboot.

- Unmount right after a change, as asked in the review: a loop that mounts a 64 MiB image, runs `checkfs`, writes a new file and removes the previous one, creates a directory of 60 entries, waits 1.6 to 4.5 s (in 0.1 s steps, around the ~2 s idle flush) and unmounts. With commit 5: 120 of 120 unmounts on x86_64, and again 60 of 60 with a test-only 500 ms delay in every log write; on x86_gcc2h the same counts with an earlier version of the loop (without the directory). `checkfs` clean before every mount, no hang.
- That loop did not hang without commit 5 either (40 of 40 with the delay, on each architecture): `fs_unmount()` syncs the volume first, and the sync takes the journal lock, so it waits for a log write already running. The hang needs a new transaction after that sync, written by the flusher while `Uninitialize()` takes the lock, for example one from `put_vnode()` trimming a directory's preallocated blocks. A test-only hook (not part of this PR) makes that happen every time: on a volume named "unm", `Volume::Unmount()` makes one change, wakes the flusher and waits 100 ms before `Uninitialize()`, with the 500 ms delay right before `AssignBusyRuns()`. Without commit 5 the first unmount hangs (unmount and the "bfs log flusher" thread both waiting), on x86_64 and on x86_gcc2h; with commit 5, 30 of 30 unmounts, `checkfs` clean, on both. With the hook on `main` (no PR), x86_64: 10 of 10, `checkfs` clean.
- The second-entry change is not tested on its own: it needs the write of a second log entry to fail.
- Real hardware: laptop (Dell XPS 15 9560, x86_64), stock nightly hrev60072+3596 (built 2026-12-22) with the kernel and BFS add-on of this PR installed, loaded md5 checked after the reboot. r4 (2026-12-23) and r5 (2026-12-24), the same steps each time: a stress-ng soak on a USB hard disk (Seagate Backup Plus Slim 2 TB, fresh whole-disk BFS; filerace, dir, rename, dentry, metamix, 2 runs of 60 s each; unmount, mount and `checkfs -c` after every run): 10 of 10 runs, `checkfs` exit 0 and nothing to fix after every run; 10 rounds each of filling a volume with FIFOs and with attributes until ENOSPC: `checkfs` exit 0 in all 20. r5 also: the unmount loop above, 60 of 60 unmounts, `checkfs` clean, no hang. No panic, assert or BFS error line in the syslog in either run.
- **Real power cuts on the laptop** (2026-12-24, as asked in the review): 5 cuts with the user at the machine. Each time the USB disk cable was pulled while 4 writers appended to and truncated files on it (the same load as the VM power cuts), then the power button was held until the laptop was off; after 10 s the disk was plugged back in and the laptop powered on. Build: the head of #1962 (0c7ab50c94: these five commits plus #1855 and #1962, on `main` e9177c259c) installed on stock nightly hrev60072+3596 (built 2026-12-22), so the NVMe boot volume ran it too; the loaded md5s were checked after every boot. After every cut: `checkfs -c` of the boot volume exit 0, 0 not allocated, 0 already set (its 4,881,482 blocks that could be freed are leaked space from earlier crashes: the same number before the first cut and after the last); the USB volume mounts, `checkfs -c` exits 0 with nothing to fix, and the four files hold only their own bytes (no zeros, no old contents). No panic. The boot volume replayed its log after two of the cuts. Twice the syslog also shows the USB log write failing as the cable came out ("the volume is now read-only", from #1855), without a panic. Five cuts show only that nothing went wrong in five cuts, not that it cannot. The 120 VM cuts above are on r3.

**r4 (the first four commits on `main` e9177c259c):**

- Builds: x86_64 kernel and BFS add-on built from `main` e9177c259c plus this PR, installed on stock nightly hrev60072+3365 (built 2026-12-19) as a repackaged `haiku` package; x86_gcc2h the same on hrev60072+3596 (built 2026-12-22). No warnings in `src/add-ons/kernel/file_systems/bfs`; the md5 of the loaded kernel and BFS add-on was checked after every reboot.
- fsync durability in `bfs_shell` (a crash snapshot right after `fsync()` returns, then replay and read back): `main` lost all three fsynced files in 3 of 3 runs; with this PR all three were intact and `checkfs` clean in 3 of 3.
- Nearly full volume, 20 rounds each of filling an 8 MiB volume with FIFOs and with attributes and symbolic links until ENOSPC: `checkfs` exit 0 in 40 of 40 rounds on x86_64 and in 40 of 40 on x86_gcc2h, no panics. The same on the previous revision on real hardware (the laptop above, USB disk): 40 of 40.
- Mounted image file under load (item 1 of the review): a BFS image on /boot under 10 minutes of stress-ng, with files deleted on /boot at the same time. Before commit 4: /boot writes stopped within 4 to 12 s, in the block notifier -> image `_TransactionWritten()` -> `fsync()` of the image file -> /boot journal lock chain the review described. With commit 4 that chain is gone. A different stall remained in 4 of 6 runs, `iterative_io_finished_hook()` -> `put_vnode()` -> `bfs_remove_vnode()` -> /boot journal lock, and stock 3365 stalls the same way in 5 of 5, so it is not from this PR; `main` now has 1081d933c2 (do not free a vnode in the I/O notifier) for that chain.
- The 120 VM power cuts above are on the previous revision (r3, the same code before this rebase onto newer `main`); the 5 laptop power cuts are on this revision (in the #1962 build).

An automated review of the old head (d0a68b64f7) flagged `fsync()` skipping the drive flush when the log had no changed blocks, and the data flag being lost on a failed flush; commit 4 fixes both (the third point, a half-grown table after a failed `realloc()` in `_GroupsAdded()`, is not a bug: every access is bounded by `fNumBusyGroups`, which only grows once both tables have).

## Known limits

- `fsync()` does not wait for pages that the page writer is writing at that moment (`vm_page_write_modified_page_range()` skips busy pages). That is already in `main`, but it limits what durable means here.
- If writing the log itself fails (I/O error, no memory), the frees of that batch stay unapplied until the next `checkfs`.
- With many `fsync()` calls this is slower than `main`: in the ftruncate test above, r6 and r7 made about half as many calls as `main` in the same time (10 to 11 thousand against 21 to 22 thousand), as every `fsync()` now writes the log. That is the cost of a durable `fsync()` (commit 1), not of commits 6 and 7.
- On a nearly full disk this is slower than before, as it has to write the log to get space back (on x86_64 about 22 % fewer steps in the test above, measured on an earlier version).
- Files deleted while still open leak their blocks after a crash, as before; that is a separate bug.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)



