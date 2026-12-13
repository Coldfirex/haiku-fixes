# libnetservices2: parse and format HTTP dates in the POSIX locale

HTTP dates use English day and month names (RFC 9110 section 5.6.7). But `BHttpTime` ran `strptime()` and `strftime()` in the current locale. After `setlocale(LC_ALL, "de_DE.UTF-8")`, `parse_http_time()` threw on `Sun, 06 Nov 1994 08:49:37 GMT`, and `format_http_time()` wrote German names. The legacy `BHttpTime` avoids this by switching the whole team to the POSIX locale with `setlocale()` around these calls.

This change switches only the calling thread to the POSIX locale, with `uselocale()`, while `BHttpTime` parses or formats. Other threads are not affected.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices2/HttpTime.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest locale`) parses `Sun, 06 Nov 1994 08:49:37 GMT` and formats a fixed date under the C, de_DE.UTF-8 and fr_FR.UTF-8 locales. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, VM) and x86_64 (gcc 15, VM); gcc 2 cannot build libnetservices2. RESULT_LOCALE

Assisted-by: Claude Opus 5.5
