Title: libnetapi: bound BNetworkAddress lengths
Branch: netapi-address-bounds

Unflatten() trusted the ss_len byte of the flattened data. With 32 bytes whose ss_len is 255 it returned B_OK and Length() 255, after which operator= copied 255 bytes into the 128-byte sockaddr_storage and Flatten() read 255 bytes out of it. net_server unflattens such addresses from messages any application can send. Unflatten() now rejects an ss_len larger than the data given, and an AF_LINK address whose name, address and selector lengths do not fit inside its own ss_len, and leaves the object unset on failure. Length() never reports more than the storage holds, and SetTo(const sockaddr&, size_t) copies at most that much. operator= copies the whole storage, as the copy constructor does, so no stale bytes are left behind. LinkLevelInterface() and LinkLevelAddressLength() never report more than fits in the storage, whatever the length fields say, and Equals() compares no more than Length() bytes.

_ParseLinkAddress() accepted up to 128 octets, but only 116 fit after the sockaddr_dl header: 117 to 124 octets overwrote fStatus, and 125 or more overwrote the fHostName pointer (ifconfig <device> list|join with a long hex string crashes). It now rejects more than 116 octets, including longer input that it used to truncate silently, and keeps the input string as the host name instead of the last octet. SetToLinkLevel() limits the length the same way.

The constructors that resolve a host name left fAddress uninitialised when the lookup failed, so Family() and ToString() returned garbage. They now start from Unset().

Found by fuzzing BNetworkAddress (random Unflatten, SetTo and SetToLinkLevel input, guarded heap) on x86_64 and x86_gcc2: the first version of this change still let an AF_LINK address with ss_len 2 claim a 16 byte address.

Adds NetworkAddressBoundsTest (src/tests/kits/net).

## Revert plan

Revert 87d822b352. Nothing depends on it; crafted flattened addresses and long link address strings can overrun the storage again.

## How this was tested

New `NetworkAddressBoundsTest` (Unflatten with ss_len 255, an AF_LINK address whose lengths overrun its ss_len, link address strings of 6/116/117/125/200 octets, failed lookups, Equals() of two heap-allocated addresses with ss_len 255). Built libbnetapi.so from main and from main with all seven libnetapi branches applied (each test checks only its own change), the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 13 failures, then hangs deleting the 200-octet address (heap corrupted) | pass; also with libroot_debug.so and MALLOC_DEBUG=g |
| x86_gcc2, gcc2 | hangs (killed after 60 s) | pass |
| x86_gcc2, x86 | hangs (killed after 60 s) | pass |

Before that, a fuzzer (random Unflatten, SetTo and SetToLinkLevel input under the guarded heap, x86_64 and x86_gcc2) found the AF_LINK case that the first version of this change still let through; it runs clean now.

Re-run after the review (Equals() bounded, include order fixed), with each library built from main alone or from this branch alone: on x86_64 and on x86_gcc2 with both compilers, main already fails the first Unflatten() case (Length() 255) and is then killed under the guarded heap; this change passes all 21 checks under the guarded heap. Exported symbols are unchanged.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
