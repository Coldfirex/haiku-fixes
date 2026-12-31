## Summary

An interface in `/boot/system/settings/network/interfaces` can list the wireless networks it should join (`network <name> { mac <address> }`). They were never joined: `net_server` only logged `joining network "(null)" failed: Invalid Argument`.

- **Cause:** the loop over the listed networks read the name and the MAC address from the settings of the interface instead of those of the network.
- **Change:** the loop is removed, and the automatic joining that every wireless interface runs after a scan now tries the listed networks first, then all saved networks as before. The password still comes from the saved network of the same name.
- **Why the loop was not just corrected:** at boot, nothing has been scanned yet. The `wpa_supplicant` would get a request without the authentication mode, unless a saved network records it, and open its dialog. Also, each join replaces the one before it, so the last listed network would win, or another saved one.

| Case | Before | Loop corrected only | With this change |
|---|---|---|---|
| Listed network that is found only after the start | not joined | request that makes the `wpa_supplicant` ask | joined |
| Two listed networks | none joined | both requested, the last one wins | the first one |
| Listed one and another saved one in range | the other one | the listed one, then the other one | the listed one |
| Listed with the MAC address of one of two access points | the other access point | the right one without the password, then the other one | the right one, with the password |
| Listed and protected, but not saved | the next saved one | request without a password, then the next saved one | the next saved one |
| Listed network out of range | the next saved one | request that makes the `wpa_supplicant` ask, then the next saved one | the next saved one |
| Nothing listed | the first saved one | the first saved one | the first saved one |

Three details:

- A protected network that is listed but not saved is skipped, as there is no password for it. This includes WEP, which a scan reports without an authentication mode.
- If a network has a MAC address, the access point found by it must have the name of that network. This applies to saved networks, too, not only to the listed ones: an access point that has another name now is not joined for the old one.
- The scan hint, which can end a scan early at the network used last, is not applied to an interface that lists networks.

## Revert plan

Revert commit c6326d2700. Nothing else depends on it, and the format of the settings is unchanged.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. The results were the same on both architectures.

**In QEMU, without a real wireless card.** The virtual machines have none, so the test builds of `net_server` replace the `BNetworkDevice` functions that ask the driver (is it wireless, scan, list of networks) for one interface. A small program takes the place of the `wpa_supplicant` and records the join requests.

- **The cases in the table,** and a listed network with a saved password, with `net_server` unchanged, with only the loop corrected, and with this change.
- **The final code** was run again with all of these, and with a listed MAC address whose access point has another name now (not joined), a listed WEP network that is not saved (skipped), and a saved WEP network that is not listed (requested as before). An earlier version of this change failed the first two.
- **The real `wpa_supplicant`,** with an open listed network that is found only after the start: with only the loop corrected, it opened its "Connect to a WiFi network" dialog. With this change there was no dialog, but the `wpa_supplicant` did not get to run either: `net_server` first tries to join an open network itself, the simulated card refused that, and it returned before starting the `wpa_supplicant`. By reading, with a real card it would start it and pass on the request with the authentication mode "none"; that step was not tested.

**On a laptop with a real wireless card** (Dell XPS 15 9560, `iaxwifi200` driver, x86_64, same build), with the real `wpa_supplicant` and WPA2 networks. `net_server` was built with and without this change; the test builds also write their log line by line, and in the last round they print the join request.

- **The error is gone:** `joining network "(null)" failed: Invalid Argument` was logged at every start without this change, and never with it.
- **The join is the same:** with one saved network listed for the interface, 16 starts with this change and 16 without it, alternating. All 32 sent the same request to the `wpa_supplicant` (the access point address in it was not compared). 14 of 16 connected and got an address with this change, 15 of 16 without it. In the three others the wireless driver logged that it could not load its firmware, right after the test had switched the card off and on.
- **The other cases** were run twice each with this change, and joined the saved network each time: listed with the MAC address of an access point, that address listed under another network name, a listed encrypted network that is not saved (skipped), and nothing listed. In one of the two rounds the test had removed the IPv4 address first, and after that neither version nor the unchanged system got a new one until a restart, so that round only shows that the network was joined.
- **One join timed out** in an earlier round, with this change: the card accepted the request but did not connect within 15 seconds, and the `wpa_supplicant` opened its dialog, as it does after any failed join. It did not happen again in the 32 starts, and was not seen without this change (23 starts in all rounds, 29 with it). The cause is not known. A fourth firmware failure, also with this change, was in an earlier round as well.

## Known limits

- Not tested: an open network on a real wireless card, two saved networks in range at the same time on a real card, the scan hint, arm64 and riscv64.
- The MAC address is a preference: if that access point is not in range, but the network is also saved, it is joined through any access point, as every saved network is.
- If the settings of a missing device are given to another one at boot, the networks listed there are not used for it.
- An interface that is connected already stays on its network when the list is changed.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

