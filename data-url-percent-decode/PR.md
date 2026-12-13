# libnetservices: percent-decode data: URLs

The data of a data: URL is percent-encoded (RFC 2397 section 2), so `data:,A%20brief%20note` means "A brief note".

`BDataRequest` used to decode it. 1d242620b4 ("BUrl: rework handling of URL encoding") removed its `fUrl.UrlDecode()` call, and since then it has delivered the escapes as they are. The in-tree DataTest checks for this in SimpleTest and UrlDecodeTest. Those tests then failed, and 63ad603268 ("Disable flaky/failing tests") turned them off.

This change decodes the data again, before base64 decoding, as browsers do (the WHATWG data: URL processor). It decodes strictly, so `+` stays `+`: it is part of base64, and it means a space only in forms. It also turns SimpleTest and UrlDecodeTest back on.

Haiku has the same code, and the same two tests are turned off there.

## Revert plan

One commit: 4 lines in src/kits/network/libnetservices/DataRequest.cpp plus the two re-enabled tests in src/tests/kits/net/service/DataTest.cpp. `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest datatest`) runs every DataTest case, including SimpleTest and UrlDecodeTest. It also runs three new ones: base64 with `%3D` padding, a `%00` byte, and a `+`. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). RESULT_DATATEST

Assisted-by: Claude Opus 5.5
