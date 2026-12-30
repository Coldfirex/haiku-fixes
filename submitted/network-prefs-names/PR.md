# Network preferences: keep copies of names that are freed

PR: https://github.com/RenkuOS/Source/pull/2479

## Summary

The items in the list of the Network preferences kept pointers to strings that are freed while the items still use them. This had two effects:

| | Before | With this change |
|---|---|---|
| The IPsec, OpenVPN and WireGuard entries | garbled or empty names; can crash the application when it starts | shown with their names |
| An interface that is added while the application is open | its IPv4 and IPv6 items show no address, and the IPv4 panel is empty | the address is shown, and the panel is filled in |

- The VPN add-on passes the text of a temporary `BString` as the label (since 6e39a3c973).
- The name of an added interface comes from the network monitor's message, which is freed after it has been handled (since #945). Interfaces that exist when the application starts were not affected.

The items now store these strings as `BString`.

## ABI impact

Two private members of classes in `NetworkSettingsAddOn.h`, a public header, change from `const char*` to `BString`. A `BString` is as large as a pointer, so the size, the offsets and the virtual functions of the classes stay the same. The constructors and destructors are in the application, not in the add-ons. The add-ons of the installed system were used unchanged in the tests.

## Revert plan

Revert commit c7e53d44bd. Nothing else depends on it, and no settings are changed.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. The Network application was built from this branch's source, without and with the change, and ran with the installed add-ons. The results were the same on both architectures.

- **With `libroot_debug`**, which overwrites freed memory: the VPN names were garbled or empty without the change, and right with it.
- **With the guarded heap**, which stops at any access to freed memory: without the change, the application crashed when it started, in `ServiceListItem::Update()`. With the change, it started and worked through the whole test.
- **Adding an interface:** with the application open, an Ethernet interface was removed and added again by restarting net_server, then set down and up. Without the change, its items and its IPv4 panel showed no address. With the change, both showed the address.

## Known limits

- The crash was only seen with the guarded heap. Without it, the names are only wrong in the tests.
- Not tested: arm64 and riscv64, and a USB network adapter being plugged in.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
