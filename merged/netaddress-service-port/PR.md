# libnetapi: use the service's port in host byte order in BNetAddress

`BNetAddress::SetTo(host, protocol, service)` passes the service entry's `s_port` to `SetTo(host, port)`. `s_port` is in network byte order (POSIX `getservbyname()`), but `SetTo(host, port)` takes a port in host byte order and converts it with `htons()`. On little-endian machines the byte order is swapped twice, so "ftp" became port 5376 instead of 21.

CodyCam is the only user in the tree. Its FTP upload calls `SetTo(server, "tcp", "ftp")`, so it could not connect to any FTP server.

The fix converts the port with `ntohs()`, as `NetworkSettings` already does with `s_port`. It also adds a check of the service form to `NetAddressTest`.

## Revert plan

Revert this commit. Only callers of the service form are affected, and in the tree that is CodyCam's FTP upload.

## How this was tested

Tested on an x86_64 VM by linking stock and fixed `NetAddress.cpp` into two programs:

| Test | main | this branch |
|---|---|---|
| CodyCam's FtpClient (built outside CodyCam), fake FTP server on port 21 | `Connect` fails | `Connect` succeeds; login, CWD, TYPE, PASV go through |
| Same, fake FTP server on port 5376 (21 byte-swapped) | `Connect` succeeds | `Connect` fails |
| `NetAddressTest` with the new check | "expected port 21 - got 5376" | "Everything went fine." |

`NetAddressTest` stops at its first check on 64-bit builds, before and after this change: it expects `sizeof(BNetAddress)` to be 52, the 32-bit size, and it is 56. The table's `NetAddressTest` row was run with that size check removed. Fixing the size check is left for a separate change.

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
