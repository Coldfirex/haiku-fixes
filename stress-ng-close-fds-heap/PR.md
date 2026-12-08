# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: stress-close: allocate the fds array instead of using the stack

Target: ColinIanKing/stress-ng `master` (a1730eb8b). 1 commit, stress-close.c only.
Branch: Coldfirex/stress-ng `close-fds-heap` (fork to be created).

stress_close_func() runs in a pthread created with default attributes
but kept int fds[MAX_CLOSE_FDS] on its stack: 256 KiB, plus the rest
of the frame. That is more than the default pthread stack on some
systems (musl: 128 KiB; Haiku: 256 KiB), so the thread overflows its
stack and the stressor dies with SIGSEGV even with the default
--close-fds 8.

Allocate the array once, sized for the number of fds actually used,
and free it when the thread finishes.


## How this was tested

RenkuOS (Haiku-based, 256 KiB default pthread stack), x86_64 VM, `stress-ng --close 2 --timeout 30s --verify` x10:

| | default --close-fds | --close-fds 65536 |
|---|---|---|
| master | 0/10 pass (SIGSEGV) | 0/10 pass |
| master + this | 10/10 pass | 10/10 pass |

Assisted-by: Claude Opus 5.5
