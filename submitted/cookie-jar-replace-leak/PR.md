# libnetservices: free replaced cookies and old cookie lists

`BNetworkCookieJar::AddCookie()` takes the cookie it replaces (same name and path) out of its list, but never deletes it. So every cookie update leaks the old cookie. A server that sends a new value for a cookie with every response (a session or tracking cookie, say) makes a long-running application grow by one cookie per response. `BNetworkCookieJar::operator=()` deletes the hash map but not the cookie lists in it, so each assignment also leaks the lists.

This change deletes the replaced cookie under the list's write lock. An iterator keeps a read lock on the list of the cookie it returned last, so no iterator is using that cookie. `Iterator::NextDomain()` did not: it unlocked the list of the cookie it returned. It now keeps that lock as `Next()` does, so WebPositive's cookie window, which reads each cookie `NextDomain()` returns, cannot read a replaced cookie after it is freed. `Remove()` after `NextDomain()` now returns NULL; it used to remove the wrong cookie.
 `operator=()` now deletes the lists the same way the destructor does, through one helper for both.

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

The rest of the same suite (URL parsing, cookies, auth, redirects, chunked, upload and `file:` URLs, plus runs under the guarded heap) was run before and after on all three builds. Nothing else changed. The in-tree CookieTest (src/tests/kits/net/service) passes with this change: all 18 tests pass with this change on x86_gcc2, x86 and x86_64, as they do on main.

**After review**, retested with a new `sktest cookienextdomain`: one thread holds a cookie from `NextDomain()` while another thread replaces that cookie with `AddCookie()`. Same results on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108):

| | main | first submitted | updated commit |
|---|---|---|---|
| replacement finished while the iterator held the cookie | yes | yes | no, it waits |
| held cookie reads | `a=old` | garbage (freed) | `a=old` |
| jar after the iterator is gone | `a=new`, `b=old` | same | same |

In-tree CookieTest passes with this commit, and with all 32 open libnetservices/BUrl branches merged together.

Assisted-by: Claude Opus 5.5

