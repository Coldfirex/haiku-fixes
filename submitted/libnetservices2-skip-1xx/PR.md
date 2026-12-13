# libnetservices2: skip interim 1xx responses

`BHttpSession` takes the first status line it receives as the response. A server may send interim responses, such as 100 Continue or 103 Early Hints, before the final one. With a 103 and no Content-Length, the result is status 103, and the whole real response, status line and fields included, becomes its body. RFC 9110 section 15.2: a client "MUST be able to parse one or more 1xx responses received prior to a final response". The parser had a TODO for this.

With this change, once the fields of a 1xx response have been parsed, the parser expects a status line again. The session drops those fields and goes on to parse the final response, which may already be in the buffer. Listeners are not told about the interim status. `ResponseStarted` is sent once per response. Before, it was sent whenever the buffer held only the bytes of the latest read, which would also be true for a final response that arrives in a later read than the interim one.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2 (HttpParser.cpp, HttpSession.cpp): `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `early103`: a 103 Early Hints response, then a 200 with a body, in one write. With main, the result was status 103, and the 200 response, headers and all, came back as the body. With this change the result is status 200 with the body `ok`. Same on both builds.

- `late103`: the same, with the 200 sent 300 ms after the 103, so it arrives in a later read. The same as `early103`, with and without this change, on both builds.


The whole `nstest` suite (23 tests) was also run on both builds with every libnetservices2 fix from this audit applied together. Each difference from main was the one a fix is for. The tests that no fix targets (`slowupload`, `authsame`, `stall`, `bigzip`, `locale`, `chunkcl`) gave the same results as on main.


Assisted-by: Claude Opus 5.5
