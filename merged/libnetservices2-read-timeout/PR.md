# libnetservices2: time out requests that stop making progress

`BHttpRequest::SetTimeout()` is documented as how long to wait for the server to respond, but `BHttpSession` only applied it to connecting. Once a request reached the data thread, its socket was watched with `wait_for_objects()` and no timeout. So a server that stopped sending in the middle of a response, or stopped reading a request body, held the request and its result forever.

With this change, each request in the data thread has a deadline: its timeout, counted from the last time it could send or receive. The data thread waits no longer than the earliest deadline. A request with nothing to do past its deadline ends with a `NetworkError` that carries `B_TIMED_OUT`. Requests with the default `B_INFINITE_TIMEOUT` are not affected.

Connecting still happens in the control thread and blocks it. That already honours the timeout and is not changed here.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices2/HttpSession.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

Two test cases, each with a 2 s timeout against a local server:
- `nstest stall`: the server sends the headers and 2 of 10 body bytes, then nothing. Without this change the request had not completed after 15 s.
- `nstest trickle`: the server sends one body byte every 0.5 s, 5 s in all. This must still complete, because the timeout is for inactivity, not for the whole request.

libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, VM) and x86_64 (gcc 15, VM), three runs each; gcc 2 cannot build libnetservices2. Results, the same in all three runs on both builds:
- `stall`: with main the request had not completed after 15 s. With this change it fails with a NetworkError carrying `B_TIMED_OUT`, after 2003 to 2023 ms.
- `trickle`: completes with the full body in about 5010 ms, with and without this change.


Assisted-by: Claude Opus 5.5
