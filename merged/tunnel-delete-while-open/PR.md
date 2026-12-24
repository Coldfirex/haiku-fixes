## Summary

Deleting a `tun`/`tap` interface while its device file (`/dev/tun/N`) is still open panics the kernel. `tunnel_uninit()` returned `EBUSY` and freed nothing, but `put_device_interface()` ignores that result and puts the module, so the tunnel module is unloaded while devfs still has the device published and open. Closing the file afterwards (or the holder exiting) jumps into the unloaded module from `vfs_put_io_context()`; opening the stale `/dev/tun/N` panics in `LegacyDevice::Open()`. Until one of those happens, the interface cannot be created again ("No such device"). packetdrill runs into this.

With this change the device has a reference count (the stack's and the open file's), and `tunnel_uninit()` always succeeds: it removes the device from the array and from devfs, wakes a blocked reader and `select()` waiters, and drops the stack's reference. An open device file keeps the device; `read()` and `write()` on it return `ENXIO`, `select()`/`poll()` report it readable, and its close frees the device. The module is now `B_KEEP_LOADED`, because devfs calls its hooks for the open file after the stack has put the module.

Linux (`tun_detach_all()`) and FreeBSD (`tun_destroy()`) also let the interface go while the device is open; the open file then gets `EBADFD` or `ENXIO`.

What I am unsure about: `B_KEEP_LOADED` keeps the module (12 KiB) loaded from boot, because the stack offers every device name to every `network/devices` module and that loads it once. The device file is unpublished without disconnecting it on purpose: closing a descriptor that was disconnected while in `poll()` panics in `deselect_select_infos()` (a separate VFS bug, not fixed here).

The same code is in Haiku master, R5OS and air/OS. No open or merged RenkuOS PR covers it (#1250 changed the creation error paths only).

## Revert plan

Revert commit f1612c3f92b889a6a8c934e72b74bf9c66f707ce. It touches only `src/add-ons/kernel/network/devices/tunnel/tunnel.cpp`; nothing else depends on it.

## How this was tested

Virtual network device, no hardware. Stock nightly hrev60072+3365 (x86_64, built 2026-12-19) on a QEMU/Proxmox VM, and hrev60072+3092 (x86_gcc2h, built 2026-12-17) on a second VM, each with only this module (and the stack fix from #1793) replaced in `non-packaged`, loaded at boot (checked with `listimage`).

Before (stock): `ifconfig tun/0 up`, hold `/dev/tun/0` open, `ifconfig --delete tun/0`, let the holder exit: kernel panic, page fault executing in the unloaded module, from `vfs_put_io_context()`. Opening the stale `/dev/tun/0` instead: panic in `LegacyDevice::Open()`. With a second tunnel keeping the module loaded: no panic, but `tun/0` cannot be re-added.

After, on both architectures:
- same sequence: no panic, `/dev/tun/` is empty right after the delete, `tun/0` can be re-added, `getifaddrs()` is fine;
- a test program blocked in `read()`, blocked in `poll()`, writing packets in a loop, or just holding the file while the interface is deleted: each returns within the delete (`ENXIO`; `poll()` reports POLLIN), `close()` succeeds;
- 300 random cycles over tun/0..3 (delete before, during or after use, all four modes): 0 failures, no leftover devices, memory flat;
- the packetdrill BSD suite (19 scripts over tun/0) gives the same results as with the stock modules.

## Known limits

A thread that is between the queue check and the wait in `tunnel_read()` at the exact moment of the delete misses the wake-up and stays blocked until it is signalled or the file is closed. `tunnel_close()` has the same window today.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
