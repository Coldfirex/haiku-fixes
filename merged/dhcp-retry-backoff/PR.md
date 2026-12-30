## Summary

When the first DHCP requests got no answer, the client stopped asking for a whole minute. If the network started to answer in that minute, the computer still had no address until it was over. I noticed it on a laptop with a USB network adapter, which got its address more than a minute after the cable was plugged in.

The client sent seven requests within 16 seconds, then waited 60 seconds. RFC 2131, section 4.4.5 asks for such long waits only when a lease is being renewed or rebound, and the client then still has an address. Without one, the time between requests now keeps doubling, as in section 4.1, and the client starts over after 64 seconds.

| Time until the client has an address | Before | With this change |
|---|---|---|
| Server silent for the first 28 seconds | 75.7 s | 31.7 s |

There is a second change for the same case. When the time for finding an address was up, the client went on to the REBINDING state, which asks to extend a lease it doesn't have. If a server had made an offer and never confirmed it, the client went on asking for that address. It now starts over with a DISCOVER. Only a client that is renewing its lease goes to REBINDING.

Haiku has the same code.

## Things to know

- A client that gets no answer at all now sends 9 requests in 64 seconds, instead of 8 in 76 seconds.
- #2384 and #2386 also change DHCP code in net_server. Each merges with this branch without conflicts.

## Revert plan

Revert the commit. Nothing is stored on disk, and no other change depends on it.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with only net_server replaced. Both the old and the new net_server were compiled from this branch's source, without and with the change. A scripted DHCP server on the other end of a USB network adapter logged when each request arrived. The times are the same on both architectures to within 0.05 seconds:

- **Silent for 28 seconds, then answers:** see the table.
- **Never answers:** before, requests at 0 to 15.75 seconds, then none until 75.7. Now also at 31.75 and 63.75 seconds, then a new round from 64.
- **Offers an address, but never confirms it:** before, the client was still asking for that address when it sent its last request at 91.5 seconds, and it sent no new DISCOVER in the whole run of about 150 seconds. Now it sends a new DISCOVER at 64 and 128 seconds.
- **Stops answering once the client has its lease:** renewing, rebinding and starting over happen at the same times before and after.

`AutoconfigPolicyTest` has two new checks for the state change and passes on both architectures. The timing has no test in the tree, as it needs a scripted server.

## Known limits

- On the laptop's network, the first requests get no answer because of the switch: for about 30 seconds after the cable is plugged in, only the switch's own frames (spanning tree and discovery protocols) arrive, and normal traffic starts after that. This change can't shorten that. It makes the client ask again soon after it.
- Not tested: real network cards and arm64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

