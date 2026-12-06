# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: udp: allow a connected endpoint beside another on the same address

Target: RenkuOS/Source `main`. One commit, `udp.cpp` only (6 lines).
Branch: Coldfirex/Source `udp-bind-connected`.

A UDP server that serves several clients from one port connects the
socket that received a client's first datagram, hands it to that client,
binds a fresh socket to the port with SO_REUSEADDR, and connects that
one to the next client. iperf3 does this for parallel UDP streams.

On RenkuOS, binding the fresh socket works, but connecting it fails with
EADDRINUSE. `connect()` binds the socket to the specific local address
(127.0.0.1:port), and `UdpDomainSupport::_Bind()` finds the first
connected socket on that very address and requires SO_REUSEPORT on both.
So `iperf3 -u -P 2` fails on the server with "unable to accept stream
connection: Address already in use".

This skips that requirement when the other endpoint is connected.
Datagrams from its peer are delivered to it first, so the new socket
cannot take any of them away. Unconnected sockets on the same address
still need SO_REUSEPORT, as before.

## How this was tested

A loopback test program, 19 checks, following iperf3's sequence (x86_64
VM, main and patched `udp` module):

| Check | Main | Patched |
|---|---|---|
| Unconnected duplicate bind refused (with/without SO_REUSEADDR) | ok | ok |
| Fresh socket binds beside the connected one | ok | ok |
| **Connect the fresh socket to the second client** | **FAIL (EADDRINUSE)** | ok |
| **Second client's datagrams reach the fresh socket** | **FAIL** | ok |
| First client's datagrams reach only the first socket | ok | ok |
| Neither connected socket gets the other's datagrams | ok | ok |
| Another unconnected socket binds beside both connected ones | ok | ok |
| An unconnected duplicate of that one is refused | ok | ok |
| Result | 2 of 19 fail | 19 of 19 pass |

`iperf3 -u -P 2` over loopback: fails on main with the error above; with
this change both streams run (x86_64 and x86_gcc2). It is one of the 13
tests in the soak runs of the companion TCP/UDP changes (2 h on the
x86_64 and the x86_gcc2 VM, 1 h on a bare-metal laptop) and ran about
250 times there without a failure.

Note for x86_gcc2: iperf3 3.14 from HaikuDepot crashes in its own text
result printing (vfprintf from iperf_print_results, after "iperf Done.")
on `-u -P 2`, a path it never reached before because the connect
failed. The stack is not involved; `-J` (JSON output) runs cleanly.
Reported to HaikuPorts.
