# libnetapi audit (2026-12-10)

Scope: all 21 files in `src/kits/network/libnetapi` at RenkuOS upstream/main
ba4356ca6d. Every file was read in full. The confirmed findings were tested
on VM 108 (x86_64) against the installed stock libbnetapi. Upstream Haiku
master 91410713bc was checked for every finding.

Test programs: `nltest.cpp` / `nltest.sh`, `nltest2.cpp` / `nltest2.sh`,
`nltest3.cpp`. Output: `results-stock.txt`, `results-stock2.txt`,
`results-stock3.txt`.

Already fixed and submitted: BNetAddress service port byte order (#1197).

## Confirmed by test (stock RenkuOS)

| # | Class / function | Bug | Test result | Haiku master |
|---|---|---|---|---|
| 1 | BNetworkAddress::Unflatten, operator=, Flatten | `ss_len` from the flattened data is never checked against the size given or against `sizeof(sockaddr_storage)` (128). With 32 bytes whose first byte is 255, Unflatten returns B_OK and Length() is 255. operator= then memcpy's 255 bytes into the 128-byte field, and Flatten reads 255 bytes out of it. | `unflatten32`: B_OK, Length 255. `unflatten` under guarded heap: the copy overruns the 152-byte object and the guarded heap stops the team. | Same code |
| 2 | BNetworkAddress::_ParseLinkAddress / SetToLinkLevel | Accepts up to 128 octets, but sockaddr_dl has 12 header bytes, so only 116 fit in the 128-byte storage. 117–124 octets overwrite fStatus; 125+ overwrite the fHostName BString pointer. | `linkparse 128` crashes; 116/117 run. | Same code |
| 3 | BNetworkAddress::PrefixLength (IPv6) | Tests bits from the least significant end of each byte (`1 << j`), so a partial byte counts as 0. | /52 → 48, /60 → 56, /63 → 56, /126 → 120. /48, /64, /128 correct. | Same code |
| 4 | BNetworkAddress constructors that resolve | If the resolver fails, SetTo returns before touching fAddress, which the constructor never initialised. | `stale`: failed lookup gives Family 182 (garbage). `bracket`: a failed address prints the previous loop's address. | Same code |
| 5 | strip_port (NetworkAddressResolver) | Strips the `:port` from `[v6]:port` but leaves the brackets, so getaddrinfo always rejects it. `[::1]` alone also fails. | `v6`: `::1` works; `[::1]`, `[::1]:8080` and `[fe80::1]:22` all fail with B_BAD_VALUE. | Same code |
| 6 | BNetworkAddress::operator< (AF_LINK) | When the lengths differ, both branches `return true`. | 6-byte < 8-byte and 8-byte < 6-byte are both true (not a strict weak ordering). | Same code |
| 7 | BSocketMessenger::_SendMessage / _ReadMessage | One Write and one Read for the whole message; a short recv on TCP fails the message and kills the reader thread. After that the sender gets EPIPE, and SIGPIPE kills the sending team. | 16 KB, 32 KB and 48 KB arrive; 64 KB: receiver B_CANCELED; 1 MB: sender killed by SIGPIPE (exit 135). | **Fixed** in 54e0bf0d0b (ReadExactly/WriteExactly), not in RenkuOS |
| 8 | BNetBuffer::AppendMessage (heap path, > 2048 bytes) | Appends `&flattenedData` (the address of the pointer) instead of the buffer. | 100-byte message: bytes equal. 4000-byte message: bytes differ. | Same code |
| 9 | BNetBuffer::RemoveMessage | Expects `B_MESSAGE_TYPE` + int32 size, but Haiku's flattened format starts with 'HMF1', so it can never succeed. It also reads 8 bytes without checking Size(). | B_ERROR for both message sizes; AppendMessage/RemoveMessage never round-trip. | Same code |
| 10 | BNetBuffer::Archive | Archives `BytesRemaining()` (free space) instead of `Size()`, and never calls BArchivable::Archive, so no "class" field. | 5 data bytes → 59 bytes archived; Instantiate returns NULL. | Same code |
| 11 | BNetAddress::Archive / BNetAddress(BMessage*) | Archive adds no "class", so Instantiate always fails. The archive constructor leaves fInit unset when a field is missing. | Instantiate NULL. Empty archive on zeroed memory: InitCheck B_OK. | Same code |
| 12 | BNetEndpoint::Bind | Sets `fStatus = errno`, then Close() overwrites it with B_NO_INIT (Connect/Listen do it in the other order). | Second bind of a used port: Error() is "Initialization failed", not "Address already in use". | Same code |
| 13 | BNetworkServiceSettings(const BMessage&) | Never reads the "disabled" field (GetMessage never writes it from the message either), so IsEnabled() is always true. net_server's Services.cpp:346 relies on IsEnabled(). | Service with `disabled true`: IsEnabled() true. | Same code |

Impact notes:
- #3 is visible in `ifconfig` (Prefix Length), `route` and NetworkStatus for any IPv6 prefix that is not a multiple of 8.
- #1 is reachable from other processes: net_server's `_JoinNetwork` and `_RememberNetwork` FindFlat an "address" from any app's message. Not tested against the live net_server, because crashing it on the shared VM would cut ssh.
- #2 is reachable from `ifconfig <dev> list|join <long hex string>`.
- #13 means `disabled true` in /boot/system/settings/network/services has no effect.
- #7: there are no in-tree users of BSocketMessenger; third-party code only.
- #8–#12 are the BeOS R5 compatibility classes. In-tree users of BNetEndpoint: HP JetDirect and IPP print transports, CodyCam FtpClient. Nothing in-tree uses BNetBuffer messages or archives.

## Missing upstream fixes (code-read; Haiku has them, RenkuOS does not)

- Haiku e6705d2831 (2026-12-08, Jérôme Duval) "NetworkAddressResolver now checks too old cached entries". In RenkuOS a DNS answer stays cached until 256 other lookups push it out, so a changed DNS record is never noticed.
- The ReadExactly/WriteExactly part of Haiku 54e0bf0d0b (finding #7). Keep RenkuOS's `size <= 0` check, which Haiku removed.
- Haiku 7b4598838a (SecureSocket context recreation) and c1f29f4263 (SSL_VERIFY_PEER) are already covered by RenkuOS's own d0cb8f6821 / f3b0660967 / ea0d5acf6e.

## Found by code reading (not tested)

Real but smaller:
- NetworkSettings.cpp: `kInterfaceNetworkTemplate` has no `{0, NULL, NULL}` terminator, so `_FindSettingsTemplate` reads past the array into whatever static data follows. Haiku has the same code.
- NetworkSettings.cpp `_ConvertNetworkToSettings`: MAC formatted with `"%2x"`, giving `" a"` instead of `"0a"`. The "mac" field is never read back (`_ConvertNetworkFromSettings` drops it), so the effect is cosmetic.
- SocketMessenger `BSocketMessenger(const BSocket&)`: if spawn_thread fails, it calls `exit_thread()`, which ends the *calling* thread.
- SocketMessenger `_WaitForMessage`: on B_INTERRUPTED it does `timeout -= system_time()`, which turns a relative timeout into a large negative number.
- SocketMessenger: the wire format uses `ssize_t` in host byte order, so 32-bit and 64-bit peers (or different endians) cannot talk. A peer-chosen size is allocated without a cap.
- BAbstractSocket copy constructor does not initialise fIsBound.
- BSecureSocket copy constructor copies Private, sharing fSSL/fBIO, so destroying both double-frees (an existing TODO in the code).
- NetworkDevice `fill_wireless_network(sta_info)` does `network.flags |=` without clearing flags first. `get_station` uses `networkName` uninitialised when the station has no SSID IE. SSIDs are cut to 31 characters (`min_c(len + 1, 32)`).
- NetworkDevice::Scan leaks the ScanListener looper (still watching) when bringing the WLAN up fails.
- NetworkRoster::GetNextPersistentNetwork never advances `*cookie`, so a `while (GetNext... == B_OK)` loop never ends. No in-tree callers.
- BNetworkAddress `_ParseLinkAddress` sets fHostName to the last octet ("15") instead of the input string (confirmed by test, cosmetic).
- BNetworkAddressResolver: `sCacheMap.MoveItem(i, CountItems())` is out of range, so the "move to MRU" is a no-op and the cache is FIFO, not LRU. Fix: RenkuOS PR #1277 (submitted/netapi-resolver-cache-lru).
- BNetEndpoint(BMessage*) does not initialise fType; later field lookups overwrite earlier errors.

Minor:
- NetDebug::Dump treats `~` (0x7e) as unprintable.
- BSecureSocket::Read returns B_IO_ERROR at clean EOF (SSL_ERROR_ZERO_RETURN) instead of 0. Write treats a 0 return as success.
- BProxySecureSocket sends `CONNECT :port` when the peer address has no host name (built from a sockaddr).
- BNetworkRoute::GetDefaultGateway copies `sa_len` bytes into a caller's `sockaddr&`; the in-tree callers pass a BNetworkAddress (128 bytes), so this is safe there.
- BNetworkAddress::ResolveForDestination copies `sizeof(sockaddr_storage)` from `route->source` without a NULL check.

Not bugs (checked):
- `BNetworkInterfaceAddress::SetDestination` writing fBroadcast: by design; Destination() returns fBroadcast too.
- `RemoveAddress` copying an IPv6 sockaddr into `ifr_addr`: it stays inside the ifreq union (route_entry/ifreq_stats are larger).
- DynamicBuffer growth and copy paths.
- ProxySecureSocket CONNECT reply parsing (already hardened in RenkuOS).

## Proposed fixes (one small PR each, lowest risk first)

1. **libnetapi: expire DNS cache entries.** Cherry-pick Haiku e6705d2831 with git am. Test: a resolver lookup, change /etc/hosts, look up again after 60 s.
2. **BNetworkAddress: fix IPv6 PrefixLength and link-level operator<** (#3, #6). Two one-line changes. Test: the `prefix` and `less` tests, plus ifconfig output.
3. **BNetworkAddress: bound address lengths** (#1, #2, #4). Unflatten checks `2 <= ss_len <= min(size, 128)`. operator= and SetTo(sockaddr&, len) clamp to 128. `_ParseLinkAddress` and SetToLinkLevel limit to the space after the sockaddr_dl header and keep the input string as the host name. Failed resolver SetTo calls Unset(). Test: `unflatten`, `unflatten32`, `linkparse 117/125/128`, `stale` under the guarded heap.
4. **NetworkAddressResolver: accept bracketed IPv6** (#5). Strip `[` `]` in strip_port. Test: the `v6` test.
5. **BSocketMessenger: read and write whole messages** (#7, plus the exit_thread and timeout bugs). Port the ReadExactly/WriteExactly part of Haiku 54e0bf0d0b. Test: `sockmsg` with 64 KB, 1 MB and 8 MB messages.
6. **NetworkSettings: honour "disabled" for services; terminate kInterfaceNetworkTemplate** (#13). Test: nltest3, and a disabled service in a test settings file on a VM snapshot.
7. **BNetBuffer/BNetAddress/BNetEndpoint: fix message, archive and bind-error round trips** (#8–#12). Test: `netbuf-msg`, `netbuf-archive`, `netaddr-archive`, `endpoint-bind`.

Each fix gets the usual completeness review, REVIEW.md check and STATUS entry before any PR.

2026-12-11: sockmsg 1 MiB hang solved. Two causes: (1) TCP shutdown(SHUT_RD) did not wake readers (kernel; hf/tcp-shutdown-wakes-reader), (2) BSocketMessenger::Unset() closed the socket before the reader stopped, so a late reader polled fd -1 forever. netapi-socketmessenger-io now has 3 commits (c543a07c05, 2826009b5a, 7efae5fbb8). With both fixes: 300/300 rounds gcc2 and x86 on VM 109; with only the kernel fix stalls at round 5-7.
