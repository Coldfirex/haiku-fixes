# libnetservices: use the standard base64 alphabet for Basic auth

`BHttpAuthentication::Base64Encode()` used the URL-safe base64 alphabet (`-` and `_` for 62 and 63) instead of the standard one (`+` and `/`, RFC 4648 §4), which Basic authentication uses (RFC 7617 §2). Credentials whose encoding contains those two characters were sent wrong, and the server rejected them: `u:\xfb\xff` became `dTr7_w==` instead of `dTr7/w==`. curl, browsers and every server use the standard alphabet.

The remaining length was kept in an `int8`, so input of 257 bytes or more could get `=` padding in the middle of the output, whenever the length left was 1 or 2 more than a multiple of 256 (for 257 bytes, the first `=` was at position 2). This change uses an `int32`.

`Base64Decode()` shares the alphabet. It now also returns an empty string for a character outside the alphabet, as it already did for a length that isn't a multiple of 4. Before, it decoded the -1 from `FindFirst()` as data. Nothing in the tree calls it.

Haiku has the same code. libnetservices2 has the same bug in `encode_to_base64()`; that's fixed in a separate PR.

## Revert plan

One commit in src/kits/network/libnetservices/HttpAuthentication.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest b64`) encodes `~~~`, `u:\xfb\xff` and `Aladdin:open sesame` (the RFC 7617 example), and 257 bytes. It also round-trips 300 inputs of 0 to 299 bytes through `Base64Encode()` and `Base64Decode()`. libnetservices was built from main f3139561f5, with and without this change:

| | main | this change |
|---|---|---|
| `~~~`, `u:\xfb\xff` | `fn5-`, `dTr7_w==` | `fn5+`, `dTr7/w==` |
| `Aladdin:open sesame` | `QWxhZGRpbjpvcGVuIHNlc2FtZQ==` | same |
| 257 bytes | first `=` at 2 | first `=` at 343 (correct) |
| round trip, 0-299 bytes | 28 failed (from 257) | 0 failed |

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs. The rest of the same suite was run before and after: 15 other tests (URL parsing, cookies, auth, redirects, chunked, upload) and 2 runs under the guarded heap. Nothing else changed.

Assisted-by: Claude Opus 5.5
