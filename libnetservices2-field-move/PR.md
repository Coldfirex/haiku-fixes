# libnetservices2: keep the value when move-assigning an HTTP field

`BHttpFields::Field`'s move assignment cleared its own value right after moving it in (`fValue = std::move(other.fValue); fValue = std::string_view();`), instead of clearing the moved-from field's. So a field assigned with `std::move()` kept its name but had an empty `Value()`. The move constructor was right.

Inside the kit, fields are kept in a `std::list`, which does not move-assign them, so this only affects code that assigns fields itself. This change adds a move-assignment check to the existing HttpFields test in src/tests/kits/net/netservices2. Haiku has the same code.

## Revert plan

One commit, a one-line fix in src/kits/network/libnetservices2/HttpFields.cpp plus the test lines: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest movefield`) does `b = std::move(a)` on a field `X-Test: value`. libnetservices2 was built from main f3139561f5:

| | stock | this change |
|---|---|---|
| x86_64 and x86, gcc 15 (VMs) | name `X-Test`, value empty | name `X-Test`, value `value` |

libnetservices2 needs C++17 and is not built with gcc2. The whole libnetservices2 suite (14 tests) was run with this and the two other libnetservices2 fixes applied together, and with each fix alone. Only the tests for the bugs fixed changed. The new lines in HttpProtocolTest.cpp compile with gcc 15 (x86, `-fsyntax-only` with the tree's cppunit headers). The test add-on could not be run: on main the file already fails to compile at two `CPPUNIT_ASSERT_EQUAL(std::string_view, const char*)` lines in the chunked-body tests (from 2e7652d0d2 and af9f7c296b), so that needs fixing separately.

Assisted-by: Claude Opus 5.5
