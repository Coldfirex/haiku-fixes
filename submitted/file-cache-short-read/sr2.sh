cd ~/b111; md5sum /boot/system/kernel_x86 | cut -c1-8; for t in hogs sr2; do setarch x86 gcc -O2 -o $t $t.c || { echo "NOT BUILT"; exit 1; }; done
setarch x86 gcc -O2 -o hogs hogs.c; ./hogs 1500 20 > /dev/null # leaves pages of a known kind (bytes 0x01) behind
for r in 1 2 3; do echo "-- memory free $r"; ./sr2 ~/b111/f2.dat 60 1024 6; done
for r in 1 2 3; do echo "-- memory low $r"; ./hogs 40 135 > hogs.out & h=$!; sleep 8; ./sr2 ~/b111/f2.dat 120 1024 6; wait $h; tr '\n' ';' < hogs.out; echo; done; rm -f f2.dat; sync; echo SR2END
