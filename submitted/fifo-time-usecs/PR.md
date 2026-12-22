kernel/fs: give FIFOs and pipes the real time

Every FIFO and every anonymous pipe reported a modification and status change time of about half an hour after the epoch. `ls -l` lists a FIFO made with `mkfifo` with a 1969 or 1970 date (depending on the time zone), while its birth time and access time are right.

The FIFO layer's `Inode` constructor read the time with `real_time_clock()`, which returns seconds, and split it as if it were microseconds (`/ 1000000` and `% 1000000`). Today that gives 1797.97 s after the epoch. `fifo_read_stat()` reports it as `st_mtim` and `st_ctim` for every FIFO, whatever file system it is on, and for `pipe()`. Linux and the BSDs give a new pipe or FIFO the current time.

Use `real_time_clock_usecs()`, as the conversion below it expects. This is the only place the FIFO layer sets a time.

Haiku has the same code.

Not changed here: a named FIFO reports the time its FIFO vnode was loaded, not the time the file system stored (after a reboot, the time of the first access), and writes don't update the modification time, which POSIX expects. Fixing that means updating the time from the write path, which holds the FIFO's change lock only for reading. I left it for a separate change.

## Revert plan

Revert the commit. It changes one line in `src/system/kernel/fs/fifo.cpp`; nothing depends on it, and nothing is stored on disk. FIFOs and pipes then report the 1970 times again.

## How this was tested

In every run, `kernel md5` printed by the test script after the reboot matched the test kernel. The test makes a FIFO with `mkfifo` on the boot volume and stats it twice, two seconds apart; it stats a pipe (`echo x | stat -`); and it runs `ls -l`. Then it runs stress-ng 0.21.04 `--fifo 2 --pipe 2 -t 60`.

- Laptop (Dell XPS 15 9560, real hardware), nightly build 3365 (built 2026-12-19) with only the kernel replaced: stock shows 1969-12-31 for the FIFO and the pipe; with this change, the FIFO's mtime and ctime match its birth time, the pipe shows the current time, and `ls -l` shows today's date.
- x86_64 VM, same build and kernel: same results.
- x86 gcc2 VM (32-bit), nightly build 3092 (x86_gcc2h, built 2026-12-17) with only the kernel replaced (built with gcc2, no warnings): same results.

stress-ng `fifo`/`pipe`: 9 runs on stock and 10 with this change, on the three machines. Two runs with the change were odd: on the laptop, one fifo instance failed in the first run (its log was lost), and on the x86_64 VM one run ended after 1 s instead of 60 s, with all instances passing. On the VMs the clock differed by several hours between boots, which may explain the short run. The other 8 runs with the change, including repeats on the same boots, ran the full time and passed. Neither stressor stats the FIFO or reads its times, so I don't think the change is involved, but I couldn't explain the laptop failure.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
