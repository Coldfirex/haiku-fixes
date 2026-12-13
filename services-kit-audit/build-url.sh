#!/bin/bash
# B1: build urltest against a Url.cpp plus the tree's Url.h.
# Usage: build-url.sh <arch> <Url.cpp> <out name>
#   arch gcc2|x86|x86_64; Url.h from main is put in ~/ska/urlhdr.
W=~/ska
arch=$1; src=$2; name=$3; t=${T:-urltest}
case $arch in x86) run="setarch x86" ;; *) run="" ;; esac
out=$W/url-$arch-$name; mkdir -p $out
INC="-I$W/urlhdr -I$W/src/headers/os/support -I$W/src/headers/private/support -I$W/src/headers/private/shared"
$run g++ -O1 -g -Wno-multichar $INC $W/$t.cpp $src -o $out/$t -lbe \
	> $out/build.err 2>&1 || { echo "$arch $name: build FAILED"; grep -i error $out/build.err | head -5; exit 1; }
echo "built $out/$t"
