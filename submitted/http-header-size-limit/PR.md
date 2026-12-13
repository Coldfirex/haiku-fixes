# libnetservices: limit the size of HTTP response headers

`BHttpRequest` kept reading until a response's header section ended, with no limit. A server could keep sending header fields, or a single line with no end, and the client buffered all of it and kept every field in memory.

This change stops the request with `B_BAD_DATA` once more than 256 KiB has arrived and the header section has still not ended. Real responses stay far below that. The check comes after the data is parsed, so body bytes that arrive with the end of the header section are not counted against the limit.
 libnetservices2 already limits each header line to 64 KiB.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/HttpRequest.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest bigheader`) runs against a local server that sends:
- about 100 KiB of header fields followed by a body (this must still work);
- about 400 KiB of fields that never end;
- 400 KiB in one line with no line end.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds:
- The 100 KiB response gives status 200, 1001 fields and the 2-byte body, with and without this change.
- With main, the 400 KiB of fields was read to the end and completed "without error", with no fields and no body. The 400 KiB line ran until the request timed out.
- With this change both stop with `B_BAD_DATA`.


**After review**, retested with `sktest bigheader` on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108), with the new `/edge` case you described: a header section 100 bytes under 256 KiB, sent so that the read that ends it also holds body bytes past 256 KiB. Same results on all three:

| Response | main | this commit |
|---|---|---|
| 1000 fields (100 KiB), then a body | ok | ok |
| `/edge` | ok, 8000-byte body | ok, 8000-byte body |
| 400 KiB of fields with no end, then close | "No error", 0 fields | `B_BAD_DATA` |
| 400 KiB with no line end | times out | `B_BAD_DATA` |

Assisted-by: Claude Opus 5.5

