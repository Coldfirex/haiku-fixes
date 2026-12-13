# BUrl: check all of a long scheme

`BUrl::_IsProtocolValid()` walked the scheme with an `int8` index. For a scheme longer than 127 characters, the index wrapped to -128. The loop then read the 128 bytes before the start of the string, and wrapped around again, until it hit a byte that is not a scheme character. So the result depended on that memory: a 200-character scheme made only of letters was reported invalid.

This change uses an `int32` index.

Haiku has the same code.

## Revert plan

One line in src/kits/support/Url.cpp: `git revert` the commit. Nothing depends on it.

## How this was tested

A test program (`urltest2`) was built with main's Url.h and either main's Url.cpp or the fixed one. It checks schemes of 100 to 300 letters. It was run on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main, schemes of 150, 200, 250 and 300 letters made the URL invalid. With this change they are valid. A 100-letter scheme was valid before and still is. The other `urltest2` output is unchanged. The in-tree `UrlTest` was also run with this `Url.cpp` on x86 and x86_64. Every test passed except `IDNTest`, which fails the same way with main's `Url.cpp`, because the VMs have no ICU development headers and IDNA is compiled out.


Assisted-by: Claude Opus 5.5
