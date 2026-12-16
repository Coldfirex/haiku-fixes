# libnetservices: return cookie expiration dates in UTC

`BNetworkCookie` keeps its expiration date as a UTC `BDateTime`: it is set with `BDateTime::SetTime_t()`, which does plain UTC arithmetic, or from a parsed GMT date. `ExpirationDate()` converted it back with `BDateTime::Time_t()`, which uses `mktime()` and so treats it as local time. Outside UTC, the result was off by the UTC offset.

The cookie jar saves `ExpirationDate()` and loads it back with `SetExpirationDate()`. So on every save and load, it also moved each saved cookie's expiration by the offset.

This change counts the seconds from the epoch in UTC instead. `BDateTime` itself is left alone. A session cookie (no valid date) and a date before 1970 still give -1, as before. On x86, where `time_t` has 32 bits, a date after 2038 gives the largest `time_t` instead of wrapping to a negative value.

CookieTest compared `ExpirationDate()` with `Time_t()`, which is local time, so with this change it would fail outside UTC. It now compares the dates in UTC, and a new `ExpirationDateTest` checks a session cookie, a date read in another time zone and a date after 2038.


Haiku has the same code.

## Revert plan

One commit: `git revert` it. It touches src/kits/network/libnetservices/NetworkCookie.cpp and its test, src/tests/kits/net/service/CookieTest.cpp and CookieTest.h. Nothing depends on it.

## How this was tested

A test program (`sktest cookieexpiry`) runs with `TZ=EST5EDT`. It makes a cookie with `Expires=Tue, 01 Jan 2030 00:00:00 GMT` (1893456000) and prints `ExpirationDate()`, then prints it again after each of three save/load round trips like the jar's. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main, `ExpirationDate()` was 1893474000, 5 hours (the UTC offset) late. Each round trip then added another 5 hours: 1893492000, 1893510000 and 1893528000. With this change it is 1893456000 and stays there through all three round trips.


**After review**, retested on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108):

- In-tree CookieTest with `TZ=EST5EDT`: main libnetservices with this commit's tests fails `ExpirationDateTest` (1361408400, 5 hours off) and `ExplodeTest`. With this commit all pass, including the 2040 case on 32-bit (`INT_MAX`) and 64-bit.
- `sktest cookieexpiry` with `TZ=EST5EDT`, `Expires=Tue, 01 Jan 2030 00:00:00 GMT`: main gives 1893474000, 5 hours off, and the date moves another 5 hours on each save and load of the jar. With this commit it gives 1893456000 and stays the same over three save/load rounds.

Assisted-by: Claude Opus 5.5

