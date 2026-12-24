# b330r.sh: resume b330 in ~/b330/src (zstd 1.5.7 build packages from the HaikuPorts repo, same md5 as the installed
# system packages; 404 on the build-packages CDN). #1959 v4 + checkfs message a568c2267b -> ds.v4, ds.msg, bfs_shell.
export LIBRARY_PATH=/boot/system/non-packaged/develop/lib:/boot/system/develop/lib:/boot/system/lib
cd ~/b330/src || exit 1; F() { find generated/objects -path "*$1" -type f | head -1; }
J() { for t in 1 2 3; do (cd generated; jam -q -j3 "$1" > ~/b330/jamr-$2.$t.log 2>&1); r=$?; [ $r = 0 ] && break; done; echo "$2 rc $r (try $t)"; [ $r = 0 ] || { grep -m10 "error\|ERROR" ~/b330/jamr-$2.$t.log; exit 1; }; }
git log --oneline -1 | grep -q "don't repair the block bitmap" || { echo "UNEXPECTED HEAD"; exit 1; }
J '<disk_system>bfs' ds4; cp "$(F disk_systems/bfs/bfs)" ~/b330/out/ds.v4
git -c user.name=t -c user.email=t@t am -q ~/b330/0002b.patch || { echo "am msg FAILED"; exit 1; }
echo "tree $(git rev-parse HEAD^{tree} | cut -c1-10) commits $(git log --oneline f3caf70166..HEAD | wc -l)"
find generated/objects -name BFSAddOn.o -delete; rm -f "$(F disk_systems/bfs/bfs)"; J '<disk_system>bfs' dsm; cp "$(F disk_systems/bfs/bfs)" ~/b330/out/ds.msg
echo "warnings BFSAddOn: $(cat ~/b330/jamr-dsm.*.log | grep -c 'BFSAddOn.cpp.*warning')"
J '<build>bfs_shell' sh; echo "warnings command_checkfs: $(cat ~/b330/jamr-sh.*.log | grep warning | grep -c command_checkfs); compiled: $(cat ~/b330/jamr-sh.*.log | grep -c command_checkfs)"
echo "strings: msg $(strings ~/b330/out/ds.msg | grep -c 'repaired completely'), v4 $(strings ~/b330/out/ds.v4 | grep -c 'repaired completely')"
cd ~/b330/out; md5sum ds.v4 ds.msg | cut -c1-8,33-; echo B330END
