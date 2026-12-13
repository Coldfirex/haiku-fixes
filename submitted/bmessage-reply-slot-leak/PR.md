# BMessage: free a reply port slot after a failed synchronous send

A synchronous `SendMessage()` borrows one of the team's three cached reply ports. When the reply doesn't come (a timeout, or the target went away), the port is deleted and replaced, but its slot stayed flagged as in use for good. After three such sends, every synchronous send in the team creates and deletes a port of its own, and both take the kernel's global port lock.

This change flags the slot as available again once its port is replaced. If creating the new port fails, the slot stays in use, as before.

## Found by / Standard / Other systems

- Found by: a scaling audit of synchronous messaging. `replyleak` lists the team's ports while a send waits, after four sends whose reply timed out.
- Standard: none (BeOS API).
- Haiku has the same code; it has been this way since 2005.

## Revert plan

Revert 025b8ff01e (one file, `src/kits/app/Message.cpp`, 6 lines). Nothing depends on it. A revert brings back the slot leak: after three failed synchronous sends, a team creates and deletes a port for every synchronous send.

## How this was tested

`replyleak`: four synchronous sends to a local `BLooper` that ignores them (reply timeout 1 ms), then a slow send while the test lists the team's ports, plus 2 s of synchronous round trips before and after. The patched `libbe.so` was loaded through `LIBRARY_PATH`.

| | after 4 timed-out sends, the slow send waits on | round trips/s before → after |
|---|---|---|
| x86_64, stock | a port made just for it (`tmp_reply_port`) | 86.9k → 76.8k |
| x86_64, this change | a cached reply port | 85.1k → 85.3k |
| x86 gcc2 (32-bit), stock | a port made just for it | (2 vCPUs: within noise) |
| x86 gcc2 (32-bit), this change | a cached reply port | (2 vCPUs: within noise) |

Built without new warnings for x86_64 and x86 gcc2.

Assisted-by: Claude Opus 5.5
