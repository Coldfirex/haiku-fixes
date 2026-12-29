# iaxwifi200, idualwifi7260: panic "could not load RX mbuf" when memory is short

Draft PR #2413, branch wifi-rx-buffer-low-memory, head cb475672f7. Owner: perf-scaling (4b00da).

- Cause: a new receive buffer above 4 GiB needs a bounce buffer below 4 GiB; when that allocation fails, iwx_rx_addbuf() and
  iwm_rx_addbuf() panic if the ring slot already had a buffer. Seen 2026-12-29 on a laptop with an AX200, stock driver of build
  hrev60072+4281, during a low-memory test (469 free pages).
- Fix: keep the old buffer and drop the packet.
- Upstream, checked 2026-12-29: OpenBSD if_iwx.c 1.230 and if_iwm.c 1.419, Haiku (both drivers), R5OS and AirOS (iaxwifi200)
  have the same panic. No RenkuOS PR or issue found.
- Built: x86_64 and x86_gcc2h, both drivers.
- To do: low-memory test on the AX200 with the change (count how often the old buffer is kept), review, CI.
- Not possible here: idualwifi7260 on real hardware.
- When Haiku's driver updates are taken over (TODO.md), this fix has to be kept: 1.230 still has the panic.
