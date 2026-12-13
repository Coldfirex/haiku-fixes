# libnetservices: return cookie expiration dates in UTC

`BNetworkCookie` keeps its expiration date as a UTC `BDateTime`: it is set with `BDateTime::SetTime_t()`, which does plain UTC arithmetic, or from a parsed GMT date. `ExpirationDate()` converted it back with `BDateTime::Time_t()`, which uses `mktime()` and so treats it as local time. Outside UTC, the result was off by the UTC offset.

The cookie jar saves `ExpirationDate()` and loads it back with `SetExpirationDate()`. So on every save and load, it also moved each saved cookie's expiration by the offset.

This change counts the seconds from the epoch in UTC instead. `BDateTime` itself is left alone.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/NetworkCookie.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest cookieexpiry`) runs with `TZ=EST5EDT`. It makes a cookie with `Expires=Tue, 01 Jan 2030 00:00:00 GMT` (1893456000) and prints `ExpirationDate()`, then prints it again after each of three save/load round trips like the jar's. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main, `ExpirationDate()` was 1893474000, 5 hours (the UTC offset) late. Each round trip then added another 5 hours: 1893492000, 1893510000 and 1893528000. With this change it is 1893456000 and stays there through all three round trips.


Assisted-by: Claude Opus 5.5
