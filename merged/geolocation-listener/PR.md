# libnetservices: wait for geolocation requests with wait_for_thread()

`BGeolocation`'s request listener locked its mutex in `ConnectionOpened()` and unlocked it in `RequestCompleted()`, from the request thread, while the caller waited on a condition with the same mutex. This went wrong in several ways:
- If the request never connected, `RequestCompleted()` unlocked a mutex it did not hold. Its signal could also come before the caller started waiting, and the caller then waited forever.
- A redirect calls `ConnectionOpened()` again, and the second lock on the same thread deadlocked.
- Deleting a request does not wait for its thread, so the listener on the caller's stack could go away while the thread was still using it.

This change waits for the request's thread with `wait_for_thread()` instead, which covers all of these, and drops the listener.

It also fixes two reply-handling bugs:
- `BJson::Parse()` was given the reply buffer as a C string, but the `BMallocIO` buffer is not NUL-terminated. It now gets the reply as a `BString`.
- The country code always had two bytes taken off the end for the line end, which gave a negative length for a shorter reply. The line end is now stripped instead.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/Geolocation.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest geocountry`) calls `BGeolocation::Country()` against a local geocoding server in four cases:
1. a normal reply (`DE\r\n`);
2. a 1-byte reply;
3. no server listening;
4. a redirect.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: the normal reply gives `DE`, and the 1-byte and no-server cases give an empty code, with and without this change. Only the redirect case differs: main gave an empty code, and with this change the redirect is followed and gives `FR`.

`LocateSelf()` was not run: it sends its request only when at least two Wi-Fi networks are in range, and the test VMs have none. Its request now waits with `wait_for_thread()` in the same way as `Country()` above, and reads the reply as a `BString` of the buffer's length.

Assisted-by: Claude Opus 5.5
