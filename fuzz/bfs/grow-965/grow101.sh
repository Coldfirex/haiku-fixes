# VM 101: bfs_shell of main and of main + all 11 open BFS PRs, grow tests with ASan + UBSan
export PATH=~/bin:$PATH ASAN_OPTIONS=detect_leaks=0; cd ~/growt || exit 1
cd src || { echo FAILED; exit 1; }; ALL=$(git rev-parse FETCH_HEAD)
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"; J=src/add-ons/kernel/file_systems/bfs/Journal.h
for k in all main; do git checkout -q -f $([ $k = all ] && echo $ALL || echo $ALL~1); perl ~/growt/log.pl $J || { echo "FAILED pl"; exit 1; }; perl -pi -e "s{^size_t strlcpy}{__attribute__((no_sanitize(\"address\"))) size_t strlcpy}" src/system/libroot/posix/musl/string/strlcpy.c; grep -c no_sanitize src/system/libroot/posix/musl/string/strlcpy.c; find generated/objects -path '*bfs_shell*' -name '*.o' -delete 2>/dev/null
(cd generated && jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/growt/jam-$k.log 2>&1); echo "$k jam rc $?"; cp generated/objects/linux/x86_64/release/tools/bfs_shell/bfs_shell ~/growt/bfs_shell.$k || { tail -15 ~/growt/jam-$k.log; echo FAILED; exit 1; }; done
cd ~/growt; for k in all main; do echo "$k: WRAPTEST $(strings bfs_shell.$k | grep -c WRAPTEST), 'is not on the volume' $(strings bfs_shell.$k | grep -c 'is not on the volume')"; done; md5sum bfs_shell.*
cat > wrap.sh <<'W'
# the bitmap takes most of the log, whose first block is then more than twice its size
S=$1; I=$HOME/growt/w.img; rm -f $I; truncate -s 4G $I; $S --initialize $I W "block_size 1024" > /dev/null 2>&1; rm -rf $HOME/growt/wd; mkdir $HOME/growt/wd; for i in $(seq 1 600); do head -c $((i * 37)) /dev/urandom > $HOME/growt/wd/f$i; done
truncate -s $((3400 * 8 * 1048576)) $I; (echo info; echo "resizefs $((3400 * 8 * 1048576))"; for r in 1 2 3 4; do echo "cp -r :$HOME/growt/wd /myfs/d$r"; done; echo info; echo quit) | $S $I > w.txt 2>&1
grep -i 'resiz\|log\|runtime error\|Sanitizer\|panic' w.txt | grep -v WRAPTEST | sort | uniq -c | head -12; echo "too many free blocks counted: $(grep -c WRAPTEST w.txt) times; $(grep -m1 -o 'WRAPTEST.*' w.txt)"
printf 'checkfs\nquit\n' | $S $I 2>&1 | grep -i 'blocks\|error\|nodes checked\|invalid' | grep -v runs | tr -s ' \t' ' '; rm -rf o; mkdir o; printf "cp -r /myfs/d4 :$HOME/growt/o/\nquit\n" | $S $I > /dev/null 2>&1; diff -r wd o/d4 > /dev/null && echo "files identical" || echo "FILES DIFFER"; rm -rf $I o wd
W
for k in main all; do echo "=== wrap test, $k"; bash wrap.sh ./bfs_shell.$k; done
cd src; for k in all main; do for bs in 2048 1024 4096; do [ $k$bs = main1024 -o $k$bs = main4096 ] && continue; echo "=== grow_test $k, block size $bs"; BS=$bs timeout 2400 sh src/tests/add-ons/kernel/file_systems/bfs/grow/grow_test.sh ~/growt/bfs_shell.$k ~/growt 2>&1 | cut -c1-220; done; done; echo GROWEND
