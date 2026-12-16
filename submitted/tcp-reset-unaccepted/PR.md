# tcp: reset connections that were never accepted

When a listening socket is closed, connections still waiting in its queue are deleted, but their peers are never told. The client stays connected, and if it waits for an answer, it waits forever. The same happens when the server process exits or the backlog is reduced.

Now `~TCPEndpoint()` sends a reset if the endpoint is still connected. This includes half-open connections: the client is connected as soon as it has our SYN-ACK, and its ACK can still find the closed listener, which does not answer it.

## Found by / Standard / Other systems

Found with iperf3. Its server reopens the listening socket after each test, and the next client, connecting in between, hung for 20 minutes.

RFC 9293 (3.10.5) sends a reset when a connection is aborted in SYN-RECEIVED or ESTABLISHED. Linux and FreeBSD both reset the connections in the accept queue when the listener is closed. Haiku has the same code as RenkuOS.

## Revert plan

One commit, 12 lines in src/add-ons/kernel/network/protocols/tcp/TCPEndpoint.cpp: `git revert` it. Nothing depends on it.

## How this was tested

On VMs, over loopback, with main 4641666a1f without and with this change, on x86_64 and x86_gcc2 (32-bit; test programs built for x86).

- `closelisten`: a client connects, and the listener goes away before `accept()`: by `close()`, by process exit, and with another connection already accepted.
- `listenstress`: 8 servers that open, accept a few connections and close at random, with 64 clients, 60 s per run. "Lost" is a client that got neither data, a reset nor end of file within 8 s.

| test | without this change | with it |
|---|---|---|
| `closelisten`, 3 cases | client still connected after 5 s, on both | reset at once, on both |
| `listenstress`, 32-bit | 512 lost in each of 2 runs, about 250 clients got data | 0 lost in 4 runs, 12,000 to 23,000 got data |
| `listenstress`, x86_64 | 512 lost in each of 2 runs, about 250 clients got data | 0 lost in 4 runs, 14,500 to 23,600 got data |

## Known limits

- Tested over loopback only, IPv4 only. Reducing the backlog was not tested on its own; it deletes the waiting connections the same way.
- A client whose connection is reset before `connect()` returns gets `ECONNRESET` from `connect()`. The stress test saw this 490 to 880 times a run.

Assisted-by: Claude Opus 5.5
