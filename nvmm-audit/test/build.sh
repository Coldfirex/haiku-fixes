#!/bin/sh
# build.sh : build the in-tree NVMM tests and nvstress on RenkuOS against the installed libnvmm.
# Needs the source tree's headers/libs/nvmm and src/libs/nvmm in ~/nvmm/src (git archive).
set -e
I="-I$HOME/nvmm/src/headers/libs/nvmm -I$HOME/nvmm/src/src/libs/nvmm -I/boot/system/develop/headers/bsd -D_DEFAULT_SOURCE"
T=$HOME/nvmm/src/src/tests/add-ons/kernel/drivers/nvmm
cd ~/nvmm
gcc -O2 -Wall $I -I$T -o io_assist $T/h_io_assist.c $T/h_io_assist_asm.S -lnvmm -lbsd
gcc -O2 -Wall $I -I$T -o mem_assist $T/h_mem_assist.c $T/h_mem_assist_asm.S -lnvmm -lbsd
gcc -O2 -Wall $I -I$T -o preempt_race $T/h_preempt_race.c -lnvmm -lbsd
gcc -O2 -Wall $I -o nvstress nvstress.c -lnvmm -lbsd
