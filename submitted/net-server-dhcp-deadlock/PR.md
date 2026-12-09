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
- Makes NetServer drop an auto-configuration message whose sender is no longer the device's AutoconfigLooper. The message can now arrive after the device has been configured anew, and an old lease must not replace the new settings. The link-local fallback gives its looper as the reply target, so the check covers it too.

The negotiator thread came with Haiku 39c7c29e69. Haiku ticket #11396 ("[Network] hangs after clicking Renegotiate several times") describes the older form of this hang.

#947 and #945 touch the same functions. Whichever lands second needs a small rebase.

## Revert plan

Revert 31310f9. Nothing else depends on it.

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

Assisted-by: Claude Opus 5.5
