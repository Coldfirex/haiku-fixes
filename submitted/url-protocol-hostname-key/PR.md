# libnetservices: read the resolved address under the key it is sent with

`BUrlProtocolDispatchingListener` sends the address of a resolved host as `"url:hostIp"`, but `BUrlProtocolAsynchronousListener` looks for `"url:ip"`. `FindString()` fails and sets the pointer to NULL, so `HostnameResolved()` never gets the address: it always gets NULL, which a listener that uses the address passes on or crashes on.

This change reads `"url:hostIp"`. No in-tree asynchronous listener uses the address, and HaikuDepot's listener is synchronous, so the fix matters for applications outside the tree.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/UrlProtocolAsynchronousListener.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`asynctest`) runs a `BApplication` with a `BUrlProtocolAsynchronousListener` subclass, and makes a request to http://127.0.0.1:1/. That request resolves, then fails to connect. The program prints which fields the HOSTNAME_RESOLVED message holds and the address `HostnameResolved()` gets. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: the message holds `url:hostIp` and no `url:ip`. With main, `HostnameResolved()` got a NULL pointer. With this change it gets `127.0.0.1:1`.


Assisted-by: Claude Opus 5.5
