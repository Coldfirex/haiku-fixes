# udp: send to INADDR_ANY as to the loopback address

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## udp: send to INADDR_ANY as to the loopback address

connect() to INADDR_ANY already connects to the loopback address, but
sendto() with that destination failed with EDESTADDRREQ: the IPv4 layer
treats 0.0.0.0 as no destination. Map it in SendData() the same way, for
a non-zero port; port 0 still fails as before.

Linux does the same: a datagram to 0.0.0.0 goes to the local host
(ip_route_output_key_hash_rcu() uses the source address, or loopback).

Found by stress-ng's udp stressor (stress-ng --udp 1), which sends to
0.0.0.0 and failed with "sendto on port 61440 failed, errno=... (Destination
address required)"; it passes with this change.


