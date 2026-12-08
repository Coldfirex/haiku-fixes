# stress-ng batch: PRs to open (2026-12-08)

For each PR: click the link, paste the title, paste everything between the two ---- lines as the description. Open 1 (pty) before 2 (tty).

## 1. pty-open-not-session-leader

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:pty-open-not-session-leader?expand=1

Title: pty: let non-session-leaders open a follower; ENOSPC when no pty is free

----
### pty: let a process that is not a session leader open a pty follower

Opening a pty follower without O_NOCTTY failed with B_NOT_ALLOWED when
the caller was not a session leader. POSIX open() and the General
Terminal Interface only say that such an open does not make the terminal
the controlling terminal; the open itself succeeds. Linux opens the tty
and simply skips acquiring it (tty_open_proc_set_tty() only acts for a
session leader without a controlling tty, on a tty without a session);
FreeBSD never assigns a controlling tty on open at all (TIOCSCTTY does).

Now a process that is not a session leader, or opens a tty that already
belongs to a session, opens it without acquiring it. A session leader
opening a tty without a session still acquires it as before.

Found with stress-ng 0.21.04 "pty" ("open /dev/tt/p1 failed ...
Operation not allowed"). Adds pty_open_test, which checks the open with
and without O_NOCTTY, by a session leader and by another process, and
whether the tty became the controlling tty.


### pty: fail with ENOSPC, not ENOENT, when no pty is free

Opening /dev/ptmx while all 64 ptys were in use failed with ENOENT,
which says that /dev/ptmx does not exist. Fail with ENOSPC instead, as
Linux does (devpts_new_index() returns -ENOSPC when the pty limit is
reached); FreeBSD's posix_openpt() returns EAGAIN in that case.

Found with stress-ng 0.21.04 "pty", which opens ptys until it runs out
and expects ENOSPC, ENOMEM, EIO or EMFILE when it does. pty_open_test now
also opens ptys until none is left, expects ENOSPC, and checks that one
can be opened again after closing them.


## How this was tested

New `pty_open_test` (session leader or not, with and without O_NOCTTY). stress-ng `pty` now gets past open() (it still stops at tcflow(), a separate gap).

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

Pre-existing, not changed: opening a tty (or TIOCSCTTY) can give a session that already has a controlling tty a second one; that needs the team's controlling-tty pointer reference-counted first.
----

## 2. tty-tcdrain-break

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:tty-tcdrain-break?expand=1

Title: tty: fix tcdrain(), tcsendbreak() and tcflush()

----
Depends on #<pty PR number> (stacked on it: both add a test to the same tty test Jamfile); until that is merged, this PR also shows its 2 commits.

### tty: make tcdrain() not set a break, and tcsendbreak() send one

libroot implements tcdrain() as TCSBRK with a non-zero argument and
tcsendbreak() as TCSBRK with zero (the BeOS convention, documented in
termios.c). The tty module instead used the argument as the new break
state: tcdrain() turned the break on (and left it on, on a serial port)
and failed with B_ERROR on a pty, which has no break; tcsendbreak() only
turned the break off and never sent one.

Now TCSBRK with a non-zero argument returns at once. On a pty that is all
tcdrain() needs: written data is handed to the other side as it is
written, and Linux's pty driver has nothing to wait for either. On a
serial port tcdrain() should also wait until the driver has taken the
queued output (it reads it in its interrupt handler) and its transmitter
is empty; that is left as a TODO, as TTYOSYNC's result cannot tell "not
empty" from "not supported". It is no regression: tcdrain() did not
wait before either. TCSBRK with zero holds the line in break state for
0.25 s, the duration POSIX suggests and Linux uses, and fails, as
before, if the driver has no break.

Also correct the default VSTART and VSTOP characters, which were
swapped: VSTART is ^Q and VSTOP ^S. ssh passes these to the remote
side's terminal, where "stty -a" showed "start = ^S; stop = ^Q".

Found with stress-ng 0.21.04 "pty" ("tcdrain on follower pty failed").
Adds tty_termios_test, which checks tcdrain() on both sides of a pty,
that the pair still works afterwards, and the VSTART/VSTOP defaults.


### tty: make tcflush() succeed on a pty, and reject invalid selectors

tcflush() (TCFLSH) emptied the queues it was asked to, then also asked
the driver to flush its own buffers, and failed when the driver did not
handle that (TTYFLUSH). The pty driver has no buffers of its own and
handles no service requests, so tcflush() always failed on a pty, even
though the queues had been flushed. Let the driver's flush be optional.

Also reject a queue selector other than TCIFLUSH, TCOFLUSH or TCIOFLUSH
with EINVAL, as POSIX requires (it used to fail with B_ERROR on a pty,
or flush nothing and succeed on other ttys). Linux and FreeBSD fail with
EINVAL as well.

Found with stress-ng 0.21.04 "pty" ("tcflush TCIFLUSH on follower pty
failed"). tty_termios_test now checks that tcflush(TCIFLUSH) discards
queued input, that tcflush(TCOFLUSH) discards output the other side has
not read, that an invalid selector fails with EINVAL, and that the pty
still works afterwards.


## How this was tested

New `tty_termios_test`: tcdrain() on both sides of a pty, the pair still works afterwards, VSTART/VSTOP defaults; tcflush() selectors.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

tcdrain() on a serial port still does not wait for queued output or the transmitter (TODO in the code; TTYOSYNC's result cannot tell "not empty" from "not supported"). No regression: it did not wait before either. tcsendbreak() on a pty still fails (pre-existing).
----

## 3. tcp-send-autosize

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:tcp-send-autosize?expand=1

Title: tcp: grow the send buffer with the connection

----
### tcp: grow the send buffer with the connection

Everything in flight stays in the send queue until it is acknowledged, so
the queue's size bounds the data in flight. It was fixed at the socket
default of 64 KiB unless the application set SO_SNDBUF, which caps a bulk
sender at 64 KiB per round trip: 13 Mbit/s at 40 ms, 7.5 Mbit/s at 70 ms,
however fast the path. hrev57910 made the receive side grow with the
connection; this is the send side (Haiku ticket 15886).

On an acknowledgment, double the send buffer when it is what limited the
connection: the data in flight filled most of it, while both the
congestion window and the peer's window would have allowed more. At most
once per round trip, up to 4 MiB, and not under memory pressure. A larger
limit costs nothing by itself; the queue only holds what the application
has written. SO_SNDBUF turns it off, and a connection accepted from a
listening socket keeps that choice.


## How this was tested

Bulk TCP upload (netperf/iperf3) on the laptop and both VMs: the send buffer now grows past 64 KiB, so a fast path is no longer limited to 64 KiB per round trip (Haiku #15886). Setting SO_SNDBUF still turns growth off.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 4. unix-stream-full-send

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:unix-stream-full-send?expand=1

Title: unix: complete blocking stream sends, and EPIPE after the peer closed

----
### unix: complete blocking stream sends, and EPIPE after the peer closed

A blocking send on an AF_UNIX stream socket returned as soon as any of
the data fit into the peer's FIFO: a 4 MiB write() returned 65535. POSIX
send() "shall block until space is available", and Linux
(unix_stream_sendmsg(): "while (sent < len)") and FreeBSD
(uipc_sosend_stream_or_seqpacket()) queue all of it before returning,
returning a partial count only on a signal, timeout or error. Programs that
write fixed-size records on blocking sockets lose their framing otherwise.
Send the rest piece by piece in Send(), so that readers, select() and
poll() are notified in between, as before. Non-blocking sends and
SOCK_SEQPACKET are unchanged.

Once the peer had closed the connection, a send failed with ENOTCONN on
an accepted or socketpair() socket, or with EBADF when the peer closed
during a blocked send, and shutdown() failed with EPIPE. A send now fails
with EPIPE, as on Linux and FreeBSD and as POSIX specifies for a
connection-mode socket that is no longer connected; EBADF stays for our
own socket having been closed. shutdown() fails with ENOTCONN, as on
FreeBSD (Linux returns 0); EPIPE is not among its POSIX errors.

Found by stress-ng's sockpair stressor (stress-ng --sockpair 2 --verify):
"socket_pair read error detected, failed to read expected data", then
"write failed ... (Bad file descriptor)" and "shutdown failed ... (Broken
pipe)". It passes with this change.


## How this was tested

stress-ng `sockpair`: fails on stock (laptop and VM 109), passes with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 5. udp-sendto-any

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:udp-sendto-any?expand=1

Title: udp: send to INADDR_ANY as to the loopback address

----
### udp: send to INADDR_ANY as to the loopback address

connect() to INADDR_ANY already connects to the loopback address, but
sendto() with that destination failed with EDESTADDRREQ: the IPv4 layer
treats 0.0.0.0 as no destination. Map it in SendData() the same way, for
a non-zero port; port 0 still fails as before.

Linux does the same: a datagram to 0.0.0.0 goes to the local host
(ip_route_output_key_hash_rcu() uses the source address, or loopback).

Found by stress-ng's udp stressor (stress-ng --udp 1), which sends to
0.0.0.0 and failed with "sendto on port 61440 failed, errno=... (Destination
address required)"; it passes with this change.


## How this was tested

stress-ng `udp`: sendto() to INADDR_ANY failed with EDESTADDRREQ 5/5 on stock, passes with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 6. libroot-abort-reraise

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:libroot-abort-reraise?expand=1

Title: libroot: make abort() terminate even when a SIGABRT handler returns

----
### libroot: make abort() terminate even when a SIGABRT handler returns

abort() raised SIGABRT once and then called exit(EXIT_FAILURE). When a
SIGABRT handler returned, or SIGABRT was blocked or ignored, the process
therefore exited normally with status 1 (and ran atexit handlers and
flushed stdio buffers inherited from its parent, which duplicated a
parent's output after fork()).

POSIX requires abort() to cause abnormal process termination unless
SIGABRT is caught and the handler does not return. Do as FreeBSD's libc
does: unblock SIGABRT and raise it, so an installed handler runs; if that
returns, restore the default action, unblock SIGABRT again and raise it
once more. glibc likewise resets SIGABRT to SIG_DFL and re-raises it.

Found with stress-ng 0.21.04 "sigabrt" ("child did not abort as
expected"), which now passes. Adds abort_signal_test, which checks a
handler that returns, one that restores SIG_DFL, SIGABRT blocked, and
SIGABRT ignored: all four ended with exit status 1 before, and are
terminated by SIGABRT now.


## How this was tested

New `abort_signal_test` (handler that returns, handler that restores SIG_DFL, SIGABRT blocked, SIGABRT ignored): all four terminate with SIGABRT. stress-ng `sigabrt` passes.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 7. kernel-bitmap-highest-set

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-bitmap-highest-set?expand=1

Title: kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

----
### kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

GetHighestSet() walked down the elements with an unsigned index, so
"i >= 0" was always true and "i < 0" never: on a bitmap without any bit
set it read on below fBits[0] until it found a non-zero word. Usually
that returned a wrong index (some heap word before the array); when the
array started a page and the page before it was not mapped, it caused a
kernel page fault.

VMAnonymousCache::SetCanSwapPages() calls it after munlock() clears
pages, to free fNoSwapPages once no page is locked any more, so a
program that unlocked all of its locked memory could panic the kernel:

  PANIC: vm_page_fault: unhandled page fault in kernel space at
    0xffffffffa1b8fff8, ip 0xffffffff8013880c
  BKernel::Bitmap::GetHighestSet const() + 0x1c
  user_set_memory_swappable(void const*, unsigned long, bool) + 0x28d
  ... _kern_munlock (stress-ng)

(fBits started at 0xffffffffa1b90000.) Otherwise the wrong result
kept fNoSwapPages allocated, and the pages it covered unswappable.

Use a signed index. The same code is in Haiku.

Found with stress-ng 0.21.04: running "vm vm-addr vm-segv vma bigheap
brk env madvise" (2 instances, 30 s each) panicked an x86_64 VM in
"madvise" 2 of 2 times; with this change, 2 of 2 runs of the sequence
and further mlock, mlockmany and madvise runs passed without a panic.
BitmapTest gains GetHighestSet() tests for an empty bitmap, one whose
set bits were all cleared, and bits in different elements.


## How this was tested

BitmapTest unit tests (empty, all cleared, multi-element). Was found as a panic in stress-ng `madvise`/`mlock` on VM 108; none since.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 8. kernel-vm-unmap-writeback

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-unmap-writeback?expand=1

Title: kernel/vm: write back only the unmapped area's modified pages

----
### kernel/vm: write back only the unmapped area's modified pages

delete_area() wrote back a non-temporary cache with WriteModified(),
which scans every page of the whole cache and, for each page that is not
in the modified queue, asks the translation map of every one of its
mappings whether it was written (vm_test_map_modification()). With many
mappings of one file that is O(pages * mappings) per munmap(), and
O(n^2) to unmap them all: 32768 shared mappings of one page took 107 s
to munmap() and 104 s when the process exited without unmapping.

UnmapArea() has already moved the area's modified flags into its pages.
So write back only the area's range, and only pages already marked
modified (new markedOnly parameter of
vm_page_write_modified_page_range()). Pages still mapped elsewhere are
written when those mappings go, or by the page writer.

Found with stress-ng 0.21.04 msyncmany/mmapmany (hangs past their 30 s
timeout). With this change the 32768-mapping case takes 0.13 s to
munmap() and 0.2 s on exit. Durability: write through a shared mapping,
munmap(), hard reset: 64 of 64 pages on disk, 3 of 3 runs, the same as
the stock kernel.


## How this was tested

stress-ng `msyncmany`/`mmapmany` hang: a 32768-page msync test went from 107 s to 0.13 s. Durability (data written through a mapping survives unmap + reboot) 3/3. Side effect on the laptop: `/bin/true` x2000 12% faster, as process exit no longer scans whole library file caches.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 9. kernel-file-cache-gap-race

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-file-cache-gap-race?expand=1

Title: file_cache: write the pending gap before waiting for the modified quota

----
### file_cache: write the pending gap before waiting for the modified quota

do_cache_io() collects a run of pages missing from the cache (the gap)
and fills it with satisfy_cache_io() when it reaches a cached page or
the end. Every 32 pages it waits in WaitIfOverQuota() with the cache
unlocked. Meanwhile a page fault through a shared mapping of the same
file can insert a page into that gap; write_to_cache() then inserts a
second page at the same offset:

  PANIC: VMCache::InsertPage(): there's already page 0x... with cache
    offset 14588 in cache 0x...; inserting page 0x...

Write the pages collected so far before unlocking, as is already done
when a cached page ends the gap.

Found with stress-ng 0.21.04 mmaptorture (1 of 12 crashes on a kernel
with the other fixes). Reproducer: shrink and grow a 64 MiB file with
write() while 2 threads fault in a shared mapping of it: the stock
kernel panicked 3 of 3 times (2 VMs) within 200 s; with this change
4 of 4 runs of 110 s (about 3600 rounds each) passed. The quota wait
came with de0a0420a.


## How this was tested

stress-ng `mmaptorture` InsertPage panic. Targeted reproducer: stock panics 3/3, patched 0/4; mmaptorture 12/12 clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 10. kernel-fork-tls-user-memcpy

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-fork-tls-user-memcpy?expand=1

Title: kernel: don't fault on the fork()ed thread's TLS without a handler

----
### kernel: don't fault on the fork()ed thread's TLS without a handler

A fork()ed thread's TLS page is still shared copy-on-write with the
parent. enter_userspace() updated two of its slots by plain stores
between arch_cpu_enable_user_access() and arch_cpu_disable_user_access(),
so if the copy fails because memory is short, the fault is an unhandled
page fault in kernel space and the kernel panics:

  VMAnonymousCache::Fault(): Failed to reserve 4096 bytes of RAM.
  vm_page_fault: vm_soft_fault returned error 'Out of memory' ...
  PANIC: vm_page_fault: unhandled page fault in kernel space at <TLS>
  ... enter_userspace() <- common_thread_entry()

Seen with stress-ng --resources (it fork()s while it exhausts memory).
Use user_memcpy(), as the non-fork path already does: the copy then
fails, enter_userspace() returns B_BAD_ADDRESS, and the child thread
exits instead of taking the system down.


## How this was tested

stress-ng `resources` (fork under memory exhaustion): stock panics 3/4, patched 0/28.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 11. kernel-vfs-publish-vnode-cleanup

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vfs-publish-vnode-cleanup?expand=1

Title: vfs: fix the cleanup when publish_vnode() fails to create sub vnodes

----
### vfs: fix the cleanup when publish_vnode() fails to create sub vnodes

If creating a sub vnode or the special (FIFO) sub node failed,
publish_vnode() walked up from subVolume, the last layer it had tried,
with "while (subVolume->super_volume != volume)". On a volume without
layers, subVolume is the volume itself and its super_volume is NULL, so
the loop dereferenced NULL. That is the case for pipe(): the pipe's node
lives on rootfs, and create_fifo_vnode() fails when memory is short:

  PANIC: vm_page_fault: unhandled page fault in kernel space at 0x18
  publish_vnode() <- rootfs_create_special_node() <- _user_create_pipe()

(0x18 is fs_volume::ops.) With layers, the loop also never deleted the
deepest layer's sub vnode when only the special sub node failed.

Remember the deepest layer whose sub vnode was created, and delete the
sub vnodes from there up to, but not including, the volume.

Seen with stress-ng --resources 8 --fork 8 --vm 2 --vm-bytes 90%.


## How this was tested

stress-ng `resources` panic in pipe() under memory exhaustion: 0/28 with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 12. kernel-mlock-no-file-wiring

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-mlock-no-file-wiring?expand=1

Title: kernel/vm: don't wire a file mapping's pages in mlock() only to fail

----
### kernel/vm: don't wire a file mapping's pages in mlock() only to fail

mlock() and munlock() (user_set_memory_swappable()) wired the whole
range with lock_memory_etc() first and only then looked at the areas'
caches: anything but an anonymous cache fails with EINVAL. For a
MAP_SHARED file mapping that meant faulting in and wiring pages of the
file cache for the duration of a call that was going to fail anyway. A
truncate of the file in that window frees the pages beyond the new end,
and VMCache::_FreePageRange() finds one still wired:

  PANIC: ASSERT FAILED (VMCache.cpp:1147): page->WiredCount() == 0
  VMCache::_FreePageRange() <- VMCache::Resize() <- file_cache_set_size()
  <- _user_write_stat() (ftruncate)

Check the cache types before wiring, and fail with EINVAL without
touching the pages. The check after wiring stays, for areas replaced in
between. (_FreePageRange() has a TODO about temporarily wired pages in
general; this removes the way stress-ng reaches it.)

Found with stress-ng 0.21.04 mmaptorture, which mlock()s single pages
of MAP_SHARED file mappings while it truncates the file: 2 of 9 runs on
a stock kernel with 85c27c4f6 hit the assertion. Reproducer: two threads
mlock()/munlock() pages of a shared file mapping while a third shrinks
and grows the file; the stock kernel panicked 3 of 3 times within 30 s.


## How this was tested

stress-ng `mmaptorture` WiredCount assertion. mlockrace reproducer: stock 3/3 panics, patched 0/4; mmaptorture 12/12.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

## Known limits

The check runs before lock_memory_etc() without holding the address space lock, so a concurrent mmap(MAP_FIXED) from another thread could still briefly wire file pages (then EINVAL and unlock, as before). mlock() of a file mapping still returns EINVAL; Linux and FreeBSD allow it (feature gap).
----

## 13. libroot-brk-foreign-area

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:libroot-brk-foreign-area?expand=1

Title: libroot: don't let brk() and sbrk() resize other areas

----
### libroot: don't let brk() and sbrk() resize other areas

brk() and sbrk() treated every area that directly follows the app's
data segment as part of it: the program break was the end of the last
such area, and moving the break resized or deleted it. An area that is
only adjacent by chance, such as the runtime loader's debug area, the
malloc heap or an mmap() mapping, was therefore resized, handed out as
heap, and resized or deleted again when the break went back down. On
32-bit x86, where the space after the data segment is often taken,
stress-ng's brk stressor fails: after "sbrk(-page)" the last word below
the break no longer holds the value written there ("brk shrink page at
... contains incorrect check value 0x0"). A test that grows and shrinks
the break, as the stressor does, loses data in 1 of 3 runs on x86_gcc2,
once the break reaches the runtime loader's _rld_debug_ area.

Count only the areas that start within the app image's data, as
get_image_info() reports it, which still covers a bss that the runtime
loader put in an area of its own. Growing into an area that is not
part of the data segment now fails with ENOMEM. This drops the use the
file comment allowed, of extending the data segment with create_area().

Linux never moves the break into another mapping (brk() fails if the
new break would overlap one). brk() and sbrk() are no longer in POSIX;
SUSv2 specifies ENOMEM when "the requested change would allocate more
space than allowed".


## How this was tested

stress-ng `brk` (32-bit, x86_gcc2): stock loses data when the break reaches another area (brkcheck 1/3); patched 0/3, sbrk() returns ENOMEM instead. stress-ng brk x3 passes.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 14. kernel-cpu-timer-disarmed

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-cpu-timer-disarmed?expand=1

Title: kernel: report unarmed CPU-time timers as disarmed

----
### kernel: report unarmed CPU-time timers as disarmed

The CPU-time timers (ITIMER_VIRTUAL, ITIMER_PROF and timers on
CLOCK_PROCESS_CPUTIME_ID or a thread's CPU-time clock) took a non-NULL
team or thread as "armed": GetInfo() reported fNextTime minus the
current CPU time whether or not the timer was set. fNextTime starts at
0 and keeps its value after a one-shot timer fired, so a timer that was
never armed, or had expired, read as overdue, which _user_get_timer()
turns into 1 us. getitimer(ITIMER_PROF) on a fresh process returned
it_value = 1 us, and writing that value back with setitimer() armed
the timer: stress-ng's syscall stressor, which does exactly that,
dies of SIGPROF ("terminated on signal 24 'SIGPROF'"); a loop of
getitimer()/setitimer() with the same value does too, at once.
Schedule() had the opposite problem for the old value: it reported the
timer as disarmed whenever its kernel timer was not scheduled, which
for these timers also happens while none of the team's (or the
thread's) threads is running.

Use fNextTime == B_INFINITE_TIMEOUT as "not armed", as Schedule()
already sets for a disarm: initialize it so, set it when a one-shot
timer fires, and test it in GetInfo(), in Schedule() for the old value,
and in TimeWarped().

POSIX.1-2017 getitimer()/timer_gettime(): a disarmed timer reads as
zero, and it_value of a one-shot timer is zero once it has expired.
Linux and FreeBSD return zero for both.


## How this was tested

stress-ng `syscall` (SIGPROF from getitimer on a disarmed timer): laptop stock 0/3, patched 3/3; itimer.c test clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 15. headers-x86-fenv-mxcsr

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:headers-x86-fenv-mxcsr?expand=1

Title: headers: store MXCSR into a 32-bit variable in x86 feclearexcept()

----
### headers: store MXCSR into a 32-bit variable in x86 feclearexcept()

The inline feclearexcept() in the 32-bit x86 <fenv.h> declared the
local it stores the SSE control/status register into as short, but
stmxcsr always writes 32 bits, so every call overwrote 2 bytes of the
caller's stack frame. With the stack protector this aborts: stress-ng's
sigfpe stressor, which calls feclearexcept(FE_ALL_EXCEPT) from its
SIGFPE handler, dies at once in __stack_chk_fail ("Stack overflow
detected! Aborting stress-ng.") on x86_gcc2, and a function that only
calls feclearexcept(FE_ALL_EXCEPT), built with -fstack-protector-all,
aborts on its first return. Without the stack protector the 2 bytes
silently corrupt whatever the compiler put next to the variable.

Declare it uint32_t, as the other functions in this header (int) and
the x86_64 header (uint32_t) already do. FreeBSD, where this header
comes from, uses a 32-bit int too. Code that includes <fenv.h> has to
be rebuilt to pick up the fix.


## How this was tested

stress-ng `sigfpe` (32-bit) stack smash. fenvclear.c: stock aborts with a stack-protector failure, patched clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 16. kernel-vm-reserve-pages-wakeup

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-reserve-pages-wakeup?expand=1

Title: kernel/vm: wake the page daemon before preparing to wait for pages

----
### kernel/vm: wake the page daemon before preparing to wait for pages

reserve_pages() called sPageDaemonCondition.WakeUp() between
thread_prepare_to_block() and thread_block(). WakeUp() locks the
BinarySemaphore's mutex; when the page daemon held it (Wait() and
ClearActivated() take it too), the reserving thread blocked on the mutex,
which used up the wait it had prepared. The mutex hand-off woke it with
B_OK, and the following thread_block() returned at once: the reservation
was unsatisfied and the waiter, a local variable, was still in
sPageReservationWaiters.

With KDEBUG this is "ASSERT FAILED: waiter.requested == waiter.reserved"
in reserve_pages(). Without it, reserve_pages() returns as if the pages
were reserved, and a later wake_up_page_reservation_waiters() writes to
the waiter in a stack frame that no longer exists.

It happens only when memory runs short (the first thread to wait wakes
the daemon). stress-ng --bigheap 2 --timeout 30s on a 2-CPU VM panicked
once in 6 to 8 runs. A debug kernel showed the waiter waking with B_OK,
unsatisfied and still at the head of the list, unblocked from
_mutex_unlock().

Wake the daemon first, still under sPageDeficitLock. That lock order is
safe: the BinarySemaphore's mutex is held only inside its own methods,
which take no other lock. low_resource() stays in the window: with a
relative timeout of 0 it does not wait.


## How this was tested

stress-ng `bigheap`: reserve_pages() ASSERT panic; found with a debug kernel (stale mutex wake-up). Patched: bigheap 10/10 on both VMs, no panic.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 17. vfs-chroot-not-directory

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:vfs-chroot-not-directory?expand=1

Title: vfs: chroot() to something that is not a directory fails with ENOTDIR

----
### vfs: chroot() to something that is not a directory fails with ENOTDIR

_user_change_root() made whatever the path resolved to the new root,
also a regular file or a device node, and returned success. Every
later path lookup in the process then started at that node. POSIX
chroot() fails with [ENOTDIR] when "a component of path names an
existing file that is neither a directory nor a symbolic link to a
directory"; Linux (ksys_chroot() -> d_is_dir() check, -ENOTDIR) and
FreeBSD (kern_chroot() -> change_dir(): "if (vp->v_type != VDIR)
return (ENOTDIR)") check the type, as chdir() (set_cwd()) here does.

Found with stress-ng 0.21.04 chroot ("chroot(<file>), expected ENOTDIR,
got instead errno=0").


## How this was tested

stress-ng `chroot`: chroot() to a regular file now fails with ENOTDIR (POSIX, Linux).

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 18. kernel-fifo-serialize-readers

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-fifo-serialize-readers?expand=1

Title: kernel/fifo: really serialize readers

----
### kernel/fifo: really serialize readers

fifo_read() queues a ReadRequest, and ReadDataFromBuffer() is meant to
let only the first request in the queue read, because
RingBuffer::Read() takes no lock and supports a single reader only.
But a ReadRequest starts out notified, so for a request that is not
first WaitForReadRequest() returned B_OK at once, and the reader went
on to read alongside the first one.

Two concurrent RingBuffer::Read()s can corrupt the buffer: a reader
that sampled fWriteHead before another reader consumed data and a
writer added more sees fReadHead past its readEnd, takes that for a
wrap-around, and moves fReadHead over bytes nobody has written. It also
moved the read head by the requested length, not by the bytes it
found readable. Readers then get data shifted from the record
boundaries, though each write of at most PIPE_BUF bytes went in
atomically.

stress-ng --pipeherd 4 --verify (many processes passing one 12- or
16-byte record around one pipe) fails its check 6 of 10 runs on a
2-CPU VM: "verification check failed, got 0x16f2d967, expected
0x16f2d95f", i.e. the check field holds counter bytes.

POSIX requires writes of up to PIPE_BUF bytes to be atomic (write(),
"Write requests of {PIPE_BUF} bytes or less shall not be interleaved
with data from other processes"); Linux (pipe->mutex) and the BSDs
(PIPE_LOCK) serialize readers of a pipe.

Wait until the request is first: clear the notified flag and check
again before waiting, so the notification sent to the new first
request (NotifyReadDone(), NotifyBytesWritten()) is not missed. Check
under fReadRequestsLock. And advance the read head by the bytes
actually read. NotifyReadDone() now always notifies the next request,
which becomes first: before, it did so only if data was left, and a
reader that now waits for its turn would sleep through end-of-file
when the last writer had closed.


## How this was tested

stress-ng `pipeherd` (32-bit, VM 109): stock 6/10 runs fail verification, patched 0/10; pipe, fifo, sigpipe, pipeherd x3 pass.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 19. vfs-dup-closed-descriptor

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:vfs-dup-closed-descriptor?expand=1

Title: vfs: don't let dup() reopen a descriptor that was closed meanwhile

----
### vfs: don't let dup() reopen a descriptor that was closed meanwhile

dup(), fcntl(F_DUPFD) and dup_foreign_fd() look a descriptor up with
get_fd(), drop the I/O context lock, and insert it into a new slot with
new_fd(), which increments its open count. If another thread close()s
the old FD in between, the open count drops to 0 and the close hook
runs; new_fd() then raised the count to 1 again and published the
closed descriptor. Closing the new FD ran the close hook a second time.

For a raw IPv4 or IPv6 socket that is
"ASSERT FAILED (DoublyLinkedList.h): fFirst != NULL && fLast != NULL
..." in ipv4_close()/ipv6_close(): the second close removes the raw
socket from sRawSockets again (the first close already deleted it).
For a file, the file system's close hook is called twice for one
cookie.

Found with the stress-ng close stressor (once its own stack overflow is
fixed), which dup()s the FD it races close() on from several threads:
on a 2-CPU VM, 3 panics in 10 runs of --close 2. A debug check in
close_fd() saw the close hook of one descriptor run twice in every run,
within seconds.

POSIX dup() returns a new FD for the same open file description, and
fails with EBADF if fildes is not a valid open file descriptor: a dup()
racing with close() may fail, but must not hand out a closed
description. Linux installs a new reference to the struct file, which
is released only when the last reference goes (fget()/fd_install());
FreeBSD's dup does the same with its file references (fhold()).

Insert duplicates with dup_fd_etc(), which increments the open count
only while it is not 0, and fails with B_FILE_ERROR otherwise. dup2()
already looks up and inserts under one lock.


## How this was tested

stress-ng `close`: stock VM 108 panicked 3/10 (ipv4 raw close twice, after dup() of a descriptor being closed); patched 0/20; dup, fcntl, pipeherd pass.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## 20. kernel-vm-mlock-wired-range-race

Link: https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-mlock-wired-range-race?expand=1

Title: kernel/vm: don't let unlock_memory_etc() take a range still being wired

----
### kernel/vm: don't let unlock_memory_etc() take a range still being wired

unlock_memory_etc() finds the wired range to remove by base, size and
writable alone (VMArea::Unwire(base, size, writable)). lock_memory_etc()
adds its range before it wires the pages and drops all locks whenever it
has to fault a page in. If another thread calls unlock_memory_etc() for
the same range meanwhile, it can take the first thread's range instead
of its own: it removes it, sets range->area to NULL and frees it. The
first thread then reads range->area after vm_soft_fault() and panics in
vm_area_get_locked_cache() (NULL on x86_64, freed memory on x86), and
the second thread's own range stays on the area for good, so a later
munmap() of the range waits forever.

mlock() and munlock() both go through user_set_memory_swappable(), which
calls lock_memory_etc() and unlock_memory_etc() for the range, so two
threads that mlock()/munlock() the same pages while they are not mapped
are enough. stress-ng --madvise does this (with MADV_FREE dropping the
pages) and panics within seconds:

  PANIC: vm_page_fault: unhandled page fault in kernel space at 0x50
    vm_area_get_locked_cache + 0x30
    lock_memory_etc + 0x3dd
    user_set_memory_swappable + 0x175

Mark a range as being wired while lock_memory_etc() walks its pages, and
make Unwire(base, size, writable) skip such ranges. A caller of
unlock_memory_etc() always balances a completed lock_memory_etc(), so a
complete matching range always exists, and complete ranges with the same
attributes are interchangeable.

POSIX mlock()/munlock() locks do not nest and munlock() unlocks the range
whatever other threads do; concurrent calls on one range must not crash.
Linux keeps no per-call range (VM_LOCKED on the VMA, under mmap_lock).
FreeBSD's vm_map_wire() marks the entries MAP_ENTRY_IN_TRANSITION while
it faults pages in, and vm_map_unwire() waits for or skips such entries,
the same idea as here.


## How this was tested

stress-ng `madvise` panic (vm_area_get_locked_cache on a freed range). New mlockrace reproducer (4 threads mlock/munlock, 1 thread madvise MADV_FREE): stock panics in run 1; patched mlockrace x10, madvise 10/10, mlock 3/3 clean on VM 108; D (VM/memory) category clean on VM 109.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.
----

## close-fds-heap

Link: https://github.com/ColinIanKing/stress-ng/compare/master...Coldfirex:stress-ng:close-fds-heap?expand=1

Title: stress-close: allocate the fds array instead of using the stack

----
stress_close_func() runs in a pthread created with default attributes
but kept int fds[MAX_CLOSE_FDS] on its stack: 256 KiB, plus the rest
of the frame. That is more than the default pthread stack on some
systems (musl: 128 KiB; Haiku: 256 KiB), so the thread overflows its
stack and the stressor dies with SIGSEGV even with the default
--close-fds 8.

Allocate the array once, sized for the number of fds actually used,
and free it when the thread finishes.


## How this was tested

RenkuOS (Haiku-based, 256 KiB default pthread stack), x86_64 VM, `stress-ng --close 2 --timeout 30s --verify` x10:

| | default --close-fds | --close-fds 65536 |
|---|---|---|
| master | 0/10 pass (SIGSEGV) | 0/10 pass |
| master + this | 10/10 pass | 10/10 pass |
----
