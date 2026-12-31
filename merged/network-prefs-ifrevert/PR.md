## Summary

Problems with the Revert button of the Network preferences in the IPv4 and IPv6 panels:

| | Before | With this change |
|---|---|---|
| Nothing was saved for the interface yet | Revert does nothing, and the button stays enabled | the interface goes back to automatic configuration |
| IPv4 is changed, then the IPv6 panel is opened and changed | IPv4 keeps the changed address after Revert, and the button stays enabled | both go back |
| Another setting of the interface, like the MTU, is changed in the file while the window is open | Revert removes it | it is kept |
| Only IPv6 is changed on a tunnel without saved settings | automatic configuration is also saved for IPv4, and Revert may leave it there | nothing is saved for IPv4 |

- **Cause:** each panel remembered all saved settings of the interface when it was first opened, and wrote them back. A panel that was first opened after a change in the other one had remembered that change as the original.
- **Change:** each panel now remembers, compares, and restores only the address of its own family.
- **Nothing saved for the family:** the panel uses what net_server does in that case. That is automatic configuration, except for IPv4 on interfaces that are neither Ethernet nor wireless, like tunnels, where it is disabled. Revert writes this to the settings, as net_server does not undo a static address that is only removed from them.

Applying an address works as before; the part that saves it is now a method that Revert uses, too.

`InterfaceAddressView` changes its size, and the add-ons allocate it, so the application and the IPv4 and IPv6 add-ons have to come from the same build. They are in the same package.

## Revert plan

Revert commit 2a9d8a985f. Nothing else depends on it, and the format of the settings is unchanged.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. A test program showed the real window with the two add-ons, built without and with this change, used its controls and its Revert button, and read the settings file and the addresses of the interface after Revert, with the running net_server. The results were the same on both architectures.

- **Ethernet interface with DHCP and IPv6 autoconfiguration:** nothing saved; IPv4 changed before the IPv6 panel was opened, and the other way around; static changed to automatic; the MTU changed in the file while the window was open; only IPv4 saved. Without this change, the first three problems above show up, and with it, both families are back to their original state each time and the button is disabled.
- **Tunnel (`tun/0`):** a static IPv4 address, then Revert, with only IPv6 saved and with nothing saved. Without this change, the address stays on the interface in both cases. With it, the address is gone and IPv4 is disabled. Also with an IPv4 address from `ifconfig` and only IPv6 disabled: the address stays on the interface, before and after Revert.

## Known limits

- Revert stays disabled while an address has only been typed and not applied.
- An address that was set with `ifconfig` only, without saved settings, is not restored if that family is changed: after Revert it is automatic, or, for IPv4 on a tunnel, disabled.
- After Revert, a family that had no entry in the settings has one.
- For a tunnel with nothing saved, the IPv4 panel shows DHCP when it is opened, as before, and Disabled after Revert.
- Not tested: wireless interfaces, arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
