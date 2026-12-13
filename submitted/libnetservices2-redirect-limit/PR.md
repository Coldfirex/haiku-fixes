# libnetservices2: count redirects down

When `BHttpSession` follows a redirect, the new request took its remaining redirect count from the original with a post-decrement: `fRemainingRedirects = original.fRemainingRedirects--;`. So the new request got the same count, and only the original, which is about to be dropped, was decremented. The limit set with `SetMaxRedirections()` was never reached, and a redirect loop (A → B → A) never ended: about 3900 requests in 5 seconds against a local server, until the application quits.

This change gives the new request one less than the original. The counter is also made `uint8`, like `MaxRedirections()`. As an `int8`, a limit of 128 or more was negative, and no redirect was followed at all.

curl stops at its `--max-redirs` limit with "Maximum (N) redirects followed"; browsers stop after about 20. Haiku has the same code. libnetservices2 has no in-tree users yet; apps link it statically, so they need a rebuild to pick this up.

## Revert plan

One commit, two lines in src/kits/network/libnetservices2/HttpSession.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1. libnetservices2 was built from main f3139561f5, with and without this change:

| test | stock | this change |
|---|---|---|
| redirloop: /a → /b → /a, limit 3 | never completes (~3900 requests in 5 s) | stops after 3 redirects (4 requests) and returns the last 302 |
| redironce: /a → /b → 200, limits 1, 3, 127 | 200 | 200 |
| redironce, limits 128, 200, 255 | 302, redirect not followed | 200 |

Same results on x86_64 and x86 (gcc 15, VMs); libnetservices2 needs C++17 and is not built with gcc2. The whole libnetservices2 suite (14 tests) was run with this and the two other libnetservices2 fixes applied together, and with each fix alone. Only the tests for the bugs fixed changed.

Assisted-by: Claude Opus 5.5
