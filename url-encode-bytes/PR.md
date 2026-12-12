# BUrl: percent-encode every byte as two hex digits

`BUrl::UrlEncode()` printed each byte with `"%X"` from a signed `char`. So bytes of 0x80 and above came out as `%FFFF` (the sign-extended value, cut to fit the buffer), and bytes below 0x10 came out as a single digit (`%A` for a newline). UTF-8 text could not be encoded: `"a\xc3\xa9\n"` became `a%FFFF%FFFF%A` instead of `a%C3%A9%0A`, and the result didn't decode back.

This change prints the byte as unsigned with `"%02X"` (RFC 3986 §2.1: two hex digits, upper case). It also checks for unreserved characters by ASCII range instead of with `isalnum()`. That function takes an `int`, is called here with a signed `char`, and depends on the locale, while RFC 3986 §2.3 allows only ASCII letters and digits. curl (`curl_easy_escape`) and Python (`urllib.parse.quote`) encode the same way.

In the tree, `UrlEncode()` is used by the legacy `BHttpForm` for `application/x-www-form-urlencoded` bodies, so form fields with non-ASCII text were sent wrong. Haiku has the same code.

## Revert plan

One commit in src/kits/support/Url.cpp: `git revert` it. Nothing depends on it. After a revert, non-ASCII and control bytes are encoded wrong again.

## How this was tested

The installed libbe has an older `BUrl` layout than main, so a test program (`urltest`) was built together with main's Url.h and either main's Url.cpp or this commit's. It encodes `"a\xc3\xa9\n"`, checks `+` for space (non-strict) and `/` kept in directory mode, and encodes every byte from 1 to 255. Each result must be an unreserved ASCII character or `%` plus two upper-case hex digits, and must decode back with `UrlDecode()`.

| | main f3139561f5 | this change |
|---|---|---|
| `"a\xc3\xa9\n"` | `a%FFFF%FFFF%A` | `a%C3%A9%0A` |
| bytes 1-255 | 874 bytes, 8 bad sequences, does not decode back | 633 bytes, 0 bad, decodes back |
| space (non-strict), `/` (directory) | `a+b%2Fc`, `a%20b/c` | same |

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 (gcc 15) and x86_64 (gcc 15), on VMs.

Assisted-by: Claude Opus 5.5
