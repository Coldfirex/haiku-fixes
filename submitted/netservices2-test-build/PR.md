# tests/netservices2: make the malformed framing test build and pass

`MalformedFramingTest` in src/tests/kits/net/netservices2/HttpProtocolTest.cpp had two problems, so the netservices2 test add-on could not be built, and once built, the test failed:

1. It compares a `std::string_view` with a `const char*` in `CPPUNIT_ASSERT_EQUAL`, which needs both arguments to have the same type. So the file does not compile ("invalid initialization of reference of type 'const char* const&' from expression of type 'std::string_view'"). The first commit compares the `BString` with `"x"` instead, as the other body checks in this file do. What the checks test is unchanged.
2. It requests `/valid/chunked-with-content-length`, but testserver.py only sends the raw responses of `_malformed_response()` for paths starting with `/malformed/`. That path got the server's generic answer, not the chunked response with a conflicting `Content-Length`, so the test failed although libnetservices2 frames that response correctly. The second commit serves `/valid/` paths from the same table.

The checks and the path came in with 2e7652d0d2 and af9f7c296b.

## Revert plan

Two commits, three lines in test files: `git revert` them. Nothing depends on them. The test add-on then fails to compile again.

## How this was tested

The netservices2 test add-on, libcppunit and UnitTester were built from this branch and from main f3139561f5 (by hand with g++, the same sources and flags as the Jamfiles), and the suite was run on x86 (gcc 15, x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM), with python3 for testserver.py:

| | main | first commit only | this change |
|---|---|---|---|
| build | HttpProtocolTest.cpp: 2 errors (lines 853, 860) | builds | builds |
| suite (11 tests) | - | 10 pass, `MalformedFramingTest` fails at the chunked + `Content-Length` check | 11 pass |

The same 11/11 result was also seen with the libnetservices2 fixes from the other open PRs applied. Separately, a small client test that sends the same response bytes from its own server gets the body `x` from libnetservices2, so the failure was the test server's, not the library's.

Assisted-by: Claude Opus 5.5
