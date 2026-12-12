# tests/netservices2: fix the build of the malformed framing test

`MalformedFramingTest` in src/tests/kits/net/netservices2/HttpProtocolTest.cpp compares a `std::string_view` with a `const char*` in `CPPUNIT_ASSERT_EQUAL`, which needs both arguments to have the same type. So the file does not compile ("invalid initialization of reference of type 'const char* const&' from expression of type 'std::string_view'"), and the netservices2 test add-on cannot be built. The two checks came in with 2e7652d0d2 and af9f7c296b.

This change compares the `BString` with `"x"` instead, as the other body checks in this file do. What the checks test is unchanged.

## Revert plan

One commit, two lines in a test file: `git revert` it. Nothing depends on it. The test add-on then fails to compile again.

## How this was tested

HttpProtocolTest.cpp was compiled with gcc 15 (x86, `-std=gnu++17 -Wall -fsyntax-only`, with the tree's cppunit and private headers):

| | main f3139561f5 | this change |
|---|---|---|
| HttpProtocolTest.cpp | 2 errors (lines 853, 860) | no errors, no warnings |

The tests were not run: the VMs have neither UnitTester nor python3, which testserver.py needs.

Assisted-by: Claude Opus 5.5
