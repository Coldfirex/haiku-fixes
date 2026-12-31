## What

Since #1772, Ctrl-C no longer ends a program that is growing a large file with `ftruncate()`. The program only stops once all the zeros are written: 27 to 30 s for 8 GiB on an x86_64 VM, instead of less than half a second before. This makes it end at once again.

- **file_cache:** before each chunk of a zero fill, check for a signal that will end the program, and stop with `B_INTERRUPTED`. The file systems already undo the growth in that case.
- **fat:** add a lock per file that keeps other size changes out until a growing file is filled, or shrunk back.

## Why

#1772 lets only a kill end the wait for the modified page quota, and after one second the fill goes on without waiting. That was needed, because a program with a timer could not grow a file otherwise. But SIGINT and SIGTERM are not kill signals while they are pending, so the fill does not see them. `kill -9` is only noticed when the fill waits for the quota again, so a fill that never waits does not see it at all.

Fills that never wait for the quota have the same problem without #1772: files opened with `O_NOCACHE`, and large BFS attributes.

A caught signal still does not end the fill. Neither does a signal that a debugger may still drop. The last chunk is always finished, so a small fill cannot fail because of this.

The FAT part is needed because more fills now end half way. FAT shrinks the file back then, since the new clusters still hold old disk contents. If another program had appended to the file meanwhile, FAT left it alone, and the old contents stayed readable. BFS already has such a lock.

A write to a FAT file that another program is growing now waits until that growth is finished, as on BFS. No signal ends that wait, not even `kill -9`.

## Revert plan

Revert both commits. They change no setting, on-disk format or public API, so there is nothing to clean up. The FAT commit can stay if only the file cache commit is reverted. After a revert, Ctrl-C again has no effect on a large `ftruncate()` until the fill is done.

## How this was tested

The test grows a file to 8 GiB on BFS while another program writes, and sends the signal after 3 s. It then checks the size and that everything readable is zero. Time from the signal to the end of the program:

| | x86_64, without | x86_64, with | x86_gcc2h, without | x86_gcc2h, with |
|---|---|---|---|---|
| Ctrl-C | 27.10 to 29.73 s | 0.09 to 0.26 s | 10.06 to 11.53 s | 0.24 to 0.43 s |
| Ctrl-C, with a caught 500 us timer | 34.97 and 38.15 s | 0.08 and 0.23 s | 7.95 and 12.16 s | 0.20 and 0.30 s |
| SIGTERM | 34.09 s | 0.35 s | 11.14 s | 1.14 s |
| `kill -9` | 0.09 and 0.09 s | 0.06 and 0.07 s | 0.24 and 0.28 s | 0.18 and 0.24 s |

So `kill -9` already worked in a normal fill. It gains with `O_NOCACHE`: there, on x86_64, it took 79 to 86 s on hrev60072+4281. With this change and extra checks in the kernel, it took 0.02 to 0.07 s, and once 7.74 s; the cause of that one is not known.

Whole fills without a signal, and with only the caught timer, still finish with the right size and contents. The full output and the test programs are in [haiku-fixes](https://github.com/Coldfirex/haiku-fixes/tree/main/file-cache-fill-fatal-signal/evidence).

On FAT (x86_64, a file growing to 3.5 GB), Ctrl-C ended the program after 0.33 and 0.62 s, or 0.46 s with the caught timer, and `kill -9` after 0.07 s. Other programs used the file during the fill:

| | without the FAT lock | with |
|---|---|---|
| Ctrl-C while another program appends 4 KiB, 3 runs | file keeps the new size, with 641 to 1076 MB of old disk contents | only the 4 KiB are left, 3 of 3 |
| Another program writes 4 KiB into the new part | overwritten with zeros | kept |
| Growing and appending at random, then a kill, 40 rounds | 1 round with old disk contents | 0 |
| 200000 appends of 100 bytes, 3 runs | 0.46 to 0.76 s | 0.44 to 0.46 s |

The comparison build had an earlier version of the file cache commit. `checkfs` found no errors on the BFS volume that holds the FAT image; it can't check FAT itself.

[On x86_gcc2h](https://github.com/Coldfirex/haiku-fixes/blob/main/file-cache-fill-fatal-signal/evidence/fat-x86_gcc2h-with.txt), with this change on an older main, all of these FAT cases passed as well: Ctrl-C ended the program after 0.38 and 0.49 s, or 0.86 s with the caught timer, and `kill -9` after 0.24 s. Only the 4 KiB were left in 3 of 3 runs, the write into the new part was kept, and 0 of 40 random rounds had old disk contents. 200000 appends took 0.84 to 0.86 s. I didn't run the build without the FAT lock there.

[With `O_NOCACHE` on x86_gcc2h](https://github.com/Coldfirex/haiku-fixes/blob/main/file-cache-fill-fatal-signal/evidence/nocache-x86_gcc2h-with.txt), growing to 8 GiB with this change on an older main, Ctrl-C and `kill -9` each took 0.02 s in two runs each, and Ctrl-C with the caught timer 0.02 s. The whole fill took 27.12 s, or 33.34 s with the timer. `checkfs` found no errors. It counted 1060486 blocks as allocated but unused; the disk of this VM had 1060454 of them in the run without the change too.

On BFS, a SIGINT that a debugger dropped did not end the fill, and the file was complete.

**Real hardware:** Dell XPS 15 9560 (8 CPUs, 32 GB, NVMe, x86_64), with this change and #2427 on current main ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/file-cache-fill-fatal-signal/evidence/x86_64-laptop-with.txt)).

- BFS, growing to 100 GiB: Ctrl-C ended the program after 0.26 to 1.72 s, or 0.34 and 0.70 s with the caught timer, SIGTERM after 0.50 s, and `kill -9` after 0.38 s.
- BFS with `O_NOCACHE`, growing to 32 GiB: Ctrl-C and `kill -9` each took 0.02 s, two runs each.
- FAT, growing to 3.5 GB: Ctrl-C took 0.52 and 0.64 s. The cases with a second program gave the same results as in the table, with 0 of 40 random rounds bad.
- [10 minutes of stress-ng](https://github.com/Coldfirex/haiku-fixes/blob/main/file-cache-fill-fatal-signal/evidence/x86_64-laptop-stress-ng.txt) (hdd, iomix, io, vm) passed. Nothing panicked, and `checkfs` found no errors on the BFS volume.

**A kernel panic came up in these tests, and its cause is not known yet.** The VMs panicked five times in long series of large fills, with a read lock released too often: twice without this change and three times with it. 70 more fills on a kernel with this change and extra checks, and 40 on hrev60072+4281, did not bring it back. The fills on the laptop didn't panic either. A separate BFS bug gives the same message when a large attribute is written; #2458 fixes it. It may or may not be behind these five: they came in fills of plain files, but another program that writes a new attribute while memory is short could trigger it as well. I haven't confirmed that.

**Large BFS attributes:** the test writes only the last byte of a 4000 MiB attribute while another program writes to the disk. BFS then fills everything before that byte with zeros, and the signal comes after 0.2 or 0.7 s. It then reads the whole attribute back. Both builds are hrev60072+4859 with #2458, because the kernel can panic in this test without it. Time from the signal to the end of the program, on VMs:

| | x86_64, without | x86_64, with | x86_gcc2h, without | x86_gcc2h, with |
|---|---|---|---|---|
| Ctrl-C | 20.92 to 70.82 s | 0.05 to 2.56 s | 92.50 to 122.94 s | 0.05 to 1.21 s, once 7.41 s |
| Ctrl-C, with a caught 500 us timer | 55.50 s | 0.28 s | 34.66 s | 0.16 and 0.28 s |
| SIGTERM | 63.88 s | 0.13 s | 27.29 s | 0.22 and 0.24 s |
| `kill -9` | 72.16 and 76.24 s | 0.26 and 0.61 s | 27.77 and 77.70 s | 0.14 to 0.29 s |

Without this change, the attribute always had its full size afterwards, so no signal stopped the fill. With it, a new attribute was gone, and one that had 100000 bytes before still had them, with the right contents. The cause of the 7.41 s is not known. Whole fills still finish, with and without the caught timer. Six programs that write, check and remove attributes for 300 s with normal and 300 s with low memory found no bad data in 4274 files on x86_64 and 7442 on x86_gcc2h. Nothing panicked, and `checkfs` found no errors.

On these VMs the OOM killer sometimes ended `sshd` or `screen_blanker` during the large attribute tests, without this change too. Two x86_gcc2h runs were cut off by that, and their missing cases were run again.

**Retest of the current version (2026-12-31):** the branch was rebased, and two error paths that free a new node now also destroy its new lock. Nothing else changed. On both VMs, hrev60072+4859 with this change ran on a FAT32 image of 600 MB. The build also had #2625, because without it a separate `fsync()` deadlock, which main has too, stops this test within seconds. On x86_64 it also had #2056, because a separate deadlock with low memory stopped an earlier run.

| | x86_64 | x86_gcc2h |
|---|---|---|
| 6 programs write, resize, truncate and `fsync()` the same 4 files for 10 minutes and are killed at random | 295 kills, no old disk contents | 601 kills, no old disk contents |
| Longest time until a killed program was gone | 15 s | 5 s |
| 6 programs create, read back and remove files, 5 minutes with normal and 20 with low memory (2 MB free at the lowest) | no errors | no errors |
| All files checked at the end, and again after mounting again | 2798, all right | 2621, all right |
| `fsck.fat -n` on the image | no errors | no errors |

Nothing panicked. The programs and the output are in [haiku-fixes](https://github.com/Coldfirex/haiku-fixes/tree/main/file-cache-fill-fatal-signal/evidence).

Except for the laptop, the attribute tests and this retest, the runs used an older main as the base. Since then, one line was wrapped, a comment was reworded, and a check in the FAT code that cannot fail became an assertion.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
