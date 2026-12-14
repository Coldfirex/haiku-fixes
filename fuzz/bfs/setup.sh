# VM 101: build Haiku's jam and the bfs_shell host tool with ASan + UBSan
set -x
mkdir -p ~/bfsfuzz && cd ~/bfsfuzz
[ -d buildtools ] || git clone -q --depth 1 https://github.com/haiku/buildtools.git
(cd buildtools/jam && make -j2 > ~/bfsfuzz/jam-make.log 2>&1 && mkdir -p ~/bin && cp bin.linux*/jam ~/bin/ 2>/dev/null || cp bin.*/jam ~/bin/)
export PATH=$HOME/bin:$PATH
which jam || exit 1
[ -d src ] || git clone -q --depth 1 https://github.com/RenkuOS/Source.git src
cd src && git log -1 --format='%h %cd' && mkdir -p generated && cd generated
../configure --host-only > ~/bfsfuzz/configure.log 2>&1; echo "configure rc $?"
SAN="-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1"
jam -q -j2 -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" '<build>bfs_shell' > ~/bfsfuzz/jam-bfs.log 2>&1; echo "jam rc $?"
tail -5 ~/bfsfuzz/jam-bfs.log
ls -l objects/linux/*/release/tools/bfs_shell/bfs_shell 2>/dev/null || find . -name bfs_shell -type f
echo SETUP-DONE
