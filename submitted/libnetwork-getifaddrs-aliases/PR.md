libnetwork: list every address in getifaddrs()

`getifaddrs()` returned one entry per interface and family. It built its list from `SIOCGIFCONF` and asked `SIOCGIFNETMASK` and `SIOCGIFDSTADDR` for the mask and destination, and all three answer only for the first address of the interface. Addresses added with `SIOCAIFADDR` (`ifconfig <if> inet add ...`) never appeared. On a tunnel brought up with `ifconfig tun/0 up` and then given its address with `SIOCAIFADDR`, the first address is unconfigured, so the entry had no address and the real one was missing. `getifaddrs(3)` on Linux, the BSDs and macOS returns one entry per address.

Found with packetdrill's remote mode. Before each script, packetdrill uses `getifaddrs()` to check whether its test address is already on the interface. It never found the address, so it added it again on every run: after the suite, the interface held 19 copies of the same address.

Now each interface's addresses are read with `B_SOCKET_COUNT_ALIASES` and `B_SOCKET_GET_ALIAS`, as `BNetworkInterface` does, and there is one entry per address of the requested family, with that address's own mask and destination. When an interface has no address of the family, and for `AF_LINK`, the single entry from `SIOCGIFCONF` is kept as before.

ABI note: no struct or header changes. The behaviour of the exported `getifaddrs()` changes: an interface with several addresses now has several entries. The only in-tree caller, `getaddrinfo()` with `AI_ADDRCONFIG`, only checks whether any address of a family exists, and gives the same answers. Haiku has the same code.

## Revert plan

Revert the commit. Nothing else depends on it, and nothing is stored. `getifaddrs()` then lists only the first address of each interface again.

## How this was tested

Before testing, I checked on each system that the test `libnetwork.so` was the one loaded (md5 of the installed file and of the image the process mapped). Each state was compared with the stock library on the same boot.

- x86_64, nightly build 3365 (built 2026-12-19) with this `libnetwork.so` installed system-wide in the haiku package, so that `net_server` used it too:
  - Addresses added with `SIOCAIFADDR` are all listed with their masks, in `ifconfig` order.
  - `tun/0` with an unconfigured first address lists its configured address; stock lists an entry with no address.
  - Removing one address is reflected.
  - The `inet6` and link entries are unchanged.
  - `ifconfig` output is unchanged.
  - `getaddrinfo()` for localhost and for a public name, with and without `AI_ADDRCONFIG`, gives the same answers.
  - stress-ng 0.21.04 `sock`, `udp` and `sockpair` (2 instances, 60 s): 6 passed, 0 failed.
  - A second packetdrill run no longer adds the address again.
- x86_gcc2h, nightly build 3092 (built 2026-12-17) with the fix built with gcc2 (0 warnings): the same states and the same results as on x86_64.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
