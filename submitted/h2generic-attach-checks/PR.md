Three small fixes in `device_added()` of the USB Bluetooth driver. An adapter with a faulty or made-up descriptor could panic the kernel as soon as it was plugged in, or take another adapter offline when it was unplugged.

- **Endpoint count.** The loop used `num_endpoints` from the descriptor. If the adapter announces more endpoints than it describes, the loop read past the end of the endpoint array; if it describes none, `endpoint` is NULL. The loop now uses `endpoint_count`, which the USB stack raises only for endpoints it found.
- **Missing interface.** If the configuration announces more interfaces than it describes, `active` is NULL for the missing one. Such an interface is skipped now.
- **Wrong return value.** When the endpoints that Bluetooth needs were missing, `device_added()` freed its device but still returned `B_OK`, with a NULL cookie. When that adapter was unplugged, `device_removed()` looked up a NULL device, which matches the first adapter that hasn't been opened yet, and marked that one as disconnected. It returns `B_ERROR` now, so the USB stack doesn't call `device_removed()` for it.

Nothing changes for an adapter that describes what it announces.

Size: 6 insertions, 2 deletions, in one file.

## Other open PRs and other systems

#1775 changes the same loop to keep the first endpoint of each kind, so whichever is merged second needs a rebase that keeps `endpoint_count` and the check for `active`. #1938 and #1981 change lines nearby. None of them fixes these three problems. Upstream Haiku has the same code, and I found no fix there or in air/OS or R5OS.

## Not in this PR

An adapter that is unplugged before anything has opened it is never freed: `device_removed()` only marks it as disconnected, and the memory and its place in the table (16 in all) are released when it is closed. That was already so, and needs a separate change.

## Revert plan

`git revert` of the one commit. Nothing else depends on it.

## How this was tested

**Emulated adapters, x86_64 and x86_gcc2h (gcc 2.95), nightly build hrev60072+3596 in QEMU.** A script on the host acted as USB Bluetooth adapters through QEMU's USB redirection. One normal adapter stayed plugged in, not opened, while a second one was plugged in and unplugged. The result was the same on both architectures:

| Second adapter | Without the fix | With the fix |
|---|---|---|
| announces 8 endpoints, describes 3 | kernel panic when plugged in | accepted, keeps running |
| announces 3 interfaces, describes 2 | kernel panic when plugged in | accepted, keeps running |
| announces 3 endpoints, describes none | kernel panic when plugged in | refused, "Minimal # endpoints for BT not found" |
| has no endpoints | refused, but unplugging it also disconnects the normal adapter | refused, and the normal adapter stays |
| normal | not run | accepted, keeps running |

With the fix, each of the five was plugged in and unplugged three times on each architecture, and the system answered after every round. The driver came from the non-packaged folder, and I checked that it was the one loaded.

**Real hardware, x86_64:** a laptop with a built-in Intel AX210 (8087:0032). With the fix, `/dev/bluetooth/h2/h2generic/0` is published, and opening and closing it three times works as it does without the fix. The image list showed the fixed driver loaded while the device was open.

**Build:** the driver also builds without warnings on main for x86_64.

**Not tested:** pairing or transferring data, and unplugging a real adapter, because the one in the laptop is built in.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
