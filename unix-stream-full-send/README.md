# unix: complete blocking stream sends, and EPIPE after the peer closed

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## unix: complete blocking stream sends, and EPIPE after the peer closed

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


