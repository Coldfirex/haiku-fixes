# libnetservices2: fail a request whose body is shorter than its size

`BHttpRequest::SetRequestBody()` takes a `BDataIO` and the body's size. `HttpSerializer::Serialize()` reads from it until that many bytes are sent. If the `BDataIO` ends early (a file that was truncated, or a size that is simply wrong), `ReadFrom()` returns 0. After that nothing changes, and the loop never ends. It runs in the session's data thread. That thread then uses a whole CPU, and no other request of the same `BHttpSession` is sent or received again.

This change throws an error when the body gives no data even though the buffer had room for it. The request fails with "Request body is shorter than its size", and the session goes on with its other requests. A 0 from a full buffer is not an end. That happens when the socket would block and the buffer still holds 8 KiB of unsent data, and the request keeps going as before.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2/HttpSerializer.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `shortbody`: a POST with a 10-byte body declared as 100, then a second GET in the same session. With main, the short-body request never completed, the data thread used a full CPU (999 ms of the last second), and the second request, a GET, never completed either. With this change the short-body request fails with "Request body is shorter than its size", the data thread is idle (0 ms), and the second request completes with status 200. The results were the same on x86 and x86_64.

- `slowupload`: a 4 MiB body to a server that waits 2 s before reading, so the client's writes block with a full buffer. The same with and without this change: the server receives all 4194304 bytes and answers 200.


The whole `nstest` suite (23 tests) was also run on both builds with every libnetservices2 fix from this audit applied together. Each difference from main was the one a fix is for. The tests that no fix targets (`slowupload`, `authsame`, `stall`, `bigzip`, `locale`, `chunkcl`) gave the same results as on main.


Assisted-by: Claude Opus 5.5
