# BUrl: end the user information at the last '@'

`BUrl::SetAuthority()` ended the user name and password at the first `@`. So `http://a@b.com@c.com/` was read as user `a`, host `b.com`, and the rest, `@c.com`, was dropped without notice. Browsers, which follow the WHATWG URL standard, and Python's `urllib.parse` end the user information at the last `@` and go to `c.com`.

A program could check `BUrl::Host()` against a list of allowed hosts and then hand the URL to a browser or another URL parser. Such a check can be fooled this way.

This change ends the user information at the last `@` too. URLs with at most one `@` in the authority are parsed as before.

Haiku has the same code.

## Revert plan

One commit, in src/kits/support/Url.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`urltest2`) was built with main's Url.h and either main's Url.cpp or the fixed one. It parses URLs with zero, one and two `@` in the authority, and with an `@` in the path. It was run on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main, `http://a@b.example@c.example/` gives user `a` and host `b.example`, and `http://u:p@ss@h.example/` gives password `p` and host `ss`. With this change they give user `a@b.example`, host `c.example`, and password `p@ss`, host `h.example`. The other 21 lines of `urltest2` output (plain user information, ports, `@` in the path, scheme lengths) are unchanged.


The in-tree UrlTest passes: The in-tree `UrlTest` was run as a UnitTester add-on built with this `Url.cpp`, on x86 and x86_64: every test passed except `IDNTest`, which fails the same way with main's `Url.cpp` (the VMs have no ICU development headers, so IDNA is compiled out).


Assisted-by: Claude Opus 5.5
