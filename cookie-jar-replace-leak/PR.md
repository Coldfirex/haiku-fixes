# libnetservices: free replaced cookies and old cookie lists

`BNetworkCookieJar::AddCookie()` takes the cookie it replaces (same name and path) out of its list, but never deletes it. So every cookie update leaks the old cookie. A server that sends a new value for a cookie with every response (a session or tracking cookie, say) makes a long-running application grow by one cookie per response. `BNetworkCookieJar::operator=()` deletes the hash map but not the cookie lists in it, so each assignment also leaks the lists.

This change deletes the replaced cookie under the list's write lock. Iterators keep a read lock on the lists of the cookies they return, so nothing is still using it. `operator=()` now deletes the lists the same way the destructor does, through one helper for both.

The jar is used by every `BUrlContext`, including the default context that Package Kit downloads use. Haiku has the same code.

This change does not add a per-domain or total cookie limit (RFC 6265 section 6.1 suggests at least 50 per domain and 3000 in all). That is a separate change.

## Revert plan

One commit in src/kits/network/libnetservices/NetworkCookieJar.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest`) measures the team's RAM (the sum of `area_info.ram_size`) before and after each round:
- `cookieleak`: each round sets one cookie 20000 times with a new value;
- `cookieassign`: each round assigns a jar holding cookies for 50 domains to another jar 2000 times. It also checks that the assigned jar and a copy-constructed jar still hold 50 cookies.

libnetservices was built from main f3139561f5, with and without this change. Results are per round, over three rounds:

| | `cookieleak`, main | `cookieleak`, this change | `cookieassign`, main | `cookieassign`, this change |
|---|---|---|---|---|
| x86_gcc2 hybrid (gcc 2.95.3, VM) | +4732 to +4812 KiB | +0 KiB | +14376 to +14508 KiB | +8, +0, +0 KiB |
| x86 (gcc 15, same VM) | +4688 to +4976 KiB | +0 KiB | +14336 to +14716 KiB | +4, +0, +0 KiB |
| x86_64 (gcc 15, VM) | +5768 to +6060 KiB | +0 KiB | +24832 to +25344 KiB | +12, +0, +0 KiB |

The jar holds 1 cookie after `cookieleak`, and 50 after `cookieassign`, with and without the change.

The rest of the same suite (URL parsing, cookies, auth, redirects, chunked, upload and `file:` URLs, plus runs under the guarded heap) was run before and after on all three builds. Nothing else changed. The in-tree CookieTest (src/tests/kits/net/service) passes with this change: all 18 tests pass with this change on x86_gcc2 and x86, as they do on main. RESULT_X64
.

Assisted-by: Claude Opus 5.5
