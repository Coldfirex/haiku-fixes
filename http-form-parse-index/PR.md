# libnetservices: parse form strings longer than 32767 bytes

`BHttpForm::_ExtractNameValuePair()` kept the positions of the next `&` and `=` in `int16` variables. In a form string longer than 32767 bytes, they wrapped to negative values. Fields were then cut at the wrong offsets, and the next search started from a negative index.

This change uses `int32`, which is what `BString::FindFirst()` returns.

Haiku has the same code.

## Revert plan

Two lines in src/kits/network/libnetservices/HttpForm.cpp: `git revert` the commit. Nothing depends on it.

## How this was tested

A test program (`sktest formparse`) parses `a=1&<name>=v&b=2` with names of 10, 32000, 40000 and 70000 bytes, and checks which fields `BHttpForm` finds. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). RESULT_FORMPARSE

Assisted-by: Claude Opus 5.5
