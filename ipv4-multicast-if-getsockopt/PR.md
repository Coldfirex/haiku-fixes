ipv4: read the IP_MULTICAST_IF address under the groups lock

`setsockopt(IP_MULTICAST_IF)` frees the socket's previous multicast interface address with `sMulticastGroupsLock` held, but `getsockopt(IP_MULTICAST_IF)` read the pointer without the lock. A `getsockopt()` that races a `setsockopt()` on the same socket copies freed kernel memory to userland. The socket layer does not serialize option calls on one socket.

The address is now copied under the lock, and copied to userland after unlocking, so a page fault never happens with the lock held.

The send path reads the same pointer without the lock too; #1112 fixes that part (it applies together with this change in either order). IPv6 has the same problem in `setsockopt()` and `ipv6_send_data()`, which issue #1142 covers. Haiku has the same code.

## Known limits

Reads of this option now take the global `sMulticastGroupsLock`, like `setsockopt()` already did. In a test loop of 3 threads reading and 1 thread setting the option, throughput drops from about 165 million to 1.9 million reads in 30 seconds. Programs read this option rarely.

## Revert plan

One commit, `src/add-ons/kernel/network/protocols/ipv4/ipv4.cpp`: `git revert` it. Nothing depends on it. `getsockopt()` can then return freed memory again.

## How this was tested

A test program sets `IP_MULTICAST_IF` to the machine's address and back to `INADDR_ANY` in one thread while 3 threads read it with `getsockopt()`. Every value read must be one of the two. The kernel fills freed memory with `0xdeadbeef`, so a read of freed memory shows up as `239.190.173.222`.

x86_64 VM, 30 second runs:

| | runs | values read from freed memory |
|---|---|---|
| installed release (stock modules) | 3 | about 10 M of 150 M reads, in every run |
| main's network modules | 4 | 7.8 M to 8.9 M in every run |
| main's network modules with this change | 4 | 0 |

No panics in any run. x86_gcc2: the ipv4 module builds with gcc 2.95.3, no warnings.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Assisted-by: Claude Opus 5.5
