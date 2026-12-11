#!/bin/sh
# build.sh : build DragonFly's NVMM test/demo programs on RenkuOS (calc-vm, toyvirt, smallkern)
set -e
D=$(cd "$(dirname "$0")" && pwd); O=$D/out; mkdir -p $O/sk
GI=$(gcc -print-file-name=include)
NV="-I$HOME/nvmm/src/headers/libs/nvmm -I$HOME/nvmm/src/src/libs/nvmm"
gcc -O2 -g -std=gnu99 -Wall -D_DEFAULT_SOURCE $NV -I/boot/system/develop/headers/bsd -o $O/calc-vm $D/calc-vm.c -lnvmm -lbsd
gcc -O2 -g -std=gnu99 -Wall -D_DEFAULT_SOURCE $NV -I$D/compat-user -include $D/compat-user/toyvirt_compat.h -I/boot/system/develop/headers/bsd -o $O/toyvirt $D/demo/toyvirt/main.c $D/demo/toyvirt/elf.c $D/demo/toyvirt/toydev.c -lnvmm -lbsd
F="-g -std=c99 -Wall -mno-red-zone -ffreestanding -nostdinc -isystem $GI -I$D/compat -D__x86_64__ -D__DragonFly__ -U__HAIKU__ -fno-pie -fno-pic -fno-stack-protector -fno-asynchronous-unwind-tables -mno-sse -mno-mmx -mfpmath=387"
# -mno-sse: gcc 15 clears small structures with SSE stores, which fault (#NM) before
# smallkern clears CR0.TS (locore sets it) and before it has an IDT: the guest triple-faults.
# The guest FPU test (a float in trap()) then runs on the x87.
# main.c gets an fninit after its clts(): with -mno-sse the float in trap() is x87, and the
# x87 reset state has every exception unmasked, so the first fadd would raise #MF in a loop.
sed "s/^\tclts();/\tclts(); __asm__ volatile(\"fninit\");/" $D/demo/smallkern/main.c > $O/sk/main.c
grep -q fninit $O/sk/main.c || { echo "build.sh: fninit not inserted" >&2; exit 1; }
for s in console.c locore.S trap.S; do gcc $F -c -o $O/sk/${s%.*}.o $D/demo/smallkern/$s; done
gcc $F -I$D/demo/smallkern -c -o $O/sk/main.o $O/sk/main.c
ld -o $O/smallkern -X -z max-page-size=0x100000 -Ttext 0x100000 -T $D/demo/smallkern/smallkern.ldscript $O/sk/*.o
file $O/smallkern 2>/dev/null || true
