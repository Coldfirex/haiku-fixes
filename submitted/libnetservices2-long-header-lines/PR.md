# libnetservices2: allow header lines longer than 8 KiB

Each `BHttpSession` request uses a buffer with a fixed capacity of 8 KiB.

When receiving, a status or header line is parsed only once all of it is in the buffer. A line longer than the free space can never fit. The next read then asks for 0 bytes and gets 0, which is taken for the end of the connection. The request fails with "Response did not include a complete header section". Long `Content-Security-Policy` and `Set-Cookie` lines do occur. `kMaxHeaderLineSize` (64 KiB) was defined in HttpSession.cpp for this, but it is never used.

When sending, request headers longer than 8 KiB fail with "No capacity left in buffer to append data". A long URL is enough to cause this.

With this change, when the status line or fields are being received and the buffer is full without a complete line, the buffer doubles, up to `kMaxHeaderLineSize`. A longer line fails the request with "A status or header line is too long". The request headers grow the buffer as needed, also by doubling it, since
 they come from the application itself. RFC 9110 section 5.4 sets no limit on field length and lets a recipient refuse fields it finds too long.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2 (HttpBuffer.cpp, HttpBuffer.h, HttpSession.cpp): `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `longheader`: a response with one 9000-byte header line. With main, the request failed with "Response did not include a complete header section". With this change it ends with status 200 and the body `ok`. Same on both builds.

- `longurl`: a request with a 9000-byte path. With main, the request failed with "No capacity left in buffer to append data". With this change it is sent and ends with status 200. Same on both builds.


The whole `nstest` suite (23 tests) was also run on both builds with every libnetservices2 fix from this audit applied together. Each difference from main was the one a fix is for. The tests that no fix targets (`slowupload`, `authsame`, `stall`, `bigzip`, `locale`, `chunkcl`) gave the same results as on main.


**After review**, retested with `nstest longheader`, a response with a header line longer than the buffer. libnetservices2 was built from main f3139561f5, and from main with all 14 open libnetservices2 branches merged (including the updated commit), on x86 (VM 109) and x86_64 (VM 108); libnetservices2 needs C++17, so there is no x86_gcc2 build. Same results on both:

- main: the request fails with a protocol error.
- with the change: 200 OK and the full body.

Assisted-by: Claude Opus 5.5

