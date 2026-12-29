Draft: the FAT tests are still running. Still to do: those results on both architectures, a check on real hardware, and the final review.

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

**A kernel panic came up in these tests, and its cause is not known yet.** The VMs panicked five times in long series of large fills, with a read lock released too often: twice without this change and three times with it. 70 more fills on a kernel with this change and extra checks, and 40 on hrev60072+4281, did not bring it back. Because of these panics, some cases are not measured yet: large attributes, Ctrl-C with `O_NOCACHE`, and all of `O_NOCACHE` with this change on x86_gcc2h.

The runs used an older main as the base. Since then, one line was wrapped, a comment was reworded, and a check in the FAT code that cannot fail became an assertion.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
