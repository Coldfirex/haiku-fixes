# libnetservices: bind certificate exceptions to the origin

When the user accepts a certificate that failed verification, `BHttpRequest` adds it to its `BUrlContext` as an exception. From then on, the context accepts that certificate from any host. Suppose a user once accepted a self-signed certificate for one site, perhaps an attacker's own. Whoever holds that certificate's key can then present it for any other https site, and the user gets no warning about the wrong host name.

This change adds `AddCertificateException()` and `HasCertificateException()` versions that take the request's URL, and binds the exception to the URL's origin (scheme, host and port), as browsers do. `BHttpRequest` uses them. The versions without a URL are kept, for callers outside the tree, and still match any host.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices (UrlContext.cpp, HttpRequest.cpp) and headers/private/netservices/UrlContext.h: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest certscope`) talks to `openssl s_server` on 127.0.0.1, which has a fresh self-signed certificate. With one `BUrlContext`, it:
1. requests https://127.0.0.1:P/ with a listener that accepts the certificate;
2. requests https://localhost:P/, the same server under another host name, with a listener that refuses it.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results on x86_gcc2 and x86 (the same on both). With main, the listener was asked once, for 127.0.0.1. The request to `localhost` then went through without asking, using the exception accepted for the other host. With this change the listener is asked again for `localhost`, and its refusal stops that request with `B_NOT_ALLOWED`. The 127.0.0.1 request behaves the same with and without the change: status 200, then an I/O error at the end of the body, which `s_server -www` causes. RESULT_X64


Assisted-by: Claude Opus 5.5
