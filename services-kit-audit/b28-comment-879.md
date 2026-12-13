Howdy!

A question about the decompression cap added here
(`kMaximumDecompressedBodySize`, 64 MiB, in `HttpParser.cpp`), from an audit
of the Services Kit.

The cap applies to every gzip/deflate response, including one the caller
streams to its own `BDataIO` target, such as a file. A test that downloads a
gzip body of 70 MiB to a `BDataIO` target (main f3139561f5, x86 and x86_64)
fails with "Decompressed HTTP response body exceeds the maximum supported
size" after 67108864 bytes have been written to the target. So a large
compressed download to disk, such as a disk image or a log archive served
with `Content-Encoding: gzip`, can't complete.

As far as I can see, the cap is the only limit on a response body. An
uncompressed body of any size is accepted, also when libnetservices2 keeps it
in memory. For a target the caller gave, the caller already decides where
the bytes go, as it does for an uncompressed body.

Would you be open to one of these?

1. Apply the cap only when the body is kept in memory (no target given), and
   let a body written to a caller's target grow like an uncompressed one.
2. Keep the cap everywhere, but let the caller change it per request.

Nothing in the tree uses libnetservices2 outside its tests, so this would
only affect applications outside the tree. Happy to write either, or to
leave it if the cap is meant to stay as it is.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
