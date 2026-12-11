Title: libnetapi: accept bracketed IPv6 addresses in the resolver
Branch: netapi-ipv6-brackets

strip_port() recognises "[address]:port" and removes the port, but the brackets stayed on the host, so getaddrinfo() rejected "[::1]:8080", "[fe80::1]:22" and plain "[::1]" with EAI_NONAME, and BNetworkAddress failed with B_BAD_VALUE. Remove the brackets before resolving, as RFC 3986 section 3.2.2 writes them only to separate the address from a port. An empty port ("host:") now falls back to the given service instead of dropping it.

Only an IPv6 address (one containing a `:`) loses its brackets: RFC 3986 allows them around IP literals only, so `[127.0.0.1]` is still refused.

Adds NetworkAddressBracketTest (src/tests/kits/net).

## Revert plan

Revert a6944baa41. Nothing depends on it; bracketed IPv6 addresses fail to resolve again.

## How this was tested

New `NetworkAddressBracketTest` (`[::1]:8080`, `[::1]`, `[fe80::1]:22`, AF_UNSPEC, what already worked, `[127.0.0.1]` with and without a port, which must stay refused, and an empty port; numeric addresses only, so no name server is needed). Built libbnetapi.so from main (ba4356ca6d, this branch's base) and from main plus only this commit, the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 6 failures (every bracketed form; `127.0.0.1:` lost the port) | pass |
| x86_gcc2, gcc2 | 6 failures | pass |
| x86_gcc2, x86 | 6 failures | pass |

The three `[127.0.0.1]` cases pass on main too (it refuses every bracketed form); they check that this change keeps refusing them. Results are the same as the first run, which used a library with all seven pending libnetapi branches applied.

Rebased onto main c7defe4247 (2026-12-11; the only conflict was the test Jamfile). The code is unchanged.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
