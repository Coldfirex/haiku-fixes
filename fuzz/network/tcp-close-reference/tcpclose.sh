# tcpclose.sh <runs>: the PR watcher's quitstress (server: shutdown + close; client: close at any time), n runs of 300 rounds
cd ~/b24; for i in $(seq 1 $1); do timeout 120 ns2-x86_64-fixA/nstest quitstress 300 > ~/b64/t/tc.out 2>&1; echo "run $i rc $? $(tail -1 ~/b64/t/tc.out | cut -c1-100)"; done; echo "TCP sockets left: $(netstat 2>/dev/null | grep -c tcp)"; echo TCEND
