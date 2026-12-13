#!/bin/sh
# Copy the first HARDWARE_RANDOM_X86 block out of Random.cpp into hwblock.inc,
# renaming the real instruction wrappers so rdtest.cpp can wrap them.
# Usage: sh extract.sh path/to/src/system/kernel/util/Random.cpp
awk '/^#ifdef HARDWARE_RANDOM_X86$/ && !s {s=1; next}
	s && /^#endif.*HARDWARE_RANDOM_X86/ {exit} s' "$1" \
	| sed 's/^rdrand32(uint32& value)$/real_rdrand32(uint32\& value)/; s/^rdseed32(uint32& value)$/real_rdseed32(uint32\& value)/' \
	> hwblock.inc
grep -c real_rd hwblock.inc
