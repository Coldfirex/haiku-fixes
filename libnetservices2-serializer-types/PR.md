# libnetservices2: missing type in HttpSerializer.h

A cherry-pick of Haiku commit 3aaa0b4fa4 (Jérôme Duval, review.haiku-os.org/c/haiku/+/12088). It adds `#include <sys/types.h>` to src/kits/network/libnetservices2/HttpSerializer.h, which uses `off_t` without including it.

Without it, HttpSerializer.cpp does not compile with gcc 15 outside the jam build, where nothing else has pulled the type in first ("'off_t' was not declared in this scope"). I ran into it while building libnetservices2 by hand for tests of the other libnetservices2 fixes.

## Revert plan

One commit, two lines in one private header: `git revert` it. Nothing depends on it.

## How this was tested

On x86_64 (gcc 15, VM), HttpSerializer.cpp was compiled alone, with the private header paths and without the jam build's include order. On main f3139561f5 it fails with "'off_t' was not declared in this scope"; with this commit it compiles with no errors. The whole of libnetservices2, built with this header, ran the libnetservices2 test suite (14 tests) on x86 and x86_64. libnetservices2 needs C++17 and is not built with gcc2.

Assisted-by: Claude Opus 5.5
