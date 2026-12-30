## Summary

An interface with `disabled true` in `/boot/system/settings/network/interfaces` comes up again at every boot, and a network device that is plugged in ignores its saved settings:

| | Before | With this change |
|---|---|---|
| Disabled interface, after a boot | up, with DHCP | down, without an address |
| Disabled interface, and saved settings of a card that is gone | up, with the static address of that card | down, without an address |
| USB adapter with `disabled true`, plugged in | up, with DHCP | down, without an address |
| USB adapter with a saved static address, plugged in | up, with DHCP | up, with the saved address |

- **Cause:** `net_server` skipped a disabled interface when it applied the settings, but did not remember it as configured. The search for new devices that follows then brought it up. For a device that appears later, the settings were not read at all.
- **Change:** a disabled interface counts as configured. It is added to the network stack and left down, so that the Network preferences, which list only existing interfaces, still show it. A device that appears later is left down if it is disabled, and gets its saved addresses if there are any.
- **Automatic configuration as before:** for a device that appears later and has no saved addresses, or whose saved addresses cannot be set, or whose settings were given to another device at boot because it was missing. In the last case both would have the same address otherwise.

This is about the settings file. The Disable button of the Network preferences only takes the interface down and does not save that, as before.

## Revert plan

Revert commit 1cbe079fb6. Nothing else depends on it, and the format of the settings is unchanged.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with `net_server` built without and with this change. The results were the same on both architectures.

- **Restarts:** with a disabled interface, a static one and one without settings, without and with this change. Only the disabled one differs: up with DHCP before, down now. The disabled and the static one were restarted again with the final code.
- **A disabled interface and a missing card in the settings,** with `net_server` restarted: the disabled interface got the static address of the missing card before, and stays down now.
- **USB network adapter plugged in:** disabled, static, without settings, with settings that only have an MTU, and with a mask that is not valid. Without the change, all five were configured with DHCP. Now the first is down, the second has its address, the next two use DHCP, and the last has its address with the default mask.
- **Settings of a missing adapter given to the built-in card at boot:** when that adapter is plugged in, the card keeps the address and the adapter uses DHCP. An adapter with other saved settings gets those.
- **The same, but the card could not take the settings** (made to fail in a test build): the card uses DHCP, and the adapter gets its saved address when it is plugged in.
- **Settings changed while `net_server` is running:** saved again as disabled, the interface goes down; no longer disabled, it gets its address.

After these tests, only a comment in the code was changed.

During the runs with a USB adapter being plugged in and unplugged, the virtual machine lost all networking three times: twice with a build of this change and once with the unchanged `net_server`. Each time it followed an unplug. The cause is not known, but as it happens without this change too, it is treated as a separate problem. In a loop of 30 rounds with this change it did not happen.

## Known limits

- Bringing a disabled interface up with `ifconfig` gives it no address. It gets its saved addresses once it is no longer disabled in the settings. By reading, the Enable button of the Network preferences does the same.
- If the settings of a missing device were given to another one at boot, the missing device is configured automatically each time it is plugged in, until `net_server` is restarted. As before, a later change of the interface settings applies its saved address, too, and both devices have it then.
- If network cards of several drivers have no settings of their own, the settings of a missing device are tried on the first one of each driver, as before. In the test, where both cards were already up, setting the address failed on the second one, and it was configured automatically.
- Not tested: wireless interfaces, arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
