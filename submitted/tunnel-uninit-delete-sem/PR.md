Follow-up to #1792 (merged), closing the window that PR listed as a known limit and that 12akakor agreed should be closed. One commit, 1 file, +10 −2 in `src/add-ons/kernel/network/devices/tunnel/tunnel.cpp`.

When a tunnel interface is deleted while its device file is open, `tunnel_uninit()` sets `detached` and wakes the readers in `tunnel_read()` with `release_sem_etc(..., B_RELEASE_ALL)`. That only wakes threads already waiting on the semaphore. A reader that had passed the `detached` check but had not started to wait yet missed the wake-up and blocked until the file was closed.

`tunnel_uninit()` now deletes the send queue's semaphore instead of releasing it. A waiting reader then wakes with an error, and one that starts its wait later fails at once; both return ENXIO, because `detached` is still set first. The queue's `notify` field is set to −1 before the delete, so the later release in `tunnel_close()`, the release in `tunnel_send_data()` and `uninit_fifo()` in `tunnel_free()` get −1 (and fail quietly) rather than an ID that a new semaphore might have taken. Buffers still queued are freed by `uninit_fifo()` as before.

## Found by / Other systems

- **Found by:** reading the code during #1792's review (the race window after the `detached` check).
- **Other systems:** Linux (`tun_ring_recv()`) and FreeBSD (`tunread()`, which sleeps on the softc mutex and checks `TUN_DYING`) put the reader on the wait queue before they check the device state, so a wake-up cannot be lost between the check and the wait; the stack's `net_fifo` waits on a plain semaphore outside its lock, so here deleting the semaphore gives the same result. Haiku master does not have #1792's `detached` handling, so this exact window is not there.

## Revert plan

Revert the commit: `tunnel_uninit()` goes back to releasing the semaphore, with the window described above. Nothing depends on it.

## How this was tested

Kernel, `stack` and `tunnel` built from `main` bac79fed01 ("main") and with this commit ("fix"), installed on nightly hrev60072+3596 (built 2026-12-22) as test packages; the md5 of the loaded files was checked after every reboot, and the two builds differ only in `tunnel`. Both builds without warnings in the changed directory.

- `tunmodes` (a reader blocked in `read()`, in `poll()`, a writer, and a holder with the file open, while the interface is deleted): every thread returns, and re-adding the interface works (re-add 0).
- `tunrepro` (the #1792 reproducer: delete an interface whose device file is open, then add it again): re-add 0.
- `tunstress`: 300 cycles of create, open, read in a thread, delete while open, close; 0 failures, no `/dev/tun` entries left, memory flat.

Same results on x86_64 (VirtualBox) and on x86_gcc2h (Proxmox/QEMU VM), on main and with the fix, no panic or assert. The race itself (a reader preempted between the `detached` check and its wait) is not hit by these tests; the change follows from reading the code, as agreed in #1792.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
