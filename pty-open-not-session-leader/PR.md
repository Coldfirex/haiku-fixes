# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: pty: let non-session-leaders open a follower; ENOSPC when no pty is free

Target: RenkuOS/Source `main`. 2 commit(s), 3 files changed, 173 insertions(+), 17 deletions(-).
Branch: Coldfirex/Source `pty-open-not-session-leader`. Part of the stress-ng batch.

### pty: let a process that is not a session leader open a pty follower

Opening a pty follower without O_NOCTTY failed with B_NOT_ALLOWED when
the caller was not a session leader. POSIX open() and the General
Terminal Interface only say that such an open does not make the terminal
the controlling terminal; the open itself succeeds. Linux opens the tty
and simply skips acquiring it (tty_open_proc_set_tty() only acts for a
session leader without a controlling tty, on a tty without a session);
FreeBSD never assigns a controlling tty on open at all (TIOCSCTTY does).

Now a process that is not a session leader, or opens a tty that already
belongs to a session, opens it without acquiring it. A session leader
opening a tty without a session still acquires it as before.

Found with stress-ng 0.21.04 "pty" ("open /dev/tt/p1 failed ...
Operation not allowed"). Adds pty_open_test, which checks the open with
and without O_NOCTTY, by a session leader and by another process, and
whether the tty became the controlling tty.


### pty: fail with ENOSPC, not ENOENT, when no pty is free

Opening /dev/ptmx while all 64 ptys were in use failed with ENOENT,
which says that /dev/ptmx does not exist. Fail with ENOSPC instead, as
Linux does (devpts_new_index() returns -ENOSPC when the pty limit is
reached); FreeBSD's posix_openpt() returns EAGAIN in that case.

Found with stress-ng 0.21.04 "pty", which opens ptys until it runs out
and expects ENOSPC, ENOMEM, EIO or EMFILE when it does. pty_open_test now
also opens ptys until none is left, expects ENOSPC, and checks that one
can be opened again after closing them.


## How this was tested

New `pty_open_test` (session leader or not, with and without O_NOCTTY). stress-ng `pty` now gets past open() (it still stops at tcflow(), a separate gap).

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

Pre-existing, not changed: opening a tty (or TIOCSCTTY) can give a session that already has a controlling tty a second one; that needs the team's controlling-tty pointer reference-counted first.

Assisted-by: Claude Opus 5.5
