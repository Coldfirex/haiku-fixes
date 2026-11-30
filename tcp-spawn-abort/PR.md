# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: tcp: abort the spawned child if _Spawn() fails

Target: RenkuOS/Source `main`. One commit, `TCPEndpoint.cpp` only.

spawn_pending_socket() puts the new socket on the listener's pending
queue before _Spawn() runs. If ProtocolSocket::Open(), BindChild() or
_PrepareSendPath() then fails, _Spawn() returns DROP and the child stays
on that queue until the listener is closed. It never becomes connected,
so accept() never takes it, but it still counts in child_count. Once
enough of them pile up (a BindChild() failure for an address that is
already in use, for example), spawn_pending_socket() refuses every new
connection with ENOBUFS.

Set CLOSED on the bind and send path failures (Open() failing leaves the
initial CLOSED state) and resolve the TODO. _ListenReceive() aborts the
child when it comes back CLOSED. That has to happen after _Spawn() has
released the child's lock: the parent's reference is the only one, so
set_aborted() deletes the endpoint.

A failed SYN-ACK send is not changed. The retransmit timer is armed for
it and gives up on the half-open connection after
TCP_MAX_SYN_ACKNOWLEDGE_RETRANSMITS.

## How this was tested

Proxmox/QEMU VM, x86_64. A debug build failed the first 6 spawns for one
port, alternately at BindChild() and, after a successful bind, at
_PrepareSendPath(). A listener with backlog 2 (so at most 3 pending
children) then got 12 connection attempts in a row over loopback:

| | Unpatched | Patched |
|---|---|---|
| Forced failures reached | 4 (then the queue was full) | all 6 |
| Connections that succeeded | 0 of 12, also after the failures stopped | attempts 3 to 12, and 12 of 12 on a second run |

A child that had been bound before failing was unbound when it was freed (no
"bound endpoint not in hash"). Without the debug code: 12 of 12 over
loopback, and TCP from another machine works.
