# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: udp: send to INADDR_ANY as to the loopback address

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 8 insertions(+).
Branch: Coldfirex/Source `udp-sendto-any`. Part of the stress-ng batch.

### udp: send to INADDR_ANY as to the loopback address

connect() to INADDR_ANY already connects to the loopback address, but sendto() with that destination failed with EDESTADDRREQ: the IPv4 layer treats 0.0.0.0 as no destination. Map it in SendData() the same way, for a non-zero port; port 0 still fails as before.

Linux does the same: a datagram to 0.0.0.0 goes to the local host (ip_route_output_key_hash_rcu() uses the source address, or loopback).

Found by stress-ng's udp stressor (stress-ng --udp 1), which sends to 0.0.0.0 and failed with "sendto on port 61440 failed, errno=... (Destination address required)"; it passes with this change.


## How this was tested

stress-ng `udp`: sendto() to INADDR_ANY failed with EDESTADDRREQ 5/5 on stock, passes with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
