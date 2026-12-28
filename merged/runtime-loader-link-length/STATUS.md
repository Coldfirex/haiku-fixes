# runtime_loader: length of symlink targets
state: merged (RenkuOS PR 2227, merge 4f8e9546, 2026-12-27 UTC)
PR #2227, branch runtime-loader-link-length = 41acc702db. Owner pr-watch. Ready for review since 2026-12-27, approved, waiting for the merge.
Ported from air/OS 9abe7bbba4 (MIT), without its change of empty search path entries. haiku/haiku and R5OS have the old code.
Tests (VM 110, hrev60072+3596): old loader crashes with links of 497 and 1000 bytes on 32-bit, 1000 bytes on x86_64; new loader (installed, restarted, md5 checked) passes all 10 cases on both. evidence/.
Laptop (2026-12-27, build 4281 with only the loader replaced, md5 checked): 10/10 cases, 30 minutes of load with about 188,000 program starts and 29 builds, nothing failed. evidence/laptop.txt.
Reviews: the first version subtracted the program directory twice for %A and $ORIGIN; fixed with a separate count of the space left. Second round of all four reviews: nothing left to fix. Sibling with the same mistake in BEntry: #2101 (open).
