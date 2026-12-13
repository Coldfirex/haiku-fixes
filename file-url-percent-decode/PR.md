# libnetservices: percent-decode the path of file: URLs

`BFileRequest` opens the path of a file: URL exactly as it appears in the URL. A file whose name has a space or another escaped character, as in `file:///boot/home/My%20File`, is not found. RFC 8089 file: URLs use the generic URI syntax, whose path is percent-encoded (RFC 3986 section 2.1). curl decodes it, and so do browsers.

This change decodes the path. It uses the strict decoder, so a "+" stays a "+": turning "+" into a space is a rule for form data, not for paths. A path that decodes to a NUL byte is refused with `B_BAD_VALUE`, because the NUL would cut it short. curl refuses it too.

A file: URL written with an unencoded path still works, unless the path has a "%" followed by two hex digits, which now decodes. In the tree, `BFileRequest` handles file: URLs for Package Kit downloads from local repositories, whose package file names contain no "%". Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/FileRequest.cpp: `git revert` it. Nothing depends on it. It touches the same function as #1302, in other lines, and the two merge cleanly.

## How this was tested

`sktest fileurl <url>` requests a file: URL with `BUrlProtocolRoster::MakeRequest()` and prints the status, the size and, for a folder, the number of listing lines. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). The test files were `plain.txt`, `My File.txt`, `a+b.txt`, `50%.txt` and a folder `sub dir` holding one file. Results, the same on x86_gcc2 and x86; RESULT_X64

| URL | main | with this change |
|---|---|---|
| `file:///tmp/b15/plain.txt` | 6 bytes | same |
| `file:///tmp/b15/a+b.txt` | 5 bytes | same |
| `file:///tmp/b15/My%20File.txt` | not found | 6 bytes |
| `file:///tmp/b15/50%25.txt` | not found | 4 bytes |
| `file:///tmp/b15/sub%20dir/` | not found | listing of the folder |
| `file:///tmp/b15/x%00.txt` | not found | `B_BAD_VALUE` |
| `file:///tmp/b15/missing%20file.txt` | not found | not found |


Assisted-by: Claude Opus 5.5
