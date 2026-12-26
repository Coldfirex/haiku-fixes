# runtime_loader: length of symlink targets
PR #2227, branch runtime-loader-link-length = 41acc702db. Owner pr-watch. DRAFT until a run on real hardware and under load (REVIEW.md section 4); laptop free after 2026-12-27 evening.
Ported from air/OS 9abe7bbba4 (MIT), without its change of empty search path entries. haiku/haiku and R5OS have the old code.
Tests (VM 110, hrev60072+3596): old loader crashes with links of 497 and 1000 bytes on 32-bit, 1000 bytes on x86_64; new loader (installed, restarted, md5 checked) passes all 10 cases on both. evidence/.
Reviews: the first version subtracted the program directory twice for %A and $ORIGIN; fixed with a separate count of the space left. Second round of all four reviews: nothing left to fix. Sibling with the same mistake in BEntry: #2101 (open).
