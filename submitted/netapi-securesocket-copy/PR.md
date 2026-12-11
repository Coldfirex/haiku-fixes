Title: libnetapi: don't share the TLS session in BSecureSocket's copy
Branch: netapi-securesocket-copy

BSecureSocket's copy constructor copied its private SSL state member by member, so the copy and the original held the same SSL and BIO objects, and whichever was destroyed first freed them for both. A TODO in the code already said this could not work. In practice:

- Copying any BSecureSocket or BProxySecureSocket, even one that was never connected, crashed in the copy constructor (`SSL_set_ex_data()` on a NULL session).
- Copying a connected socket and deleting the copy freed the original's session: the original's next `Write()` touched freed memory.

A TLS session can't be duplicated, so the copy now gets its own SSL state and starts out disconnected, closing the socket descriptor that BAbstractSocket duplicated for it. It can be connected on its own. BProxySecureSocket's copy constructor uses the same code. Haiku master has the same constructor.

## Revert plan

Revert 791f551. Nothing depends on it; copying a BSecureSocket crashes again.

## How this was tested

A test program (not in-tree: the connected case needs a local `openssl s_server`) ran under the guarded heap (`LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`) against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It copies an unconnected BSecureSocket and BProxySecureSocket and deletes both. Then it connects to `s_server -rev`, copies the socket, deletes the copy, and round-trips a line on the original. Finally it connects a new copy to a second server and uses both.

| Build | main | this change |
|---|---|---|
| x86_64 (gcc 15) | unconnected and proxy copy: segfault in `SSL_set_ex_data`; connected: guarded heap stops the team at the original's next `SSL_write` (session freed with the copy) | all pass: the copy starts disconnected, the original keeps working, the copy connects on its own |
| x86_gcc2, gcc 2.95.3 | the same | all pass |
| x86_gcc2, x86 (gcc 15) | the same | all pass |

Exported symbols are unchanged.

## Known limits

- Assigning one BSecureSocket to another (`a = b`) still copies the private pointer, because the class has no `operator=`. Fixing that needs a header change, so it's left for a separate change.
- A copy of a listening socket still reports `IsListening()`. `BAbstractSocket::Disconnect()` never clears that flag, for any socket class.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
