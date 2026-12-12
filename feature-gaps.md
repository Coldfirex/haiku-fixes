# RenkuOS feature gaps found by stress-ng (to come back to after the stress-ng batch)

Recorded 2026-12-07 at the user's request. Not bugs: missing POSIX features. Details and evidence: stress-ng-batch.md,
section "Not RenkuOS bugs / feature gaps".

| Gap | stress-ng test | Standard | Other OSes | Where it would go |
|---|---|---|---|---|
| RLIMIT_FSIZE: no file-size limit, so no SIGXFSZ / EFBIG | sigxfsz | POSIX.1-2017 setrlimit(), write() | Linux, FreeBSD, macOS | common_setrlimit() (thread.cpp); per-team limit inherited by fork/exec; checked in write/pwrite/writev and extending ftruncate |
| RLIMIT_AS: no address-space limit (setrlimit EINVAL) | rlimit | POSIX.1-2017 setrlimit() | Linux, FreeBSD (RLIMIT_VMEM) | VMAddressSpace reservations |
| RLIMIT_MEMLOCK: no locked-memory limit, so any process can mlock() all RAM (VM 108 hangs at "low resource pages: critical" under stress-ng --mlock/--mlockmany, with and without the mlock-private-cow fix, 2026-12-12) | mlock, mlockmany | POSIX.1-2017 setrlimit() (RLIMIT_MEMLOCK is an XSI/BSD extension; mlock() EAGAIN/ENOMEM) | Linux (64 KiB default for unprivileged), FreeBSD, macOS | common_setrlimit() (thread.cpp); count wired/no-swap pages per team in user_set_memory_swappable() |
| tcflow() / TCXONC and IXON output flow control on ttys | pty | POSIX.1-2017 tcflow(), termios IXON | Linux n_tty_ioctl, FreeBSD tty | tty.cpp: output-stop state, START/STOP chars |
| Optional: SIGSEGV instead of SIGILL for a #GP from a memory access (non-canonical address) | sigsegv (x86_64) | either is POSIX-consistent | Linux sends SIGSEGV SI_KERNEL | arch_int.cpp x86_unexpected_exception |

Also to revisit (see the stress-ng upgrade plan): stressors stress-ng itself skips on RenkuOS (timer, timerfd, clock) and
the upstream __HAIKU__ exclusions, once stress-ng is updated to the latest release.

## Follow-ups from the stress-ng batch review (2026-12-08)
- tcdrain() on a serial port does not wait for queued output / transmitter empty (TODO in tty.cpp TCSBRK; TTYOSYNC
  result ambiguous; pty service funcs return false for every op). Test needs a serial port on a VM.
- tcsendbreak() on a pty fails (TTYSETBREAK unhandled); Linux returns 0 when a driver has no break support.
- open() of a tty / TIOCSCTTY can give a session a second controlling tty; POSIX/Linux only when it has none. Needs
  the team's controlling-tty pointer reference-counted or cleared on close first.
- mlock() of a file mapping returns EINVAL (Linux/FreeBSD allow it).
- user_set_memory_swappable() returns without unlock_memory_etc() if AddressSpaceReadLocker::SetTo fails
  (practically unreachable for the current team).
