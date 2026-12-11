Title: libnetapi: fix IPv6 PrefixLength and link-level operator<
Branch: netapi-prefix-length

BNetworkAddress::PrefixLength() tested the bits of each IPv6 mask byte from the least significant end, so a byte that is only partly set counted as zero: /52 was reported as 48, /60 as 56, /126 as 120. This shows up in ifconfig, route and NetworkStatus. Test from the most significant bit down, as the IPv4 branch does.

operator< for AF_LINK addresses returned true for both a shorter and a longer address, so a < b and b < a could both be true. Return false when this address is longer.

Adds NetworkAddressPrefixTest (src/tests/kits/net).

## Revert plan

Revert 62b67ae067. Nothing depends on it; partly set IPv6 masks are reported too short again.

## How this was tested

New `NetworkAddressPrefixTest` (IPv6 masks /0 to /128, IPv4 masks, link-level ordering). Built libbnetapi.so from main (ba4356ca6d, this branch's base) and from main plus only this commit, the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. (A first run used a library with all seven pending libnetapi branches applied; it gave the same results.) Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 9 failures (/52 → 48, /60 → 56, /126 → 120, …; 8-byte < 6-byte) | pass |
| x86_gcc2, gcc2 | 9 failures | pass |
| x86_gcc2, x86 | 9 failures | pass |

Rebased onto main c7defe4247 (2026-12-11; the only conflict was the test Jamfile). The code is unchanged.
Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
