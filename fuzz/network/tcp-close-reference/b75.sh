# b75.sh: network stack with a longer window in close() (TEST ONLY), with the tcp module stock (tw) and fixed (tf); tp = fixed tcp with the normal stack
export LIBRARY_PATH=/boot/system/non-packaged/develop/lib:/boot/system/develop/lib:/boot/system/lib
cd ~/b64/src || exit 1; N=src/add-ons/kernel/network; O=generated/objects/haiku/x86_64/release/add-ons/kernel/network; T=$N/protocols/tcp/TCPEndpoint.cpp; K=$N/stack/net_socket.cpp; cp $T ~/b64/tcp.orig; cp $K ~/b64/nsock.orig
mk() { sleep 2; touch $3; (cd generated; jam -q -j3 $2 > ~/b64/jam-$1.log 2>&1); echo "$1 rc $?"; grep "error:" ~/b64/jam-$1.log | head -4; cp $O/$4 ~/b64/out/$1; }
mk tcp.stock tcp $T protocols/tcp/tcp; git apply ~/b64/b75/tcp.patch || { echo APPLYFAILED; exit 1; }; mk tcp.fix tcp $T protocols/tcp/tcp; cp ~/b64/tcp.orig $T
perl -0pi -e 's/(\t\tprotocol = protocol->next;\n\t\}\n\n)(\tsocket->ReleaseReference\(\);\n\})/$1\tsnooze(3000);\n\t\t\/\/ TEST ONLY: a longer window\n$2/' $K; grep -c "a longer window" $K; mk stack.win stack $K stack/stack; cp ~/b64/nsock.orig $K
cd ~/b64; cmp -s out/tcp.stock out/tcp.fix && { echo "SAME TCP, APPLYFAILED"; exit 1; }; cmp -s out/stack.win out/stack.fix && { echo "SAME STACK, APPLYFAILED"; exit 1; }
pk() { rm -rf pkgdir; mkdir pkgdir; package extract -C pkgdir /system/packages/haiku-r1*.hpkg; cp out/kernel.pw pkgdir/kernel_x86_64; cp out/stack.$3 pkgdir/add-ons/kernel/network/stack; cp out/bfs.new pkgdir/add-ons/kernel/file_systems/bfs; cp out/tcp.$4 pkgdir/add-ons/kernel/network/protocols/tcp; sed -i "s/^\(version[[:space:]].*\)-[0-9]*\$/\1-$2/" pkgdir/.PackageInfo; package create -C pkgdir haiku-$1.hpkg > pkg.log 2>&1; echo "pkg $1 rc $?"; }
pk tw 9171 win stock; pk tf 9172 win fix; pk tp 9173 fix fix; md5sum out/* | cut -c1-8,33-; sync; echo B64END
