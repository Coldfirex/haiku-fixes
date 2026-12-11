Title: libnetapi: proxy CONNECT host and route source checks
Branch: netapi-proxy-route-checks

Two small robustness fixes, one commit each:

- **Proxy CONNECT without a host name.** `BProxySecureSocket::Connect()` sent `CONNECT <host name>:<port>`. A peer built from an address rather than a name has no host name, so the proxy got `CONNECT :443`. The address is used in that case, in brackets for IPv6 as the request form needs.
- **Route without a source address.** `BNetworkAddress::ResolveForDestination()` copied the route's source address without checking it. The stack leaves it NULL when the route's interface address has no local address. It now returns `B_ENTRY_NOT_FOUND` then, and copies only the address's own length.

Haiku master has the same code.

## Revert plan

Revert 877cba1cd3 (the CONNECT host) and ac471478bf (the route source) together, or either one alone: they are independent. Nothing depends on them.

## How this was tested

A test program (`nl2.cpp`, in the hf record) against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). A local listener played the proxy and printed the request line. For the route case, a small preloaded library returned a route with no source address.

| Case | main | this change |
|---|---|---|
| IPv4 peer from a `sockaddr_in` | `CONNECT :443` | `CONNECT 127.0.0.1:443` |
| IPv6 peer from a `sockaddr_in6` | `CONNECT :443` | `CONNECT [::1]:443` |
| Peer from the name "localhost" | `CONNECT localhost:443` | `CONNECT localhost:443` |
| Route with no source address | crash (SIGSEGV; on x86_gcc2 the team stops in debug_server) | `B_ENTRY_NOT_FOUND`, address unchanged |
| Real route to a host on the local network | the VM's own address | the same |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged.

## Known limits

- The TLS server name sent after the CONNECT still comes from `HostName()`, so a peer given as an address gets no SNI. That is unchanged.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
