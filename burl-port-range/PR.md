# BUrl: refuse ports above 65535

`BUrl::SetAuthority()` read the port with `atoi()` and did not check the range. `http://host:65616/` got port 65616. `BNetworkAddress` keeps 16 bits, so that became 80, and the request went to a different port than the one in the URL. A long run of digits made `atoi()` overflow, which is undefined behaviour.

This change reads the digits without overflowing and keeps a port above 65535 as 65536. `IsValid()` now fails for a port outside 0–65535, also when the port was set with `SetPort()`. An empty or non-numeric port still counts as no port, as before (the in-tree UrlTest checks this). The WHATWG URL standard and Python's `urllib.parse` also refuse such ports.

Haiku has the same code.

## Revert plan

One commit, in src/kits/support/Url.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`urltest2`) was built with main's Url.h and either main's Url.cpp or the fixed one. It parses ports that are empty, non-numeric, 0, 65535, 65536, 65616 and 99999999999, and it calls `SetPort(70000)`. It was run on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results: with main, ports 65536 and 65616 were kept as given and the URL stayed valid. `99999999999` overflowed to 1215752191 on x86_64 and 2147483647 on x86, again valid, and `SetPort(70000)` was accepted. With this change all four are invalid, and the parsed ports are stored as 65536. Ports 81, 65535 and 8080 are unchanged. So are the lenient cases the in-tree `UrlTest` expects: an empty port, `:aaa`, `:0` and `:80abc`. Same on all three builds.


The in-tree UrlTest passes: The in-tree `UrlTest` was run as a UnitTester add-on built with this `Url.cpp`, on x86 and x86_64: every test passed except `IDNTest`, which fails the same way with main's `Url.cpp` (the VMs have no ICU development headers, so IDNA is compiled out).


Assisted-by: Claude Opus 5.5
