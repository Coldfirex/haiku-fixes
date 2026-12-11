Title: tcp: wake readers on shutdown(SHUT_RD)
Branch: tcp-shutdown-wakes-reader

`shutdown(SHUT_RD)` / `shutdown(SHUT_RDWR)` on a TCP socket only set `FLAG_NO_RECEIVE`. A thread already waiting in `select()`, `poll()` or `recv()` for that socket was not woken, and on an accepted socket a later `select()` never reported it readable either: `_AvailableData()` only reports the end of the stream when `FLAG_CAN_NOTIFY` is set, which `Connect()` and `Listen()` set but spawned (accepted) endpoints never get. While the peer kept its end open, the waiter slept until its timeout, or forever.

Linux, FreeBSD and macOS make the socket readable at once (`recv()` returns 0). POSIX `shutdown()`: SHUT_RD disables further receive operations. AF_UNIX stream sockets in RenkuOS already behave that way.

This change notifies the reader in `Shutdown()`, and reports the end of the stream from `_AvailableData()` once reading is shut down and the receive queue is empty.

Found while stress-testing libnetapi: `BSocketMessenger`'s destructor waits for its reader thread, which never woke (the libnetapi PR "make BSocketMessenger work with large messages, several senders and a connected peer" also stops it before closing the socket, and needs this one). Haiku master has the same code.

Adds `src/tests/system/network/tcp_shutdown_select_test.cpp`.

Known difference from Linux: after SHUT_RD alone, `poll()` also reports POLLHUP here (the stack's B_SELECT_DISCONNECTED for a negative read count); Linux reports POLLIN|POLLRDHUP.

## Revert plan

Revert f0d848431c. Nothing else depends on it in the tree; readers waiting on a socket that is shut down for reading then sleep until their timeout again, and the libnetapi BSocketMessenger change can hang its destructor again.

## How this was tested

`tcp_shutdown_select_test` (16 checks: 12 wake-ups, connecting and accepted side × SHUT_RD/SHUT_RDWR × waiter in select/poll/recv, plus a later select() after each select() waiter; on the connecting side that later select() already passes with the stock module, hence 14 failures):

| System | Test build | Stock tcp module | This change |
|---|---|---|---|
| x86_64 VM | gcc 15 | 14 failures | pass |
| x86_gcc2 VM | gcc 2.95.3 | 14 failures | pass |
| x86_gcc2 VM | gcc 15 (x86) | 14 failures | pass |

Each module was built from this change and installed in non-packaged inside a Proxmox snapshot (rolled back after). Also on both VMs: a BSocketMessenger loop (1 MiB message, messenger destroyed while the peer stays connected) with the fixed libbnetapi: stock module stalls in the first round; with this change 300/300 rounds on x86_64 and on x86_gcc2 with both compilers; `tcp_reset_send_test` passes with both modules.

Re-run after the review (the test now also checks that its sockets and thread were set up), again in a snapshot with the module installed: 14 failures with the stock module and pass with this change on x86_64, and on x86_gcc2 with both compilers.

Rebased onto main c7defe4247 (2026-12-11; the only conflict was the Jamfile, where main had added tcp_reset_recv_test). The TCP change is the same; main's reset wake-up in ReadData() is in a different place. The rebased module builds without warnings on x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
