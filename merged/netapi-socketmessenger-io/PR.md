Title: libnetapi: make BSocketMessenger work with large messages, several senders and a connected peer
Branch: netapi-socketmessenger-io

Three commits, each fixing one way BSocketMessenger fails:

### libnetapi: BSocketMessenger reads and writes whole messages

_SendMessage() and _ReadMessage() made one Write() and one Read() call per message. TCP hands a large message over in pieces, so a message of 64 KB or more failed with B_MISMATCHED_VALUES, the reader thread exited and closed the socket, and a sender still writing a 1 MB message was killed by SIGPIPE. Use WriteExactly() and ReadExactly(), as Haiku did in 54e0bf0d0b, keeping the check for a non-positive size, and pass the size to Unflatten() (Haiku 287a6d7459).

Two smaller bugs in the same file:
- When spawn_thread() failed, the constructor called exit_thread(), which ends the calling thread, not the one that was never created.
- _WaitForMessage() did "timeout -= system_time()" after an interruption, turning the remaining relative timeout into a large negative number. It now waits for what is left of the original timeout.

### libnetapi: serialise BSocketMessenger sends

BSocketMessenger supports several threads sending at once (reply IDs come from an atomic counter and replies go into a synchronized map), but nothing kept one message's bytes together on the stream: two threads' writes could interleave, and the peer then read a corrupt message and dropped the connection. A single write() of a large buffer is not atomic on a stream socket either, so this also happened before WriteExactly().

Hold a lock in the private data around the write. The private struct is not in the public header, so the class layout is unchanged.

Found with a soak test (one shared BSocketMessenger, N sender threads, checksummed replies): 4 senders x 4 MB, 8 x 64 KB and 16 x 8 KB gave 392, 1583 and 4385 errors without the lock and 0 with it.

### libnetapi: stop BSocketMessenger's reader before closing its socket

Unset() closed the socket and then waited for the reader thread. That could hang the destructor for good in two ways while the peer kept the connection open:

- The reader waits in WaitForReadable(), and closing a descriptor does not wake a thread waiting for it in poll() (POSIX leaves that open; Linux does not either).
- A reader that had just handed over a message and got back to WaitForReadable() after the close polled descriptor -1, which poll() ignores, so it waited with nothing to wake it.

Shut the socket down first, which makes it readable (end of stream), wait for the reader, and only then close it.

A reader that ends by itself (peer gone, bad message) closes the socket too. That close and the check before `shutdown()` happen under a lock, so `Unset()` cannot shut down a descriptor that the reader has just closed and another thread has been given again. A messenger made from a `BSocket` shares the connection with it (through a duplicate of its descriptor), so destroying the messenger also ends that connection for the `BSocket`; the comment in `Unset()` says so.

Needs the TCP stack to wake readers on shutdown(SHUT_RD) ("tcp: wake readers on shutdown(SHUT_RD)"); before that, it still hangs.

## Revert plan

Revert c543a07c05, 2826009b5a, 7139167eda. Revert all three together or only the last (the first two do not depend on it). Large messages then fail again, concurrent sends can corrupt the stream, and the destructor can hang.

## How this was tested

No in-tree test: the destructor case only passes once the TCP stack wakes readers on shutdown (separate PR "tcp: wake readers on shutdown(SHUT_RD)"), so a test here would hang on current kernels. Tested with programs from the libnetapi audit instead. Built libbnetapi.so from main and from main with all seven libnetapi branches applied (each test checks only its own change), the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Check | main | this change |
|---|---|---|
| One message of 64 KiB / 1 MiB over loopback | B_MISMATCHED_VALUES / sender killed by SIGPIPE | arrives whole |
| Soak: one messenger, 4×4 MB, 8×64 KB, 16×8 KB senders with checksummed replies | 392, 1583, 4385 errors | 0 |
| Destroy the messenger while the peer stays connected, 1 MiB message, repeated (with the TCP fix) | stalls in the first round | 300/300 rounds on x86_64, and on x86_gcc2 with both compilers |
| Same, with the TCP fix but the first version of the last commit (socket closed before the reader stopped) | stalls in the first round | stalls at round 5 to 7: the second race, which the last commit fixes |

Re-run after the review (socket lock added to the last commit), this time with each library built from main alone or from this branch alone, on x86_64 and on x86_gcc2 with both compilers: the soak gave 0 errors with this change (main: 236, about 1590, and 141 to 4054 errors), and the destroy loop with the TCP fix installed (in a Proxmox snapshot, rolled back after) passed 300/300 rounds on all three builds, where main stalls or ends short in the first round. Exported symbols: unchanged on gcc2; on gcc 15 one extra weak symbol, the inline `AutoLocker<BLocker>::Unlock()` used by the send lock.

## Known limits

The last commit needs the TCP PR to have any effect: without it, a reader waiting for the socket is not woken by shutdown() and the destructor can still hang.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
