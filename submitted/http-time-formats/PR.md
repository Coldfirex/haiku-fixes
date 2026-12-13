# libnetservices: write and read HTTP dates in the documented formats

`BHttpTime::ToString()` used its `B_HTTP_TIME_FORMAT_*` argument as an index into the table of formats that `Parse()` tries, but the two do not line up:
- `RFC1123` wrote the form without "GMT";
- `RFC1036` wrote the form without a time zone;
- `ASCTIME` wrote an RFC 850 date;
- an `int8` value past the end of the table read past it.

`COOKIE` happened to land on the right entry, and that is the format the in-tree callers (HaikuDepot, `BNetworkCookie`) use.

This change maps each `B_HTTP_TIME_FORMAT_*` value to its table entry, and writes nothing for an unknown value. A parsed format, which is the index of the entry that matched, is used as before, so `ToString()` with the default argument is unchanged.

The asctime entry also read `%a %d %b`, but asctime dates look like `Sun Nov  6 08:49:37 1994` (`%a %b %e`, RFC 9110 section 5.6.7). So a cookie whose Expires was in that form became a session cookie. This change fixes the entry.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/HttpTime.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest httptime`) calls `ToString()` with each format, with the default and with 100. It also parses an IMF-fixdate, an RFC 850 date and an asctime date. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results:
- RFC1123 and RFC1036 output lacked ` GMT` with main. With this change they are `Sun, 06 Nov 1994 08:49:37 GMT` and `Sunday, 06-Nov-94 08:49:37 GMT`. The cookie format is unchanged.
- ASCTIME gave an RFC 850 date with main. With this change it gives `Sun Nov  6 08:49:37 1994`.
- Format 100 read past the table with main: garbage text on x86 and x86_64, and on gcc2 the program did not finish (killed by its 60 s timeout). With this change it gives an empty string on all three builds.
- The asctime date failed to parse with main. It now parses. The other two dates parse the same as before.


Assisted-by: Claude Opus 5.5
