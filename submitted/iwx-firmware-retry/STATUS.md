# iaxwifi200: firmware doesn't start after a quick restart

PR: https://github.com/RenkuOS/Source/pull/2594 (opened ready for review 2026-12-31), branch iwx-firmware-retry, commits 12f320ca05 and 1712ec179c, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue about it (searched by driver, card and message), dupcheck.ps1 lists nothing. The Haiku, OpenBSD and FreeBSD copies looked at don't ask the firmware before the reset. Linux (v6.6, v6.12, master) does, and retries. Separate from the driver update in TODO.md.

## Results

Laptop with an AX210 (8086:2725), x86_64, hrev60072+4281 (built 2026-12-25), only the driver replaced; loaded file checked by md5 in each run, stock restored after each.

| Run | Driver | Rounds with an address | Failed first starts |
|---|---|---|---|
| 1 | logging, retry | 60 of 60 | 5 of 254 |
| 2 | logging, retry, reads the error log | 60 of 60 | 3 of 252 |
| 3 | retry only | 60 of 60 | 8 of about 250 |
| 4 | logging, asks the firmware first | 100 of 100 | 0 of 409 |
| 5 | version before the last review change | 60 of 60 | 0 (starts not counted) |
| 6 | the PR's code before the review note (a2088eab7f) | 60 of 60 | 0 (starts not counted) |

- Each failed start worked on the second try. In runs 1 and 2, all 8 failures came about 6 ms after a stop (380 such starts), none after longer pauses.
- Error log in run 2, 3 of 3: UMAC assert 0x2000031D, LMAC 0x71, about 0.14 s after the start. Meaning not found, cause in the firmware not known.
- x86_gcc2h: built only (VM 109), no such card there.

Reviews: merged agent on Opus: no blockers, one finding fixed (a late answer left the "firmware runs" flag set). /code-review high: one finding fixed (an error interrupt in a failed start could restart the interface after a successful retry). Re-review of these changes: no blockers, commit message extended; after it, only two comments reworded.

## Review note, 2026-12-31

Automated review of a2088eab7f by DruSatori: pass, one minor note: iwx_intr(), used with MSI, still scheduled a restart after a firmware error during a start. Fixed in 1712ec179c with the same check as in iwx_intr_msix(); commit message narrowed to firmware errors before the firmware has reported back. Re-review (merged agent on Opus, changes only): no blockers. GitHub builds for x86_64, x86_gcc2h and arm64 pass; the new lines were not run, the laptop uses MSI-X.

## Open

- By reading only, left as it is: a hardware error during a start with MSI still stops the interface after it, and a firmware that reports a bad status is not started again.
- Never seen, by reading only: an error interrupt during a start, and all three starts failing.
- Not tested: other card families (retry only), MSI, suspend and resume.
- Older, by reading only, not reproduced, for later: iwx_stop_device() frees pnvm_seg_dma[] but doesn't reset pnvm_segs and pnvm_size. It matters only for firmware with a fragmented PNVM; on this card pnvm_segs was 0.
