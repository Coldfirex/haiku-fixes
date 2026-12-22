network/stack: refuse a second copy of an interface address

An interface accepted the same local address more than once. `SIOCAIFADDR` (`B_SOCKET_ADD_ALIAS`) added it again as a new entry, and `SIOCSIFADDR` or `B_SOCKET_SET_ALIAS` with an index could set one entry to the address of another. The copies share one ARP "local" entry and one set of routes. Removing either copy deletes them, so the interface keeps listing the address but no longer answers ARP requests for it, and other hosts can't reach it. Since `SIOCSIFADDR` changes the first address of the family, it could also replace 127.0.0.1 on loop with a copy of another loop address.

Found with packetdrill's remote mode, whose client added its test address again on every run (19 copies after the suite; the reason it re-added it is #1807).

Now these requests fail with `B_FILE_EXISTS` (`EEXIST`), as on Linux ("RTNETLINK answers: File exists"). FreeBSD replaces the existing entry and NetBSD updates it in place, but the callers in the tree already check for the address first: `net_server` and the DHCPv6 code look before adding, `SLAACClient` treats `B_FILE_EXISTS` as success, and `ifconfig` uses `B_SOCKET_SET_ALIAS` with index -1, which matches the existing entry. A refused `SIOCSIFADDR` returns before the address's flags are reset (#1662), so it changes nothing. The same address on two different interfaces stays allowed, as on Linux.

Haiku has the same code.

## Revert plan

Revert the commit. It touches only `interfaces.cpp` and `interfaces.h` of the network stack, with no public headers. Duplicate addresses are then accepted again.

## How this was tested

Before each test round I checked that the test modules were the ones loaded (md5 of every installed file after the reboot). The address tests use small programs that print the interface's alias list, with indices, before and after each request.

- x86_64 VM, `main` (ac61cdcdab) kernel and all network modules with this commit, installed on nightly build 3365 (built 2026-12-19), loop only:
  - Adding 10.99.5.1 a second time fails with "File exists".
  - Setting the 10.99.5.2 entry to 10.99.5.1 (`B_SOCKET_SET_ALIAS`) fails.
  - With flag 0x1 set on 127.0.0.1, `SIOCSIFADDR` to 10.99.5.1 fails, and 127.0.0.1 keeps its address and flag 0x1.
  - A second add of fd00:99::1 fails.
  - Loop ping works, and removing the test addresses works.
- 32-bit, nightly build 3092 (x86_gcc2h, built 2026-12-17) with the change backported (the #1662 flags code is not in that build) and built with gcc2 (no warnings): the same refusals. On stock 3092 every request succeeds: three copies of 10.99.5.1 and two of fd00:99::1, `SIOCSIFADDR` replaces 127.0.0.1 (loop ping then fails), and a later remove fails with `EINVAL`.
- Laptop (Dell XPS 15 9560, wifi with the iaxwifi200 driver, real hardware), build 3365 with the backport: a second add fails with "File exists", and ARP requests for the address from another host on the LAN are still answered (3 of 3). On stock, after adding it twice and removing it once, the address is still listed but no longer answered (3 of 3 before, 0 of 3 after).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
