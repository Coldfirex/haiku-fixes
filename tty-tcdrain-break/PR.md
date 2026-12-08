# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: tty: fix tcdrain(), tcsendbreak() and tcflush()

Target: RenkuOS/Source `main`. 2 commit(s), 3 files changed, 179 insertions(+), 14 deletions(-).
Branch: Coldfirex/Source `tty-tcdrain-break`. Part of the stress-ng batch.
Depends on the pty-open-not-session-leader PR: stacked on it (both add a test to the same tty test Jamfile), so until that is merged this PR also shows its 2 commits.

### tty: make tcdrain() not set a break, and tcsendbreak() send one

libroot implements tcdrain() as TCSBRK with a non-zero argument and
tcsendbreak() as TCSBRK with zero (the BeOS convention, documented in
termios.c). The tty module instead used the argument as the new break
state: tcdrain() turned the break on (and left it on, on a serial port)
and failed with B_ERROR on a pty, which has no break; tcsendbreak() only
turned the break off and never sent one.

Now TCSBRK with a non-zero argument returns at once. On a pty that is all
tcdrain() needs: written data is handed to the other side as it is
written, and Linux's pty driver has nothing to wait for either. On a
serial port tcdrain() should also wait until the driver has taken the
queued output (it reads it in its interrupt handler) and its transmitter
is empty; that is left as a TODO, as TTYOSYNC's result cannot tell "not
empty" from "not supported". It is no regression: tcdrain() did not
wait before either. TCSBRK with zero holds the line in break state for
0.25 s, the duration POSIX suggests and Linux uses, and fails, as
before, if the driver has no break.

Also correct the default VSTART and VSTOP characters, which were
swapped: VSTART is ^Q and VSTOP ^S. ssh passes these to the remote
side's terminal, where "stty -a" showed "start = ^S; stop = ^Q".

Found with stress-ng 0.21.04 "pty" ("tcdrain on follower pty failed").
Adds tty_termios_test, which checks tcdrain() on both sides of a pty,
that the pair still works afterwards, and the VSTART/VSTOP defaults.


### tty: make tcflush() succeed on a pty, and reject invalid selectors

tcflush() (TCFLSH) emptied the queues it was asked to, then also asked
the driver to flush its own buffers, and failed when the driver did not
handle that (TTYFLUSH). The pty driver has no buffers of its own and
handles no service requests, so tcflush() always failed on a pty, even
though the queues had been flushed. Let the driver's flush be optional.

Also reject a queue selector other than TCIFLUSH, TCOFLUSH or TCIOFLUSH
with EINVAL, as POSIX requires (it used to fail with B_ERROR on a pty,
or flush nothing and succeed on other ttys). Linux and FreeBSD fail with
EINVAL as well.

Found with stress-ng 0.21.04 "pty" ("tcflush TCIFLUSH on follower pty
failed"). tty_termios_test now checks that tcflush(TCIFLUSH) discards
queued input, that tcflush(TCOFLUSH) discards output the other side has
not read, that an invalid selector fails with EINVAL, and that the pty
still works afterwards.


## How this was tested

New `tty_termios_test`: tcdrain() on both sides of a pty, the pair still works afterwards, VSTART/VSTOP defaults; tcflush() selectors.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

tcdrain() on a serial port still does not wait for queued output or the transmitter (TODO in the code; TTYOSYNC's result cannot tell "not empty" from "not supported"). No regression: it did not wait before either. tcsendbreak() on a pty still fails (pre-existing).

Assisted-by: Claude Opus 5.5
