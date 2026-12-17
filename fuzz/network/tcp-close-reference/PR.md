# tcp: release the reference of a closed socket only once

Segments that arrive while a program is closing a TCP socket can make the kernel free the socket too early. `close()` then uses freed memory and the kernel panics. The segments come from the other side of the connection, so a peer can cause this, if it hits the short time window.

When a socket is closed, `TCPEndpoint::Free()` acquires a reference to it. The 2MSL timer releases it, or `SegmentReceived()`, once the connection is closed and may be deleted. There were two mistakes:

- `SegmentReceived()` released it for **every** segment that arrived in that state, not just once. With two segments before `close()` dropped its own reference, the socket was gone.
- If the 2MSL timer had expired before the program called `close()`, `Free()` set `FLAG_CLOSED` without acquiring a reference. Then a single segment was enough.

`FLAG_CLOSED` now stands for that reference: it is set only when the reference was acquired, and whoever releases the reference clears the flag, with the endpoint locked.

## Found by / Standard / Other systems

- Found by: two panics in `close()` ("reference (use) count is negative") on a test build during a socket stress test that closes connections from both sides.
- Standard: RFC 9293, section 3.10.7.4: segments that arrive in the closing states and in TIME-WAIT are normal and must be handled.
- Other systems: Haiku has the same code.

## Revert plan

Revert this commit (`src/add-ons/kernel/network/protocols/tcp/TCPEndpoint.cpp`). Nothing depends on it; the early free comes back.

## How this was tested

The window is short: from `Free()` unlocking the endpoint until `close()` drops its reference. For the tests, the network stack module got a delay of 500 ms there (not part of this PR), and only the tcp module was exchanged. Built from main c95e3026c6; the change merges cleanly with main 3e9fde9135, which was checked by reading, not built.

| test | before | with this change |
|---|---|---|
| two segments during `close()`, x86_64 | panic in the first round | 20 of 20 rounds pass |
| one segment during `close()`, 2MSL timer already expired, x86_64 | panic | 8 connections pass |
| two segments during `close()`, x86_gcc2 | panic | 20 of 20 rounds pass |
| one segment during `close()`, 2MSL timer already expired, x86_gcc2 | panic | 8 connections pass |

All four panics were in `WeakPointer::Put()`, called from `close()`, with a pointer read from freed memory (`0xdeadbeef`).

Without the delay, 42 runs of the stress test with this change had no panic. That does not show much: 194 later runs without the change had none either.

Not shown: that the two panics of the stress test have exactly this cause (same place, different message), how easily a peer can hit the window over a real network, and whether more than a panic is possible.

#1523, #1440 and #1418 change the same file. #1440 uses the same flags, so whichever of the two is merged second needs a look at `SegmentReceived()` and `Free()`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
