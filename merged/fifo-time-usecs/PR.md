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

stress-ng `fifo`/`pipe` on the laptop, run as the first thing after a fresh boot (the case where a failure showed up): 12 boots with this change, 10 on stock. With this change, one fifo instance failed in 2 of the 12; on stock, 0 of 10. I don't have the output of either failing run (my scripts lost it), and in the last 10 boots with this change it didn't happen at all. Neither stressor stats the FIFO or reads its times, so I don't see how this change could cause it, but with these numbers I can't rule it out either. If a reviewer can reproduce it, I'd like to see the output. Separately, a few runs ended after 1 s instead of 60 s with every instance passing (2 of 12 with this change, 1 of 10 on stock, and one on the x86_64 VM), so that one is not caused by this change. The x86 gcc2 VM ran 4 runs on each kernel, all full length and passing.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
