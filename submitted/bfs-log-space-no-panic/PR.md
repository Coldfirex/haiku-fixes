When the BFS log is full and earlier changes cannot be written to their final place, for example because a USB stick was pulled, the kernel panics with "no space in log after sync". With this change the volume becomes read-only instead. For a pulled stick, #2401 is needed too: without it, the kernel can still panic in `block_cache_discard()` (see the table below).

**Draft: this waits for #1855**, because it uses `_Fail()` from there. #2401 should be merged before this or together with it. The branch is based on #1855's current head (81aeb14752), so until that one is merged, the diff here also shows #1855's two commits. Only the last commit is this PR (1 file, +9 −3). It was split off from #1962, as @KevinAdams05 asked there.

## What is wrong

When the log has no room for a transaction, `_WriteLogEntry()` calls `cache_sync_transaction()` to write back the blocks of earlier transactions, which frees their log space. If the space stays in use, BFS panics. There are two known causes:

- The blocks cannot be written, because the disk failed or is gone.
- The disk works, but the block cache never reports a transaction as written, because its block count is wrong. #2401 corrects these counts.

## What changes

`_WriteLogEntry()` fails the journal with #1855's `_Fail()`, as it does after other log write errors. The volume becomes read-only. All changes since the last log write are lost, also those of calls that already succeeded.

The message is still written to the syslog, now with the result of the sync. "No error" there means that the disk was not the cause.

Nothing changes while the sync frees enough space.

## Found by

Removing a USB disk while files were copied to it (#1448): `rm -> bfs_unlink -> Journal::Unlock`.

## Revert plan

Revert the last commit. The format on the disk does not change.

## How this was tested

Change class: high-risk path (file system, journal). It needs two approvals and a run on real hardware.

Tested on 2026-12-30 on x86_64 and x86_gcc2h VMs, on `main` (fdd082bfba9) with #1855. The checksums of the loaded kernel and `bfs` were compared with the build before each run. A run counts only if "no space in log after sync" was reached. The run on real hardware is at the end of this section.

| | #1855 only | with this change | with this change and #2401 |
|---|---|---|---|
| USB disk (QEMU) that fails the writes to one block, `fsync()`ed files until the log is full | panic, 2 of 2 on each system | read-only, no panic, 2 of 2 on each system; all synced files right after the next mount | the same, 1 of 1 on each system |
| Working disk, the log fills up because of the wrong counts | panic on both systems | read-only, no panic on both systems, older files right | the log does not fill up: 48 of 48 checks of a stress run right on each system |

For the second row, a test change makes BFS split its transactions much more often than normal, to reach the case quickly.

**USB disk pulled during `cp -r`** (QEMU, the disk is removed after 5 to 27 s of repeated copying and deleting; `cp` was running at that moment in 15 of the 20 and 19 of the 24 pulls; `main` 710fed69985 with #1855 and #1916 in both builds; x86_64 and x86_gcc2h together):

| | without this change (20 pulls) | with this change and #2401 (24 pulls) |
|---|---|---|
| panic "no space in log after sync" | 8 | 0 |
| rounds in which the log-full message was seen without a panic | – | 3 |
| the unmount or the copy never returned | 1 | 5 |
| the volume stayed mounted, `unmount -f` reported "busy" four times | 1 | 4 |

Every disk that was plugged in again could be mounted and written to, its synced files were right, and `checkfs` exited with 0 (14 disks without the change, 24 with it).

**The last two rows very probably come from the old USB disk driver of the test system, not from this change.** These runs replaced only the kernel and `bfs`; `usb_disk` was still the one of the installed hrev60072+4281 (built 2026-12-25). When the disk is gone, that driver refuses I/O requests without finishing them, so the page writer waits for them forever and the unmount waits for the page writer. (Stack traces of a repeat of these runs show this in 14 of 15 such rounds; the 15th was a stalled ssh login, see below.) `main` has the fix since becb01cb01e. Checked on 2026-12-30 with a test kernel that lists page writes that never end (this change, #2401, #1855 and #1916 in all builds):

| | old `usb_disk` (x86_64, 14 rounds) | `usb_disk` of `main` (x86_64 and x86_gcc2h, 28 rounds) |
|---|---|---|
| rounds in which the driver refused requests | 3 | 5 |
| of these, the page writer never ended | 3 | 0 |
| panics | 0 | 0 |
| rounds in which the log-full message was seen without a panic | 4 | 12 |

In the three hanging rounds, the requests that never ended were exactly the refused ones. With the driver of `main`, no round had a hanging unmount, and all 28 disks could be used after they were plugged in again (synced files right, `checkfs` exited with 0). In 1 of the 14 and 3 of the 28 rounds the test's ssh login after the pull got no answer for 150 s; the volume was already unmounted then and no page writer was waiting. Why the login stalls is not known.

**Real hardware** (laptop, x86_64, 2026-12-30; BFS image files on its internal drive, no USB disk; `main` 710fed69985, the loaded kernel, `bfs` and `usb_disk` compared with the build before each run; both builds have the test change that makes BFS split its transactions more often):

| Build | Test | Result |
|---|---|---|
| #1855, this change and #2543 | 20 short rounds in which the log fills up because of the wrong counts | "no space in log after sync" and read-only in 20 of 20, no panic; after the next mount and log replay the older files were right and `checkfs` exited with 0 in all 20, with only blocks that could be freed |
| #1855, #1916, this change and #2401 | stress-ng (filerace, dir, rename, dentry, metamix) with a small and a large log, 16 runs of 50 s | 48 of 48 checks right, no panic, the log did not fill up |

A build without this change was not run on the laptop; the panic was shown on the VMs only.

**What this does not solve:** on x86_gcc2h, the second case was repeated in 40 short rounds. The log failed in all of the 38 rounds that finished, and the volume became read-only each time. After the next mount and log replay, the older files were right in all 38, but in 26 of them `checkfs` found an inode that it could not open. The log had contents in it that belong to a later transaction; that is a separate bug, also on `main`, and #2543 is about it. With a trial version of that fix added, `checkfs` found no such inode in 40 of 40 rounds (only blocks that could be freed, in 38 of them).

Round 39 without that fix panicked in `cache_detach_sub_transaction()` (`ASSERT(block->original_data != NULL)`). #2401 is about this ASSERT, too; it was not in this build.

Earlier test: @KevinAdams05 tested commit 6aa15ce099e from #1962, which differs from this one only in the text of the message and a comment, by pulling a USB stick during `cp -r` in QEMU (x86_64, `main` 76ed459aa5c with #1855 and #1916, eight boots per image with up to five pulls each):

| Added to #1855 and #1916 | Boots that panicked |
|---|---|
| nothing | 7 of 8 |
| only this change | 8 of 8, all in `block_cache_discard()` |
| only #2401 | 3 of 8, all "no space in log after sync" |
| both | 0 of 8 |

The images with #2401 also had #2458, #2508 and #2226. The numbers are from [the comment on #1962](https://github.com/RenkuOS/Source/pull/1962).

🤖 Generated with [Claude Code](https://claude.com/claude-code)

