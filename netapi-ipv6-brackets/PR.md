Title: libnetapi: accept bracketed IPv6 addresses in the resolver
Branch: netapi-ipv6-brackets

strip_port() recognises "[address]:port" and removes the port, but the brackets stayed on the host, so getaddrinfo() rejected "[::1]:8080", "[fe80::1]:22" and plain "[::1]" with EAI_NONAME, and BNetworkAddress failed with B_BAD_VALUE. Remove the brackets before resolving, as RFC 3986 section 3.2.2 writes them only to separate the address from a port. An empty port ("host:") now falls back to the given service instead of dropping it.

Adds NetworkAddressBracketTest (src/tests/kits/net).

## Revert plan

Revert 9ebe9e6650. Nothing depends on it; bracketed IPv6 addresses fail to resolve again.

## How this was tested

New `NetworkAddressBracketTest` (`[::1]:8080`, `[::1]`, `[fe80::1]:22`, AF_UNSPEC, what already worked, and an empty port; numeric addresses only, so no name server is needed). Built libbnetapi.so from main and from main with all seven libnetapi branches applied (each test checks only its own change), the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 6 failures (every bracketed form; `127.0.0.1:` lost the port) | pass |
| x86_gcc2, gcc2 | 6 failures | pass |
| x86_gcc2, x86 | 6 failures | pass |

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
