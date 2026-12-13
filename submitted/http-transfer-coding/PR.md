# libnetservices: read transfer and content codings as lists

`BHttpRequest` compared the `Transfer-Encoding` and `Content-Encoding` fields with `chunked` and `gzip` as whole, case-sensitive strings. But coding names are case-insensitive, and each field is a comma-separated list (RFC 9110 sections 5.3 and 8.4.1, RFC 9112 section 7). So:

- `Chunked` or `identity, chunked` was not seen as chunked, and the chunk sizes ended up in the downloaded data.
- `GZIP` and `x-gzip` were left compressed. RFC 9110 section 8.4.1.3 says to treat `x-gzip` as gzip.

There was a second problem. When a response had both `Transfer-Encoding` and `Content-Length`, the body ended after Content-Length bytes of chunk data. RFC 9112 section 6.3 says Content-Length is to be ignored in that case. So a server or proxy that sends both could cut the body short.

This change reads both fields as lists of lower-cased codings:
- The body is chunked if `chunked` is the last transfer coding.
- A single content coding of gzip, x-gzip or deflate is undone.
- Content-Length is ignored when there is a Transfer-Encoding.

curl does the same. RenkuOS #879 made the matching change in libnetservices2.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/HttpRequest.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest tecase`) runs a local server that answers "hello world" in six ways:
- plain;
- `Transfer-Encoding: Chunked`;
- chunked with `Content-Length: 3`;
- `Transfer-Encoding: identity, chunked`;
- `Content-Encoding: GZIP`;
- `Content-Encoding: x-gzip`.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds. With main, the `Chunked` and `identity, chunked` replies came back with the chunk framing still in the body (26 bytes). The gzip replies came back as raw gzip data. With this change all six give `hello world`. The plain and `Content-Length: 3` cases were already right and are unchanged.


The existing chunked tests (complete and truncated responses) give the same results as before.

Assisted-by: Claude Opus 5.5
