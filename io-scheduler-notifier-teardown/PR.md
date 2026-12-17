# kernel/device_manager: let the I/O notifier delete its own scheduler

Part of #1448.

## Problem

When the last request on a removed disk finishes, its callback can put
the last reference to the disk's file descriptor. The driver is then
uninitialized and deletes its I/O scheduler, inside that scheduler's
own request notifier thread. The destructor's `wait_for_thread()` on
that thread returns `EDEADLK`, the object is freed, and the notifier
loop goes on using it:

    acquire_spinlock(): Failed to acquire spinlock ... (value: deadbeef)
    IOSchedulerSimple::_RequestNotifier()

Seen on x86_64 when a USB disk was pulled during a copy.

## Fix

When the destructor runs in the notifier thread, it finishes the
requests still queued for the notifier itself, then tells the notifier
(through a flag on its stack) not to touch the object again; the
notifier returns. Other threads still wait for the notifier as before.

Only the notifier thread can get here: the scheduler thread finishes
only requests without callbacks (parent callbacks included), and
`ScheduleRequest()` does not touch the object after finishing a request
on its error paths. Haiku has the same code.

## Revert plan

Revert the one commit (`IOSchedulerSimple.cpp/.h`). Nothing depends on
it. After a revert, pulling a disk while it finishes a request can again
panic on a destroyed spinlock.

## How this was tested

- x86_64 (VM 108): the panic above was seen in unplug rounds without
  the fix; none in the later rounds with it (EHCI usb-storage removed
  with `device_del` during a copy, then unmount).
- x86_gcc2 (VM 109): 5 of 5 unplugs clean (3 with an unmount running),
  1200 image mounts, no panic; soak 6 x 300 s, 572 copies, 0 bad.
- The tested builds also held the other #1448 fixes; the loaded kernel
  was checked by md5 before every round.

## Known limits

- Not tested alone, only together with the other #1448 fixes.
- If a queued request's callback starts its next part on the dying
  scheduler, that part is lost. With the usb_disk fix from #1448 the
  removed disk refuses it before it reaches the scheduler.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
