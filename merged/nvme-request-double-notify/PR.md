# nvme_disk: fix two panics after a failed I/O request

When an NVMe drive returns errors or stops answering, nvme_disk can take the whole system down. Two bugs in how it reports failed requests, one commit each:

1. **A failed request is reported twice.** `do_io()` reports most failures itself, and the report may free the request. `nvme_disk_io()` then looked at the freed request and reported it again. On a failed write-back of cached file data this panics: `acquire_spinlock(): Failed to acquire spinlock ... (value: deadbeef)`. Now `do_io()` reports every request itself and returns nothing.
2. **A request that fails after its first part is not reported at all.** This is in the path for buffers the drive cannot use directly, which works in several parts. After the first good part the request already counted as successful, so a later failure was dropped and the caller's memory stayed locked. A program whose large unaligned raw read or write failed this way panicked the system when it exited: `ASSERT FAILED: !area->IsWired()`. Now the status is reset between parts, as the I/O scheduler and `IOCache` already do.

## Found by / Standard / Other systems

Found on a laptop (Dell XPS 15 9560, SK hynix PC300) whose drive stopped answering under load: after the failed controller reset, the first panic took the system down. Why the drive stops is not known, and this change does not address it. The second bug was found while reviewing the first.

A disk error should reach the program as an error and not stop the system. Haiku has the same code for both.

## Revert plan

Two independent commits (1036aeacb1, 95a38d6bd1) in one file, src/add-ons/kernel/drivers/disk/nvme/nvme_disk.cpp: `git revert` either or both. Nothing depends on them.

## How this was tested

On two VMs, x86_64 and x86_gcc2 (32-bit), with an emulated NVMe drive (QEMU) that returns an error for one chosen sector for writes and another for reads. Both variants run the same kernel, main 4641666a1f with #1361, and differ only in nvme_disk. Panic texts come from the serial log.

| test | without this change | with it |
|---|---|---|
| 896 MiB file through the file cache over the bad sector, sync, unmount | panic 4/4 on x86_64, 4/4 on 32-bit | system stays up, unmounts: 4/4 and 4/4 |
| 4 MiB unaligned raw reads and writes, error in the first or a later part | panic 3/3 and 3/3 | every call returns, 3/3 and 3/3 |
| the same file, drive without errors | OK | OK |

In an earlier x86_64 round, the file was also compared after a remount on the drive without errors: identical with and without this change.

32-bit note: the driver was built there with Haiku's f1a3959524 in both variants, because GCC 15 does not compile main's nvme_qpair.c for 32-bit. That fix is not part of this PR.

## Known limits

- Without #1361 (open), an unmount after such write errors can still panic, in `acquire_vnode()` ("node wasn't used!"). That is a separate bug, seen once with this change alone.
- In one early x86_64 round with the first commit alone (without #1361 and without the second commit), the VM went down with no serial output recorded, so the cause is not known. It did not happen again in the final rounds above, which included #1361.
- `write()` and `sync()` still return success when the later write-back fails, and a raw read or write that fails at its first block returns 0 bytes rather than an error. Both are as before.
- Not tested on a real failing drive.

Assisted-by: Claude Opus 5.5
