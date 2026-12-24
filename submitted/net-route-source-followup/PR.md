Follow-up to #1794 (merged), for two points from its review. One commit, 2 files, +27 −2 in `src/add-ons/kernel/network/stack/` (`interfaces.cpp`, `routes.cpp`).

1. **A route could still get 0.0.0.0 as its source.** `Interface::AddressForRoute()` skipped only addresses that are not defined. An address that was unconfigured (set to 0.0.0.0) is defined, so a route added after that could still send from 0.0.0.0. It now also skips addresses that `is_empty_address()` reports as empty. With no usable address left, it falls back to the first address of the family as before.
2. **Deleting a default route with the wrong gateway removed it anyway.** When `SIOCDELRT` finds no route for the address `AddressForRoute()` picked, it tries the interface's other addresses (added in #1794). `find_route()` matches a default route by its interface address alone, so that fallback removed the default route through another gateway than the one given: `route delete tun/0 default gw 10.2.0.9` removed the default route through 10.1.0.2. The fallback now removes a default route only when its gateway matches, if a gateway was given. `route delete default` without a gateway works as before. `find_route()` stays as it is, as discussed in the review: `add_route()` uses it to allow only one default route per interface address.

## Found by / Other systems

- **Found by:** 12akakor in the review of #1794; case 2 confirmed with the test below before the fix.
- **Other systems:** Linux (`ip route del default via X` with a wrong gateway fails with "No such process") and FreeBSD (`route delete default X`: "not in table") only delete a route whose gateway matches when one is given. Haiku master does not have #1794's `AddressForRoute()` or the fallback loop, so neither case is there in this form.

## Revert plan

Revert the commit: route sources and the `SIOCDELRT` fallback go back to #1794's behaviour. Nothing depends on it.

## How this was tested

Kernel, `stack` and `tunnel` built from `main` bac79fed01 ("main") and with this commit ("fix"), installed on nightly hrev60072+3596 (built 2026-12-22) as test packages; the md5 of the loaded files was checked after every reboot, and the two builds differ only in `stack`. Both builds without warnings in the changed directory. On a `tun/0` interface with 10.1.0.1/16 and 10.2.0.1/16 (packetdrill's layout), a script adds routes and checks the source address of a packet sent through each:

| case | main | fix |
|---|---|---|
| A–E from #1794 (gateway on the second subnet, on the first, on none, unconfigured first address, first address configured after the route) | as in #1794 | the same |
| F: first address set to 0.0.0.0 (with `SIOCSIFADDR`), then a route to 203.0.113.0/24 via 172.16.0.1 (on no subnet) | sends from **0.0.0.0** | sends from 10.2.0.1 |
| G: default route via 10.1.0.2, then `route delete tun/0 default gw 10.2.0.9` | the default route is **removed** (1 → 0) | refused ("Could not delete route"), 1 left; deleting with gateway 10.1.0.2 then removes it |

Same results on x86_64 (VirtualBox) and x86_gcc2h (Proxmox/QEMU VM), no panic or assert. Note: the `route` tool exits 0 even when it prints "Could not delete route", so the script counts the routes instead of trusting its exit status.

## Known limits

- The first lookup in `SIOCDELRT`, with the address `AddressForRoute()` picked, still matches a default route by interface address alone: deleting with a wrong gateway on the same subnet as the route's address still removes it. That is the behaviour before #1794 (and in Haiku). Changing it would change every default-route delete, so it is not part of this follow-up; the userland callers that pass a gateway pass the route's own (`SLAACClient`), and `BNetworkInterface::RemoveDefaultRoute()` passes none.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
