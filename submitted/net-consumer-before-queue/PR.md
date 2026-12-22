## Summary

Deleting a network interface while packets are still arriving can panic the kernel: `put_device_interface()` freed the interface's receive queue (`uninit_fifo()`: frees the buffers, destroys the mutex and the semaphore) before it waited for the consumer thread. A consumer that had just taken the semaphore for a queued buffer then locks the destroyed mutex:

```
PANIC: _mutex_lock(): using uninitialized lock
Thread "tun/2 consumer"
  _mutex_lock() <- fifo_dequeue_buffer() <- device_consumer_thread()
```

This change deletes the semaphore first, which wakes the consumer and makes its next wait fail, waits for the thread, and only then frees the remaining buffers and destroys the mutex. A consumer that already took the semaphore finds the queue intact, handles the buffer and exits on `ref_count == 0`.

Any interface type can hit this; I found it by deleting `tun` interfaces while a program wrote packets into them (packetdrill work). The same order is in Haiku master, R5OS and air/OS; no open or merged RenkuOS PR changes it.

## Revert plan

Revert commit 27e62ab086b6242662b9e26cb74b868e9780675f. It touches only `put_device_interface()` in `src/add-ons/kernel/network/stack/device_interfaces.cpp`.

## How this was tested

No hardware involved. Stock nightly hrev60072+3365 (x86_64, built 2026-12-19) and hrev60072+3092 (x86_gcc2h, built 2026-12-17) on QEMU/Proxmox VMs, with this stack module (built from the same source plus this patch) in `non-packaged`, loaded at boot (checked with `listimage`). Both runs also had the tunnel fix from #1792, which is needed to delete a `tun` interface whose device is open at all.

Before: a random stress of 300 cycles over tun/0..3, each deleting the interface while a program reads, polls, writes or holds `/dev/tun/N`, panicked as above in the write case (with the tunnel fix, stock stack).
After: the same 300 cycles, 0 failures, on x86_64 and on x86_gcc2h; memory flat, `getifaddrs()` and re-creating the interfaces fine. The packetdrill BSD suite (19 scripts) gives the same results as with the stock stack.

## Known limits

None known.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
