CodyCam: read Telnet commands in FTP replies byte by byte

Follow-up to #1199, from atomozero's review there.

FtpClient::_GetReplyLine() read each byte with `Receive(&c, 1)` into an
`int`, which sets only the low byte and so works on little-endian CPUs
only. Its `case EOF:` could never match a received byte, and the reads
after an IAC were not checked, so a closed connection left a stale value
to act on.

This change reads into an `unsigned char` through a small
`_ReceiveByte()` helper and treats a failed read as the connection
closing. While in that code, it follows RFC 854:

- DO and DONT take one option byte. The old code read two, so it lost
  the first character after the command and answered it as an option.
- WONT and DONT are no longer answered. We never enable an option, and
  RFC 854 says not to acknowledge a request for the state we are
  already in.
- IAC IAC is the data byte 255. Other commands (NOP, GA...) carry no
  data and no longer end up in the reply text.
- A bare 0xEC (Telnet EOF without IAC) is ordinary data. It used to end
  the line, which breaks UTF-8 replies (RFC 2640).

BSD ftp(1) handles WILL/DO the same way. Haiku has the same code.

## Revert plan

One commit touching only src/apps/codycam/FtpClient.{cpp,h}:
`git revert` it. Nothing else depends on `_ReceiveByte()`.

## How this was tested

A test program, `ftpiac`, calls `_GetReplyLine()` against a fake server
on 127.0.0.1 that sends 11 byte sequences (WILL, DO, WONT, DONT, IAC
IAC, NOP, bare 0xEC, IAC EOF, and the connection closing after IAC,
after IAC DO and in the middle of a line). It checks both the line
returned and the bytes the client sent back, with a 5 s alarm for
hangs. It was run before and after this change:

| | stock (#1199) | this change |
|---|---|---|
| x86_64, gcc 15.3 (VM) | 6/11 | 11/11 |
| x86_gcc2 hybrid, gcc 2.95.3 (VM) | 6/11 | 11/11 |

The stock failures are do, wont, dont, nop and bare-0xec, as described
above. The endianness problem itself can't be shown on x86, but the
`int` is gone.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
