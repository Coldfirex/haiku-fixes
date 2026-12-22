## Summary

A route added with `SIOCADDRT` (`route add`, or the net_server's default route) always got the interface's first IPv4 address, whatever its gateway. That address gives the source of what the route sends, so:

- an interface whose first address is not configured, with the real address added later by `SIOCAIFADDR`, sends through the route with the source 0.0.0.0. packetdrill sets up its tun interface this way, and its `udp_client` test hung waiting for a packet from 10.99.0.1 while tcpdump on tun/0 showed `IP 0.0.0.0.55387 > 192.0.2.1.8080: UDP`;
- an interface with addresses on two subnets sends through a gateway on the second subnet with the address of the first one.

RFC 1122 3.2.1.3 allows 0.0.0.0 as a source only while a host learns its address. Linux picks the address whose subnet holds the gateway (`inet_select_addr()`), and FreeBSD/NetBSD do the same (`ifa_ifwithnet()` on the gateway).

`Interface::AddressForRoute()` now picks, for IPv4, the configured address whose subnet holds the gateway, else the first configured one. When there is none, and for IPv6 (which already selects its source per destination since #1268), it returns the first address as before. `SIOCDELRT` uses the same choice and falls back to the interface's other addresses, since they may have changed since the route was added.

Haiku master, R5OS and air/OS have the same code; no open or merged RenkuOS PR changes it.

## Revert plan

Revert commit e89fc9da3f1ba42e5dfd21193a370def96ee922d. It touches only the network stack add-on: `control_routes()` in `routes.cpp` and the new `Interface::AddressForRoute()` in `interfaces.cpp`/`interfaces.h`.

## How this was tested

No hardware involved. Stock nightly hrev60072+3365 (x86_64, built 2026-12-19) and hrev60072+3092 (x86_gcc2h, built 2026-12-17) on QEMU/Proxmox VMs, with this stack module (built from the same source plus this patch, which applies there unchanged apart from context) in `non-packaged`, loaded at boot (checked with `listimage` and the file time). Both systems also ran a test kernel with an unrelated VFS change (deselecting disconnected descriptors in `disconnect_fd()`), which the stack does not use; the stock and patched stack runs below used that same kernel. The branch itself also builds on main (x86_64, no warnings in the stack).

A script sends one UDP datagram per case through a route on tun/0 and reads the source with tcpdump (stock → patched on x86_64; the patched results are the same on x86_gcc2h, where stock was not run):

- two addresses 10.1.0.1/16 and 10.2.0.1/16, gateway 10.2.0.2: source 10.1.0.1 → 10.2.0.1;
- same, gateway 10.1.0.2: 10.1.0.1 → 10.1.0.1;
- gateway on no local subnet: route added, listed and deleted on both;
- first address unconfigured, 10.99.0.1/16 added with `SIOCAIFADDR` (packetdrill's layout): 0.0.0.0 → 10.99.0.1;
- that route, then the first address set to 10.99.0.5: the route keeps 10.99.0.1, and `route delete` still finds it (through the fallback).

Every `route delete` removed its route (`route list` checked; `route` itself exits 0 even when it fails). The packetdrill BSD suite (19 scripts over tun/0) passes `udp_client` now and is otherwise unchanged (9 → 10 of 19). stress-ng 0.21.04 `--udp --sock --sockpair` (x86_64) and `--udp --sock --poll --fifo --pipe --dup` (x86_gcc2h), 2 instances each, 60 s: all passed, 0 failed. The DHCP default route came up normally after every reboot.

## Known limits

Only routes added or deleted through `SIOCADDRT`/`SIOCDELRT` change; routes the stack creates itself for its addresses are untouched. Existing routes keep their address until they are re-added.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
