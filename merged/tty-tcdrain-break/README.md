# tty: make tcdrain() not set a break, and tcsendbreak() send one

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## tty: make tcdrain() not set a break, and tcsendbreak() send one

libroot implements tcdrain() as TCSBRK with a non-zero argument and
tcsendbreak() as TCSBRK with zero (the BeOS convention, documented in
termios.c). The tty module instead used the argument as the new break
state: tcdrain() turned the break on (and left it on, on a serial port)
and failed with B_ERROR on a pty, which has no break; tcsendbreak() only
turned the break off and never sent one.

Now TCSBRK with a non-zero argument returns at once: written data is
handed on to the driver, or to the other side of a pty, as it is
written, so there is nothing queued in the module to wait for. On a pty
that is all tcdrain() needs, as on Linux, whose pty driver has nothing
in its buffer to wait for either. (A serial driver's TTYOSYNC could tell
whether its transmitter is empty, but its result cannot tell "not empty"
from "not supported", so it is not used here.) TCSBRK with zero holds
the line in break state for 0.25 s, the duration POSIX suggests and
Linux uses, and fails, as before, if the driver has no break.

Also correct the default VSTART and VSTOP characters, which were
swapped: VSTART is ^Q and VSTOP ^S. ssh passes these to the remote
side's terminal, where "stty -a" showed "start = ^S; stop = ^Q".

Found with stress-ng 0.21.04 "pty" ("tcdrain on follower pty failed").
Adds tty_termios_test, which checks tcdrain() on both sides of a pty,
that the pair still works afterwards, and the VSTART/VSTOP defaults.



## tty: make tcflush() succeed on a pty, and reject invalid selectors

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


