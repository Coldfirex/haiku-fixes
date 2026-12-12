# libnetservices2: use the standard base64 alphabet for Basic auth

`encode_to_base64()`, which builds the Basic `Authorization` header in libnetservices2, has the same two bugs as the legacy `BHttpAuthentication::Base64Encode()`:

- it uses the URL-safe alphabet (`-_` instead of `+/`, RFC 4648 §4; RFC 7617 §2 uses the standard one), so `u:\xfb\xff` was sent as `dTr7_w==` instead of `dTr7/w==` and rejected;
- it keeps the remaining length in an `int8`, so input of 257 bytes or more could get `=` padding in the middle (when the length left was 1 or 2 more than a multiple of 256).

This change fixes both, as in the legacy kit (separate PR). Haiku has the same code. libnetservices2 has no in-tree users yet; apps link it statically, so they need a rebuild to pick this up.

## Revert plan

One commit in src/kits/network/libnetservices2/NetServicesMisc.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1. `b64auth` sends a request with `SetAuthentication({"u", "\xfb\xff"})` and records the header the server got. `b64` calls `encode_to_base64()` directly. libnetservices2 was built from main f3139561f5, with and without this change:

| | main | this change |
|---|---|---|
| header sent (b64auth) | `Basic dTr7_w==` | `Basic dTr7/w==` |
| `~~~`, `u:\xfb\xff` | `fn5-`, `dTr7_w==` | `fn5+`, `dTr7/w==` |
| 257 bytes | first `=` at 2 | first `=` at 343 (correct) |

Same results on x86 and x86_64 (gcc 15, VMs); libnetservices2 needs C++17 and is not built with gcc2. The whole libnetservices2 suite (15 tests) was run before and after. Only these lines changed.

Assisted-by: Claude Opus 5.5
