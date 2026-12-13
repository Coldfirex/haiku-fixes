# libnetservices: escape multipart part headers and use a random boundary

`BHttpForm` writes the part headers of a multipart/form-data body. It has four problems:

- **Header injection.** Field names and file names go into `name="..."` and `filename="..."` as they are. A name containing a quote, CR or LF, which a BFS file name can hold, ends the quoted string and adds header lines to the part. This change encodes `"`, CR and LF as `%22`, `%0D` and `%0A`, as browsers do (RFC 7578 section 4.2, and the HTML standard's multipart/form-data encoding).
- **Stack overflow.** A file's type is read with `BNodeInfo::GetType()` into a 128-byte buffer, but `GetType()` writes up to `B_MIME_TYPE_LENGTH` (241) bytes. So a file with a BEOS:TYPE attribute of 129 to 241 bytes overflows the stack. The type was not checked either, so a CR or LF in the attribute went into the header. This change uses a buffer of the right size, and sends the type only if `BMimeType::IsValid()` accepts it; otherwise it sends `application/octet-stream`.
- A type given with `MarkAsFile()` that holds CR or LF is no longer sent. Types with parameters (`; charset=...`) still are.
- **Guessable boundary.** The boundary was 16 decimal digits from `rand()` after `srand(time(NULL))`. Whoever provides the content could guess it (RFC 2046 section 5.1.1), and it reseeded the application's own `rand()`. It is now 32 hex digits from `getentropy()`.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/HttpForm.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest formescape`) runs a small HTTP server on 127.0.0.1 in the same team. It uploads a multipart form to it:
- a string field named `n"\r\nX-Name-Injected: 1`;
- a file named `q"x\r\nX-File-Injected: 1.txt`, whose BEOS:TYPE is 205 bytes long.

The program prints the part headers the server received. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results on x86_gcc2 and x86 (the same on both): with main, the request thread crashed with SIGSEGV at `0x6161615d`, inside the type's `a` bytes (seen with `strace`), and the program had to be killed. With this change the request completes. Both names reach the server percent-encoded (`name="n%22%0D%0AX-Name-Injected: 1"`, `filename="q%22x%0D%0AX-File-Injected: 1.txt"`), no injected header line appears, and the 205-byte type is sent as the part's `Content-Type`. RESULT_X64


The existing upload tests (`upload`, `uploadbig`, with and without a listener) give the same results with and without the change: Same with and without this change on x86_gcc2 and x86: with a listener, both uploads complete and report the same `UploadProgress` calls. The two runs without a listener are killed on both builds, because the upload loop calls `UploadProgress()` on a NULL listener; that is fixed separately in #1292. RESULT_X64B


Assisted-by: Claude Opus 5.5
