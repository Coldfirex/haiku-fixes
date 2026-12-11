Title: libnetapi: fix BNetBuffer, BNetAddress and BNetEndpoint round trips
Branch: netapi-r5-classes

These BeOS R5 compatibility classes had several bugs that kept their basic operations from ever working:

- BNetBuffer::AppendMessage() appended the address of its heap pointer instead of the flattened data for messages over 2048 bytes, and ignored Flatten() errors.
- BNetBuffer::RemoveMessage() expected a B_MESSAGE_TYPE code and a size in front of the message, which AppendMessage() never writes and Haiku's flattened format does not start with, so it always failed. It also read 8 bytes without checking that the buffer held them. It now unflattens from a BMemoryIO over the buffered data, which reads only what the message uses, and removes those bytes.
- BNetBuffer::Archive() archived BytesRemaining() (the free space) instead of Size(), and neither it nor BNetAddress::Archive() called BArchivable::Archive(), so Instantiate() always returned NULL.
- BNetAddress(BMessage*) left fInit unset when a field was missing, so InitCheck() could report B_OK for an empty archive.
- BNetEndpoint::Bind() stored errno and then called Close(), which reset it to B_NO_INIT; Error() now reports the bind error, as Connect() and Listen() already do. BNetEndpoint(BMessage*) did not initialise fType.

Adds NetR5ClassesTest (src/tests/kits/net).

## Revert plan

Revert e8debcfb4e. Nothing depends on it; these R5 classes' round trips fail again.

## How this was tested

New `NetR5ClassesTest` (BNetBuffer message round trips of 100 and 4000 bytes with data after them, BNetBuffer and BNetAddress archives through instantiate_object(), BNetAddress from an empty archive, BNetEndpoint::Error() after a failed Bind()). Built libbnetapi.so from main and from main with all seven libnetapi branches applied (each test checks only its own change), the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 10 failures | pass |
| x86_gcc2, gcc2 | 10 failures | pass |
| x86_gcc2, x86 | 10 failures | pass |

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
