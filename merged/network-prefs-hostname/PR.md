## Summary

Problems in the hostname panel of the Network preferences. This was part of #2529 and is now separate, as asked for in its review.

| | Before | With this change |
|---|---|---|
| Hostnames like `my host`, `-host` or `a..b` | saved | refused with an explanation, the old name is kept |
| The hostname can't be saved | no message | an alert with the reason |
| Reverting a hostname | not possible | restores the name from when the panel was first opened |

Letters, digits, and hyphens are allowed, in parts of up to 63 characters separated by dots, and 253 characters in total (RFC 952, RFC 1123 section 2.1, RFC 1035). A part can't start or end with a hyphen. Spaces around the name are removed.

## Revert plan

Revert commit 1efdc5aa9f. Nothing else depends on it, and the format of the hostname file is unchanged.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. A test program showed the real window with the add-on, built without and with this change, and applied names through the panel. The results were the same on both architectures.

- **Invalid names:** an empty name and 10 others: with a space, an underscore, a hyphen at either end, an umlaut, an empty part, a trailing dot, a part of 64 characters, and 254 and 300 characters in total. Without the change, the 10 were saved, the longest one cut off at 255 characters, and the empty one was ignored without a message. With it, each of the 11 brought up the alert and the old name was kept.
- **Valid names:** 5 names, among them ones with a part of 63 characters, 253 characters in total, and spaces around the name.
- **Revert** restored the original name, and the Revert button is greyed out afterwards.
- **Errors:** the hostname file was replaced by a directory. The alert said "Could not save the hostname: Is a directory".
- **The application itself**, with the add-on built from this branch, opened its window and quit normally.

After the review, the Revert button and the limits in the alert text were changed. All names, Revert, and the save error were run again on hrev60072+4859 (built 2026-12-29), x86_64 and x86_gcc2h, against the previous version. The only difference is that the Revert button was still active after use before, and is greyed out now.

## Known limits

- Names with an underscore are refused, as the RFCs don't allow them. An existing one is kept until another name is applied.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

