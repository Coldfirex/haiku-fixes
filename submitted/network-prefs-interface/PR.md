# Network preferences: don't lose interface settings and edits

PR: https://github.com/RenkuOS/Source/pull/2486

## Summary

Three problems in the IPv4 and IPv6 panels of the Network preferences:

| | Before | With this change |
|---|---|---|
| Applying an address | the interface's saved `disabled` setting and its `network` entries (networks to join) are deleted | they are kept |
| The interface changes while an address is being entered (link lost, set down or up) | what was entered is replaced, "Static" goes back to "DHCP", and the focus jumps to the address | what was entered stays, and so does the focus |
| Entering `192.168.1.5:80`, `1.1` or `10.77.0.051` | saved with the port, as 1.0.0.1, and as 10.77.0.41 (octal) | marked as invalid and not saved |

- **Saved settings:** the panel emptied the saved interface and wrote back only what `BNetworkInterfaceSettings` knows. Now it only replaces the addresses. `disabled` is still removed when the interface is up, or net_server would take down an interface that has just been enabled.
- **Entered text:** the panel remembers what it filled in last, and only fills in the fields again if nothing has been changed since. Revert drops what has been entered.
- **Addresses:** `IPAddressControl` checks with `inet_pton()` instead of `BNetworkAddress`. The DNS panel uses the same control, so it also no longer marks a link-local server with its zone (`fe80::1%zone`) as invalid.

`InterfaceAddressView` gets larger, and the IPv4 and IPv6 add-ons allocate it, so the application and these two add-ons have to come from the same build. They are in the same package.

## Revert plan

Revert commit d6182a489e. Nothing else depends on it, and the format of the settings is unchanged.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with an additional Ethernet interface. A test program showed the real panel, built without and with this change, and worked with the running net_server. The results were the same on both architectures.

- **Saved settings:** an address was applied to an interface with `disabled`, `mtu` and a `network` entry, once while it was down and once after it had been enabled. Without the change, `disabled` and `network` were gone from the file. With it, both were kept while the interface was down. After enabling it, `network` was kept and the interface stayed up with the new address.
- **Entered text:** the interface was set down and up while an address was partly entered, and after choosing "Static". Without the change, the text and the mode were replaced. With it, they stayed, could be applied, and Revert restored the original settings.
- **Addresses:** 10 addresses were applied and the settings file was read each time, and 9 were checked as DNS servers.
- **The application itself:** with the application and both add-ons built from this branch, it started and showed the right values in the IPv4 and IPv6 panels.

## Known limits

- Entering text doesn't enable the Revert button, as before. Text that has not been applied stays until it is applied, another mode is chosen, or the application is closed. Until then, the panel doesn't show changes of the interface.
- An address applied to an interface that is down and has `disabled` in its settings is saved, but not used until the interface is enabled in the settings. Before, applying an address enabled the interface. Only the settings file can set `disabled`; the application doesn't.
- Not tested: a wireless interface, arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
