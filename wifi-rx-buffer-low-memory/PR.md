## What this fixes

The Intel WiFi drivers can panic when memory is short: "PANIC: iaxwifi200: could not load RX mbuf".

These drivers use receive buffers below 4 GiB only. A new buffer that lies above that needs a bounce buffer. When there was no memory for one, the drivers panicked, although the old receive buffer was still there. This was seen on a laptop with an AX210 (8086:2725), 32 GB of memory and almost no free pages. The syslog had "bus_dmamem_alloc: failed to allocate with lowaddr 0xffffffff" just before the panic.

`idualwifi7260` has the same code. OpenBSD, where both drivers come from, and Haiku have it too, in their current versions.

## The change

1. When the new buffer can't be mapped, the frame is dropped and the old buffer stays in the ring. The drivers already did this when no new buffer could be allocated at all. The old buffer has to be mapped again for this, which needs no memory: the map has no bounce buffer, or the new buffer would have used it, so the old one was mapped directly and can be again. If that fails anyway, the drivers still panic, because the ring would be left with a buffer that isn't mapped.
2. In both cases, only that frame is skipped. Before, when no buffer could be allocated, everything after it in the same receive buffer was skipped too, which could be the reply to a command or a transmit status.

## Revert plan

Revert the commit. It only changes the receive path of the two drivers, with no setting, API or file format involved, so there is nothing to clean up. After a revert, the panic comes back.

## How this was tested

- Both drivers compile for x86_64 and x86_gcc2h.
- Without the change: the panic above, on build hrev60072+4281 (built 2026-12-25), on the laptop with the AX210.
- With the change, on the same laptop: the failure depends on where new buffers happen to lie, and it didn't come up by itself in two low memory runs. So a [test-only change](https://github.com/Coldfirex/haiku-fixes/blob/main/wifi-rx-buffer-low-memory/evidence/test-only.diff) made mapping a new receive buffer fail up to three times for each place in the ring. The old buffer was kept 72 times during a 100 MB transfer over WiFi: no panic, and the checksum was right ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/wifi-rx-buffer-low-memory/evidence/x86_64-laptop-with-fix.txt)).
- In the same run, with only 2 MB of memory free, the laptop answered all 231 pings. One ssh login timed out during that, so there was no transfer while memory was short. None of the forced failures fell into that time.

Not tested, as we have no such cards: `idualwifi7260` on real hardware, and part 2 of the change. The AX210 only puts one packet in each receive buffer, so nothing can follow the frame there.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
