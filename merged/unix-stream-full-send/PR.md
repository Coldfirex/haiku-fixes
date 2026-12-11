# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: unix: complete blocking stream sends, and EPIPE after the peer closed

Target: RenkuOS/Source `main`. 1 commit(s), 2 files changed, 60 insertions(+), 1 deletion(-).
Branch: Coldfirex/Source `unix-stream-full-send`. Part of the stress-ng batch.

### unix: complete blocking stream sends, and EPIPE after the peer closed

A blocking send on an AF_UNIX stream socket returned as soon as any of the data fit into the peer's FIFO: a 4 MiB write() returned 65535. POSIX send() "shall block until space is available", and Linux (unix_stream_sendmsg(): "while (sent < len)") and FreeBSD (uipc_sosend_stream_or_seqpacket()) queue all of it before returning, returning a partial count only on a signal, timeout or error. Programs that write fixed-size records on blocking sockets lose their framing otherwise. Send the rest piece by piece in Send(), so that readers, select() and poll() are notified in between, as before. Non-blocking sends and SOCK_SEQPACKET are unchanged.

Once the peer had closed the connection, a send failed with ENOTCONN on an accepted or socketpair() socket, or with EBADF when the peer closed during a blocked send, and shutdown() failed with EPIPE. A send now fails with EPIPE, as on Linux and FreeBSD and as POSIX specifies for a connection-mode socket that is no longer connected; EBADF stays for our own socket having been closed. shutdown() fails with ENOTCONN, as on FreeBSD (Linux returns 0); EPIPE is not among its POSIX errors.

Found by stress-ng's sockpair stressor (stress-ng --sockpair 2 --verify): "socket_pair read error detected, failed to read expected data", then "write failed ... (Bad file descriptor)" and "shutdown failed ... (Broken pipe)". It passes with this change.


## How this was tested

stress-ng `sockpair`: fails on stock (laptop and VM 109), passes with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
