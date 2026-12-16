Howdy!

Thanks for the review. I force-pushed 249304ee7a, which is still one commit.

- **`BUrl(const BPath&)`:** You're right. That constructor asks `SetUrlString()` to encode the path, but the encoded result is thrown away, so the path stays raw. The commit message and the description now say that a URL made this way from a name like `100%41.txt` now names another file, and that WebPositive is the only caller in the tree. I left the `encode` flag alone on purpose. Making it work in general would encode a second time every URL from a caller that already passes an encoded string, because `BUrl(const char*)` asks to encode by default. A narrower follow-up could make only `BUrl(const BPath&)` encode its path, since a file path is never already encoded. That would be a separate PR.
- **Test:** I added `FileTest::EncodedPathTest` to the same commit. It makes a temporary folder, requests `My%20File.txt`, `50%25.txt` and `a+b.txt` and checks what they contain, then requests a `%00` path and checks for `B_BAD_VALUE`. I built it with UnitTester against libnetservices from main and from this change, on x86_gcc2 and x86 (one VM) and x86_64 (another VM):

| | main | this change |
|---|---|---|
| `ServiceFileTest: Stop requests` | passes | passes |
| `ServiceFileTest: Percent-encoded paths` | fails at the first request (`My%20File.txt`) | passes |

The results were the same on all three architectures.


🤖 Generated with [Claude Code](https://claude.com/claude-code)
