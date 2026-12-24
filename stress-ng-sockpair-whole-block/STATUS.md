# stress-ng upstream: sockpair --verify false alarm on stream sockets (stress-ng batch, NOT RenkuOS)

Owner perf-scaling (4b00da), claimed in IN-PROGRESS 2026-12-24. For ColinIanKing/stress-ng; present with the other
stress-ng batch PRs only, never on its own. Branch sockpair-whole-block (local clone), commit 6394a0fe on master 2cf9bd23.

## Bug
stress-sockpair uses socketpair(AF_UNIX, SOCK_STREAM). The writer sends sockpair_max_size (default 4096) byte blocks
whose first byte is the 8-bit sum of the rest; the reader does one read() of that size and, with --verify, checksums
whatever came back. A stream socket keeps no write boundaries, so one short read fails, and every later read on that
pair starts inside a block and fails too. After 5 failures stress-ng stops ALL stressors ("5 failures reached,
aborting"), and the run still reports "passed", failed 0, rc 0 (second quirk for the write-up).
Seen: VM 109 x86_gcc2, stress-ng 0.21.04, 2026-12-24: sockpair x5 failures, all stressors ended at ~179 s of 1800
(port-select-readlock soak; submitted/port-select-readlock/STATUS.md).

## Proof it is the test, not RenkuOS
submitted/port-select-readlock/evidence/sockn.c: the same reader/writer plus a byte-exact check of each pair's
stream. Stock kernel (VBox b661f318): 624,573 checksum failures, 0 bytes wrong, 0 partial writes; each run of failures
starts at one read with n = 4095, after which every read is one byte out of step
(submitted/port-select-readlock/evidence/sockpair-false-alarm-vbox-stock.txt). Checked with alan-6b (batch owner).

## Fix (6394a0fe)
Reader: after a short read, read the rest of the block before the checksum (skip the check if the stressor is
stopping or the peer closed). Writer: finish a short write, so the stream stays at block boundaries. +26 lines.

## Tests (VBox x86_64, stock 3596, userland only)
- master 2cf9bd23 vs master + patch, both built on Haiku (gcc 15.3), sockpair 2 --verify 600 s beside
  poll/pipe/dup/pipeherd: both passed, 0 failures (the rare short read did not happen in either run).
  evidence/vbox-master-vs-patch-4096-600s.txt.
- --sockpair-max-size 65535, 120 s: both passed, identical bogo ops (311k). Haiku delivers whole writes almost
  always; the short reads seen are single-byte and are not forced by a bigger size.
  evidence/vbox-master-vs-patch-65535-120s.txt.
- So: no regression, same throughput (an 8x difference in the 600 s run did not repeat: noise). The failing case is
  shown by sockn.c, not by stress-ng master on demand.

## Still to do
- A longer A/B under the original VM 109 mix, to catch the failure with master and show the patch passes the same run.
- Completeness review; PR text with the "passed while aborting" note.
- Trailers on external projects: as the earlier stress-ng PR (Assisted-by + Signed-off-by).
