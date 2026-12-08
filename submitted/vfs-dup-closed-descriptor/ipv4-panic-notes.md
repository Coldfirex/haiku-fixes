# Open: PANIC in ipv4_close() (raw socket list) -- found 2026-12-08 with the patched stress-ng close stressor

Stock VM 108 (2027-1): stress-ng master + close-fds-heap patch, `--close 2` (default fds): kernel panic
"ASSERT FAILED (DoublyLinkedList.h:513): fFirst != NULL && fLast != NULL && (fFirst != fLast || element == fFirst)"
<- ipv4_close() + 0x7a <- close_fd_index <- syscall. stress-close creates sockets of every domain/type including
SOCK_RAW (as root) and closes them from several threads (close, close_range, dup'd fds).
ipv4_close() reads protocol->raw before taking sRawSocketsLock: two closers of the same protocol would both Remove().
Who can call close twice for one socket is not known yet. Evidence: t15585/closefix/hang1/previous_syslog.txt.
Rate run: rawpanic.sh (VM 108, snapshot). Upstream main has the same ipv4_close().
