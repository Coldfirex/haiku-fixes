#!/bin/sh
# Pull the HARDWARE_RANDOM_X86 block out of Random.cpp, renaming the real
# instruction wrappers so the harness can wrap them.
sed -n '/^#ifdef HARDWARE_RANDOM_X86$/,/^#endif	\/\/ HARDWARE_RANDOM_X86$/p' "$1" \
	| sed '1d;$d' \
	| sed 's/^rdrand32(uint32& value)$/real_rdrand32(uint32\& value)/; s/^rdseed32(uint32& value)$/real_rdseed32(uint32\& value)/' \
	> hwblock.inc
grep -c real_rd hwblock.inc
