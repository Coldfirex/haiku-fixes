Draft: still to be tested on real hardware (AX200) with this change.

## What this fixes

The Intel WiFi drivers can panic when memory is short: "PANIC: iaxwifi200: could not load RX mbuf".

These drivers use receive buffers below 4 GiB only. A new buffer that lies above that needs a bounce buffer. When no page below 4 GiB was free for one, the drivers panicked, although the old receive buffer was still there. This was seen on a laptop with an AX200, 32 GB of memory and almost no free pages. The syslog had "bus_dmamem_alloc: failed to allocate with lowaddr 0xffffffff" just before the panic.

`idualwifi7260` has the same code. OpenBSD, where both drivers come from, and Haiku have it too, in their current versions.

## The change

When the new buffer can't be mapped, the packet is dropped and the old buffer stays in the ring. The drivers already do this when no new buffer can be allocated at all.

The old buffer has to be mapped again for this, which needs no memory: either it needs no bounce buffer, or its map still has the one from before. The buffers all have the same size, so that one is always large enough. If mapping it fails anyway, the drivers still panic, because the ring would be left with a buffer that isn't mapped.

## Revert plan

Revert the commit. It only changes the receive path of the two drivers, with no setting, API or file format involved, so there is nothing to clean up. After a revert, the panic comes back.

## How this was tested

- Both drivers compile for x86_64 and x86_gcc2h.
- Without the change: the panic above, on build hrev60072+4281 (built 2026-12-25), on the laptop with the AX200.
- With the change: the same test on the same laptop is still to be done.

Not tested: `idualwifi7260` on real hardware, as we have no such card.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
