# iaxwifi200, idualwifi7260: panic "could not load RX mbuf" when memory is short

state: merged (RenkuOS PR 2413, merge 0520ce68, 2026-12-30 UTC), branch wifi-rx-buffer-low-memory, head 8534285cd7. Owner: perf-scaling (4b00da).

- Cause: a new receive buffer above 4 GiB needs a bounce buffer below 4 GiB; when that allocation fails, iwx_rx_addbuf() and
  iwm_rx_addbuf() panic if the ring slot already had a buffer. Seen 2026-12-29 on a laptop with an AX210, stock driver of build
  hrev60072+4281, during a low-memory test (469 free pages).
- Fix: keep the old buffer and skip that frame; packets after it in the same buffer are still handled.
- Review 2026-12-29 (review agent, first version cb475672f7): no blocker. Its note that the rest of the buffer was dropped as well
  is fixed in 3a32003845. Re-reviewed the same day: no code findings; 8534285cd7 only corrects the commit message.
- The laptop's card is an AX210 (8086:2725), first noted as AX200 by mistake. It has one packet per buffer, so the "skip only
  this frame" part cannot be tested on it.
- By reading: with a lasting shortage every received frame repeats the failed allocation and logs two lines. Watch the syslog rate.
- Upstream, checked 2026-12-29: OpenBSD if_iwx.c 1.230 and if_iwm.c 1.419, Haiku (both drivers), R5OS and AirOS (iaxwifi200)
  have the same panic. No RenkuOS PR or issue found.
- Built: x86_64 and x86_gcc2h, both drivers.
- Laptop, 2026-12-29 (evidence/): failures forced with test-only.diff, old buffer kept 72 times in a 100 MB transfer, checksum right, no panic. The first run without forcing did not reach the changed code. CI green.
- Not possible here: idualwifi7260 on real hardware.
- When Haiku's driver updates are taken over (TODO.md), this fix has to be kept: 1.230 still has the panic.
