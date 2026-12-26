A `\u` escape in JSON has exactly four hexadecimal digits. For a character above U+FFFF, such as an emoji, `BJsonTextWriter` made five or six digits and wrote the first four: U+1F600 came out as `\u1f60`, which is a different character. The text was damaged without an error. The terminating null byte also went past the end of the small buffer.

Now such a character is written as a UTF-16 surrogate pair (`\ud83d\ude00`), as RFC 8259, section 7, describes. Other characters are written as before.

HaikuDepot writes user ratings with this class, so an emoji in a rating was sent as something else. It also sends the user name and password this way. If someone made an account in HaikuDepot with such a character in the password, the server got the damaged one, and logging in would fail after this change until the password is reset. I don't know if the server accepts such passwords at all.

#2029 fixes the other direction, reading surrogate pairs. The two don't depend on each other and don't touch the same files. Haiku has the same code.

Size: +11/-1, and four more cases in the existing test.

## Revert plan

Revert the commit. Nothing else depends on it.

## How this was tested

`JsonTextWriterTest` has new cases for U+1F600, for the first and the last character that need a pair (U+10000 and U+10FFFF), and for U+FFFD and U+FFFF, which don't need one.

In a VM, with the JSON tests of the UnitTester (`JsonTextWriterTest`, `JsonEndToEndTest`, `JsonToMessageTest`, `JsonErrorHandlingTest`), built from the same tree without and with the change:

| | without | with |
|---|---|---|
| x86_64 (gcc 15.3) | `TestString` fails: `\u1f60` instead of `\ud83d\ude00` | all pass |
| x86_gcc2h | `TestString` fails in the same way | all pass |

On x86_gcc2h I also built the writer into a small program with both compilers. Without the change, the one built with gcc 15.3 never ended (stopped after 60 seconds), and the one built with gcc 2.95 wrote the wrong text. With the change, both pass.

I did not send a rating from HaikuDepot.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
