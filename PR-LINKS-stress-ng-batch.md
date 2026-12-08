# stress-ng batch: open these PRs (2026-12-08)

Branches pushed to Coldfirex/Source, rebased on RenkuOS main 398eb8004. Text for each: <folder>/PR.md. Open pty before tty (tty is stacked on it).

1. [pty-open-not-session-leader](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:pty-open-not-session-leader?expand=1) -- pty: let a process that is not a session leader open a pty follower
2. [tty-tcdrain-break](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:tty-tcdrain-break?expand=1) -- tty: make tcdrain() not set a break, and tcsendbreak() send one (stacked on 1)
3. [tcp-send-autosize](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:tcp-send-autosize?expand=1) -- tcp: grow the send buffer with the connection
4. [unix-stream-full-send](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:unix-stream-full-send?expand=1) -- unix: complete blocking stream sends, and EPIPE after the peer closed
5. [udp-sendto-any](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:udp-sendto-any?expand=1) -- udp: send to INADDR_ANY as to the loopback address
6. [libroot-abort-reraise](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:libroot-abort-reraise?expand=1) -- libroot: make abort() terminate even when a SIGABRT handler returns
7. [kernel-bitmap-highest-set](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-bitmap-highest-set?expand=1) -- kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set
8. [kernel-vm-unmap-writeback](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-unmap-writeback?expand=1) -- kernel/vm: write back only the unmapped area's modified pages
9. [kernel-file-cache-gap-race](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-file-cache-gap-race?expand=1) -- file_cache: write the pending gap before waiting for the modified quota
10. [kernel-fork-tls-user-memcpy](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-fork-tls-user-memcpy?expand=1) -- kernel: don't fault on the fork()ed thread's TLS without a handler
11. [kernel-vfs-publish-vnode-cleanup](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vfs-publish-vnode-cleanup?expand=1) -- vfs: fix the cleanup when publish_vnode() fails to create sub vnodes
12. [kernel-mlock-no-file-wiring](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-mlock-no-file-wiring?expand=1) -- kernel/vm: don't wire a file mapping's pages in mlock() only to fail
13. [libroot-brk-foreign-area](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:libroot-brk-foreign-area?expand=1) -- libroot: don't let brk() and sbrk() resize other areas
14. [kernel-cpu-timer-disarmed](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-cpu-timer-disarmed?expand=1) -- kernel: report unarmed CPU-time timers as disarmed
15. [headers-x86-fenv-mxcsr](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:headers-x86-fenv-mxcsr?expand=1) -- headers: store MXCSR into a 32-bit variable in x86 feclearexcept()
16. [kernel-vm-reserve-pages-wakeup](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-reserve-pages-wakeup?expand=1) -- kernel/vm: wake the page daemon before preparing to wait for pages
17. [vfs-chroot-not-directory](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:vfs-chroot-not-directory?expand=1) -- vfs: chroot() to something that is not a directory fails with ENOTDIR
18. [kernel-fifo-serialize-readers](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-fifo-serialize-readers?expand=1) -- kernel/fifo: really serialize readers
19. [vfs-dup-closed-descriptor](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:vfs-dup-closed-descriptor?expand=1) -- vfs: don't let dup() reopen a descriptor that was closed meanwhile
20. [kernel-vm-mlock-wired-range-race](https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:kernel-vm-mlock-wired-range-race?expand=1) -- kernel/vm: don't let unlock_memory_etc() take a range still being wired

stress-ng: [close-fds-heap](https://github.com/ColinIanKing/stress-ng/compare/master...Coldfirex:stress-ng:close-fds-heap?expand=1) -- text: stress-ng-close-fds-heap/PR.md
