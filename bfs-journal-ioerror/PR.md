Title: bfs: go read-only when the journal cannot write, instead of panicking
Branch: bfs-journal-ioerror (e9da945612, on #1656 and #1718, main 76688df9fd)

DRAFT. Not ready: waits for the 32-bit unplug run with the #1448 fix
(alan-be) and, if the user can, a physical USB pull on the laptop.

Depends on #1718 (which carries #1495, #1563 and #1717) and #1656; their
commits come first on the branch. This PR is the last five commits: 434
lines (+340 -94) in `src/add-ons/kernel/file_systems/bfs`. The size check
counts the whole stack until those are merged.

When BFS cannot write to its log (the disk fails, or is unplugged), it
panicked, mostly with "last transaction (2) still open!" or "no space in log
after sync". Worse, a failed log write was only reported: the superblock was
then updated to include the broken entry anyway, and a log write that
stopped partway was counted as complete. A crash after that replayed
garbage.

Now the transaction that could not be logged is kept open, so its blocks
never reach the disk, and the volume switches to read-only mode. The disk
keeps the state of the last transaction that was fully logged. New
transactions are refused, `fsync()` reports the error, and sync and unmount
still work.

- **Commit 1** keeps the failed transaction open, switches the volume to
  read-only, updates the superblock only after the log entry was fully
  written, and always unlocks the journal. Errors from ending or detaching
  a transaction in the block cache, which were ignored, are handled the
  same way.
- **Commit 2** fails the transaction when syncing earlier transactions frees
  no log space (their blocks cannot be written back), instead of the panic.
- **Commit 3** adds `Transaction::InitCheck()` and checks it wherever a
  transaction is started: after a failure the journal refuses new
  transactions, and the callers used them anyway (NULL dereference,
  "Transaction is not running!").
- **Commit 4** counts a log write that stops early as failed: the kernel's
  `writev_pos()` returns the bytes written, not an error, when a device
  fails in the middle of a request.
- **Commit 5** makes `fsync()` fail with `B_IO_ERROR` after the switch: it
  returned `B_OK` on any read-only volume before reaching the journal.

Why it is not smaller: the read-only switch has to cover every path that
starts or ends a transaction. Leaving one out keeps a panic or a crash in
place, or lets a change reach the disk that was never logged.

This is what the fix for #1448 (removing a USB disk while files are copied
to it) needs on the file system side.

## Found by / Other systems

- **Found by:** removing a USB disk while files were copied to it (#1448),
  then QEMU `blkdebug` write errors on chosen blocks of an NVMe test disk.
- **Other systems:** ext4 aborts its journal on a write error and, with
  `errors=remount-ro`, switches to read-only mode; `fsync()` then returns
  `EIO` (jbd2). POSIX requires `fsync()` to fail when the data cannot be made
  durable. Haiku master, air/OS and R5OS have the same BFS code as before
  this PR: the "backup plan" TODO in `_WriteTransactionToLog()`, the panic
  when a sync frees no log space, and a `writev_pos() < 0` check only.

## Revert plan

Revert the five commits together; commits 3 to 5 only make sense on top of
commit 1. The on-disk format does not change; a volume written with these
changes mounts and checks clean without them.

## How this was tested

On main 76688df9fd with #1718 and #1656, the kernel and `nvme_disk` built
from the same main, on x86_64 (VM on SSD) and x86 gcc2 (VM on a spinning
disk), and on a Dell XPS 15 9560 with a USB hard disk. The loaded files
were checked against the build before every step. (On x86 gcc2, `nvme_disk`
from main needs the build fix from Haiku f1a3959524 to compile with gcc 15;
that is separate from this PR.)
"Before" is the same stack without this PR.

- **Write errors** (QEMU `blkdebug` fails every write to the block bitmap and
  the root inode of a 256 MiB test volume on an emulated NVMe disk):

| | before | with this PR |
|---|---|---|
| A: copy, sync, then more files | panic "last transaction (2) still open!" | read-only; later writes fail, `fsync()` returns an I/O error, unmount works |
| B: create 3000 files, no sync | same panic; after the replay `checkfs` finds 3 leaked blocks | read-only after the log write next to the failing block; unmount works |

  Both architectures gave the same results. After a reboot without errors:
  replay works, all data synced before the failure is intact, and `checkfs`
  is clean in all cases with this PR.
- **Hard resets:** 12 VM resets in a row under stress-ng load (filerace,
  rename, dentry, metamix) on a 4 GiB volume, then `checkfs` and reading
  every directory entry, twice with this PR and once without: every replay
  worked, `checkfs` found no used block marked free and no block marked
  twice, 0 names unreadable, on both architectures (78 resets in all).
- **Unplug:** 6 rounds of removing an emulated USB disk (EHCI) during
  `cp -r`, together with the #1448 fix: no panic; cleanup worked in all 5
  rounds that checked it (x86_64).
- **stress-ng soak** (filerace, dir, rename, dentry, metamix, 2 runs of 1
  minute each): all completed, `checkfs` clean after each, on both VMs and
  on the laptop's USB disk (unmounted and checked after every run). The
  xattr stressor ends at once on RenkuOS, so it does not count.
- Both architectures build without warnings in
  `src/add-ons/kernel/file_systems/bfs`.

## Known limits

- After the switch, the changes made since the last logged transaction are
  lost, including ones whose calls had already returned success. They
  cannot be undone in memory, and writing them without the log could
  corrupt the volume.
- Files deleted before the failure and closed after it keep their space;
  `checkfs` finds it after the next mount.
- The block cache prints "could not write back N blocks: No error" for some
  failures (it reads `errno` instead of the returned error); separate,
  cosmetic.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
