# libnetservices: refuse file: URLs to nodes that are not files or folders

`BFileRequest::_ProtocolLoop()` serves a regular file, and otherwise asserts that the node is a directory and lists it. For a device, FIFO or socket, such as `file:///dev/null`, the assert fires and aborts the application, because asserts are enabled in release builds. Any app that opens a `file:` URL with the Services Kit can be made to crash this way, for example by a link to `file:///dev/null`.

Without the assert, the code would go on to an endless loop: `BDirectory` fails to open, and the listing loop only stops on `B_ENTRY_NOT_FOUND`, while `GetNextEntry()` on an unopened directory returns `B_NO_INIT` every time.

This change returns `B_NOT_SUPPORTED` for nodes that are neither files nor directories, checks that the directory opened, and stops the listing on any `GetNextEntry()` error. An error other than the end of the directory is returned, so a listing cut short by a read error is not passed off as complete.
 Reading such a node as a stream instead would not work in general: `/dev/zero` never ends. curl reads devices as streams, so `curl file:///dev/zero` does not end. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/FileRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest fileurl <url>`) opens a `file:` URL with `BUrlProtocolRoster::MakeRequest()`, runs it and prints the result, each URL in its own process. libnetservices was built from main f3139561f5, with and without this change:

| URL | main | this change |
|---|---|---|
| `file:///dev/null` | assert at FileRequest.cpp:124, the team is stopped | `B_NOT_SUPPORTED` |
| `file:///dev/zero` | same assert | `B_NOT_SUPPORTED` |
| a FIFO | same assert | `B_NOT_SUPPORTED` |
| a directory with 2 files | listing of 3 lines (`..` and the 2 files) | same |
| a 6-byte file | `B_OK`, 6 bytes | same |
| a missing file | `B_ENTRY_NOT_FOUND` | same |

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs. The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds. Nothing else changed.

**After review**, retested on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108), libnetservices built from main f3139561f5 with and without the change. The folder listing (3 lines), a regular file and a missing file give the same results as on main. `file:///dev/null`, `file:///dev/zero` and a FIFO end with "Operation not supported" instead of the `node.IsDirectory()` assertion that kills the program on main. A read error during a listing can't be triggered from a test program, so the new error return was not exercised.

Assisted-by: Claude Opus 5.5

