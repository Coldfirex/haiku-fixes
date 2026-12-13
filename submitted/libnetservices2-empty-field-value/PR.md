# libnetservices2: accept empty field values and HTAB inside them

`BHttpFields` refuses a field with an empty value (`X-Empty:`) and a value with a tab inside it, by throwing `InvalidInput`. For a response, that fails the whole request. A server that sends such a field cannot be used at all. RFC 9110 section 5.5 allows both: a field value is zero or more field-content, and a tab may appear between visible characters. The validation function's own comment already lists HTAB as valid.

This change accepts them. Other control characters and DEL are still refused.

For a value that is empty or all white space, `trim()` returned a `string_view` with a null data pointer. Copying the field then subtracted it from the raw field pointer to find the value, which is undefined behaviour. That could not happen while such values were refused. `trim()` now returns an empty view at the end of its input.


The check that repeated `Content-Length` fields agree used an empty string to mean "none seen yet". With empty values allowed, `Content-Length:` followed by `Content-Length: 5` would have been taken as 5. It now fails like any other pair of differing values. RFC 9112 section 6.3 treats an invalid Content-Length as an unrecoverable error.

The in-tree HttpFields test used `"Invalid\tField\0Value"` as its invalid value. The `\0` ends the string, so that value was invalid only because of the tab. The test now uses a real control character. It also checks that an empty value and a value with a tab are accepted, and that `X-Empty:` parses to an empty value, also after the fields are copied.


Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2 (HttpFields.cpp, HttpParser.cpp) and src/tests/kits/net/netservices2/HttpProtocolTest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `emptyvalue`: a response with an `X-Empty:` field. With main, the response was refused with "Invalid format or unsupported characters in input". With this change it ends with status 200 and the body `ok`. Same on both builds.


The in-tree libnetservices2 tests (ExclusiveBorrowTest, HttpProtocolTest and HttpTest: 10 tests) all pass on both builds, on a tree with every libnetservices2 fix from this audit and #1276, which they need to compile. They also all pass on main with #1276.


The whole `nstest` suite (23 tests) was also run on both builds with every libnetservices2 fix from this audit applied together. Each difference from main was the one a fix is for. The tests that no fix targets (`slowupload`, `authsame`, `stall`, `bigzip`, `locale`, `chunkcl`) gave the same results as on main.


Retested. Built from main f3139561f5 with the libnetservices2 unit-test build (#1276) and all 14 open libnetservices2 branches merged, including this updated commit, on x86 (VM 109) and x86_64 (VM 108); libnetservices2 needs C++17, so there is no x86_gcc2 build.

- In-tree `HttpProtocolTest`, including `HttpFieldsTest` with the new copy check: all pass on both.
- `nstest emptyvalue`, a response with `X-Empty:`: on main the request fails with "Invalid format or unsupported characters in input"; with the change it gets its 200.

The null-pointer subtraction is undefined behaviour that did not crash here, so the test checks the copied field's name and value rather than a crash.

Assisted-by: Claude Opus 5.5

