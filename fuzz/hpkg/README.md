# Package file fuzzing (fuzzpkg)

TODO item 2 (fuzzing), started 2026-12-13 (nvmm-audit session).

## Why it matters

The readers of package files (`.hpkg`) and repository files (`.hpkr`) in
libpackage parse data from outside: pkgman reads repository files downloaded
from the network, and the `package` tool, BPackageInfo, Installer and
HaikuDepot read packages a user downloads. packagefs (kernel) and the boot
loader build the same reader sources (`ReaderImplBase.cpp`), so a bug there
can also be reached by a package dropped into a packages folder.

## Harness: fuzzpkg.cpp

Seeds are real files (`mkseeds.sh`): a package with every kind of package
info attribute, files, symlinks and attributes, made uncompressed (`-0`, so
a changed byte changes the TOC or the attributes themselves) and compressed
(`-1`, `-9`); a package with only its info; a system package (netcat); a
repository with two packages. Each input is a seed with bytes changed
(anywhere, in a header field, or in the TOC and attributes at the end of the
heap; bytes inserted and removed); the header's total size is usually set to
the input's size again. A package is read from memory with BPackageReader:
every entry, attribute and their data through the heap reader, with the high
and the low level content handler, and with
BPackageInfo::ReadFromPackageFile(). A repository is read with
BRepositoryReader (from a file in /tmp).

    g++ -O1 -g -fno-omit-frame-pointer -Wall -o fuzzpkg fuzzpkg.cpp -lpackage -lbe
    sh mkseeds.sh
    ./fuzzpkg <iterations> <seed> seeds/*     fuzz
    ./fuzzpkg -r <input>                      replay (input: uint32 size, then the file)

## Findings

P1. The string count of a section is used to size the string table before
    the strings are read, and was only checked against zero: a TOC string count
    of 0xffffffffffffffff overflows the size of new[], which throws
    std::bad_array_new_length even in its nothrow form; nothing catches it, so
    the team aborts ("package list" aborted the same way). Found at iteration
    1240 of the first smoke run. Branch hpkg-strings-count: InitSection()
    refuses more than stringsLength / 2 strings, and so does the v1 reader's
    ParseStrings() (its attribute count was not checked at all). Haiku has the
    same code.

Campaign 1 on libpackage with that fix (libpkg1; seeds 1-10 x 30k, guarded
11-12 x 5k, 2026-12-13 18:15): no crash; about half the inputs parse.

Campaign 2 on libpkg1 (seeds 21-40 x 300k, guarded 41-44 x 30k, 2026-12-13
18:20-19:00): 6,120,000 inputs, no crash, no hang; about half parse
(149k of 300k per run). The reader looks robust apart from P1. Next idea if
fuzzing resumes: a structure-aware mutator (TOC attribute trees, heap chunk
table) rather than byte changes.

P2. 32-bit only (found 2026-12-13 on VM 109, x86 harness, iterations 585 to
    1691 of three 20k runs): PackageFileHeapReader::Init() stored the chunk
    count of the 64-bit uncompressed heap size in an ssize_t. Heap sizes such
    as 2^63 or 2^55 + 0x8951 were cut down to 0 or 1 chunks, Init() succeeded
    with almost no chunk offsets, and reading the TOC indexed past them:
    segment violation in ReadAndDecompressChunk(), also with gcc2 "package
    list". On 64 bit the "+ kChunkSize - 1" could wrap for a size near 2^64.
    Branch hpkg-heap-chunk-count: count in 64 bits without wrapping, refuse a
    count that does not fit. Haiku has the same code. packagefs and the boot
    loader build the same reader (32-bit packagefs test: see the
    hpkg-heap-chunk-count STATUS).

    Lesson: run every fuzzer on 32-bit too; 6 million 64-bit inputs missed
    this, the first 32-bit run found it in seconds.
