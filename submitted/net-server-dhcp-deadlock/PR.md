# Pull request description

Title: net_server: do not wait for replies in the DHCP negotiator

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `net-server-dhcp-deadlock`.

If the interface settings change while DHCP is still negotiating, net_server can hang for good. After that it ignores all settings changes. Network preferences, `hey` and anything else that waits for a reply from it hang too. The address it already has stays, so the network keeps working until the next change.

Three threads end up waiting for each other:

- NetServer, handling the settings change, quits the device's AutoconfigLooper (`_QuitLooperForDevice()` -> `BLooper::Quit()`) and waits for it.
- The AutoconfigLooper, in `~DHCPClient`, waits for the DHCP negotiator thread.
- The negotiator has its lease and sends the interface configuration to NetServer with `SendMessage()`, waiting for a reply that never comes.

If the negotiator is already in `SendMessage()`, it holds the AutoconfigLooper's lock, and NetServer blocks in `Lock()` instead of `Quit()`.

This PR:

- Sends the interface and resolver configuration without waiting for the reply, and not at all once the client has been asked to quit. The replies were not used: `fStatus` was overwritten with the result of the send.
- Makes NetServer drop an auto-configuration message, interface or resolver, that names an AutoconfigLooper as its reply target when that looper is no longer the device's. The messages can now arrive after the device has been configured anew, and an old lease must not replace the new settings or the name servers in resolv.conf. The link-local fallback gives its looper as the reply target, so the check covers it too. Messages sent without a reply target, such as the DHCPv6 and SLAAC resolver updates and the clients' resolver withdrawals, reply to net_server itself and are accepted as before.

The negotiator thread came with Haiku 39c7c29e69. Haiku ticket #11396 ("[Network] hangs after clicking Renegotiate several times") describes the older form of this hang.

#947 and #945 touch the same functions. Whichever lands second needs a small rebase.

## Revert plan

Revert 267a432. Nothing else depends on it.

## How this was tested

Proxmox VM, x86_64. net_server was built from main, as is and with this change, and swapped in at runtime. Three cases:

- **A:** the original repro. Static profile without a gateway, wait 6 s, then a DHCP profile.
- **B:** the DHCP profile rewritten 10 times at random 0-3 s intervals.
- **C:** a DHCP profile, then a static profile 0-3 s later. The static settings must win.

After each case: `hey application/x-vnd.haiku-net_server getsuites` must answer within 5 s, and `ifconfig` must show the expected configuration.

| | A | B | C |
|---|---|---|---|
| main | hung 3 of 3 | not reached | not reached |
| this PR | 5 of 5 | 5 of 5 | 5 of 5 |

With this PR, the interface was auto-configured after A and B, and static with its gateway after C. Also builds with x86_gcc2.

Two more checks with test-only builds (not part of this PR):

- **Link-local fallback:** with DHCP forced to fail, main and this PR both configure 169.254.0.57, 3 of 3, and net_server keeps answering.
- **Late message:** a 3 s pause was added before the DHCP thread sends its configuration, and a static profile written during it. With this PR the static settings stayed 5 of 5 and the late message was dropped each time. Without the new check in NetServer, the old lease replaced the static settings 3 of 5.
- **Late resolver message** (after review): with the same 3 s pause, a static profile was written and resolv.conf set to a marker name server during it. With the PR's first version, the old lease's name servers replaced the marker in 5 of 5 runs. With the resolver message now checked as well, the marker stayed 5 of 5, with the static address and gateway. Without a profile change, DHCP still wrote its name servers to resolv.conf, 3 of 3. net_server builds with x86_gcc2; the changed files also compile with the x86 compiler.
- **After rebasing onto main** (which added the DHCPv6 and SLAAC clients and per-interface resolver state): net_server built from main and from this PR, swapped in at runtime on the same VM. Cases A/B/C: main hung in 3 of 4 cases, this PR 5 of 5 each. Withdrawal: a DHCP lease, then a static profile. With main and with this PR the DHCP name servers were written to resolv.conf and removed again, 3 of 3. With the PR's earlier check, which only accepted messages from the current looper, the withdrawal was dropped and the old name servers stayed. net_server builds with x86_gcc2.

Assisted-by: Claude Opus 5.5

