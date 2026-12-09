#!/bin/sh
# asrun.sh NAME: record which app_server runs, then seam cases and hashes -> ~/astest/res-NAME.txt
cd ~/astest || exit 1
O=res-$1.txt
{ echo "app_server: $(ps -o Team | grep -a app_server | grep -v grep | head -1)"
  ps | grep -a "app_server" | grep -v grep | head -2
  for c in "16000 64 1000 32" "16384 64 1000 32" "16385 64 1000 32" "20000 64 1000 32" "21329 100 1600 64" "60000 16 1500 16" "65536 8 1024 8" "1000 20000 32 1000"; do ./astest seam $c; done
  ./astest hash > hash-$1.txt; echo "hash lines $(wc -l < hash-$1.txt)"
} > $O 2>&1
cat $O
