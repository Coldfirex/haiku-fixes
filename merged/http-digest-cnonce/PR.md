# libnetservices: make Digest authentication follow the RFCs

`BHttpAuthentication`'s Digest support had three problems:

- **Predictable client nonce.** The client nonce was the MD5 of the server's `opaque` value. So the server, and anyone watching, already knew it, and it was the same for every challenge. RFC 7616 section 3.4 says it must not be predictable: it is there to stop chosen-plaintext attacks on the response.
- **No-qop servers always refused.** When the challenge had no `qop`, no `uri` was sent, and the response was still computed in the qop form. Servers that use the RFC 2069 form (RFC 2617 section 3.2.2.1) could never accept it.
- **Query left out of `uri`.** The `uri` was the path without the query. It must be the request target (RFC 7616 section 3.4), and the response is computed over it.

This change:
- makes the client nonce 16 random bytes, and starts a new one and a new count with each challenge; if `getentropy()` fails, it sends no `Authorization` field rather than fall back to a predictable nonce;

- always sends `uri` as the path plus the query, with `/` for an empty path;
- computes the response over that `uri`, in the RFC 2069 form when there is no `qop`.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices/HttpAuthentication.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest digest`) feeds the RFC 2617 section 3.5 example challenge to `BHttpAuthentication`, with and without `qop`. It asks for Authorization headers, including one for a URL with a query and one after a second challenge, and recomputes the expected response from the cnonce and nc that were sent. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds. With main:
- the `uri` sent for the URL with a query was `/dir/index.html`, without `?a=b`;
- the second challenge kept the old cnonce and went on counting at nc `00000003`;
- the cnonce was `d4bfab81a5b497fba59f0e513bcf682c` in every run, on every build;
- without `qop` no `uri` was sent at all, and the response did not match.

With this change:
- the query is part of `uri`;
- each challenge gets a new random cnonce, and nc starts again at `00000001`;
- the RFC 2069 form sends `uri` (`/` for a URL with no path) and a matching response.


**After review**, retested with `sktest digest` on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108). On main the first cnonce is `d4bfab81a5b497fba59f0e513bcf682c` on every run and on every architecture. With this commit each new challenge gets a new cnonce, and the responses are still accepted. A `getentropy()` failure can't be caused from a test program, so the new empty-string path was checked by reading the code only.

Assisted-by: Claude Opus 5.5

