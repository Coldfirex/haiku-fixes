# ns.sh old|new: with the net_server of the same build
cd ~/npd; v=$1; F=/boot/system/settings/network/resolv.conf; D=out/dnstest-$v
t() { echo "## $v: $1"; shift; $D "$@" 2>&1; }
file() { echo "  file:"; sed 's/^/    | /' $F; }
pids() { ps | awk '/[n]et_server/{print $(NF-3)}'; }
start() { launch_roster stop x-vnd.Haiku-net_server > /dev/null 2>&1; sleep 1; for p in $(pids); do kill $p; done; sleep 2; echo "  net_server left: $(pids | wc -l)"; nohup ~/npd/out/net_server-$v > /dev/null 2>&1 & sleep 25; ps | grep '[n]et_server' | cut -c1-70; }
printf '# Dynamic DNS entries\n' > $F; start; echo "## $v: automatic"; file
t "own server entered in the automatic file" show mode=1 add=192.0.2.9 Apply show; file
start; echo "## $v: after net_server started again"; file
t "back to automatic" mode=0 Apply show revert show; file
t "automatic again" mode=0 Apply show; file
p=$(pids | head -1); kill -STOP $p; t "net_server does not answer" mode=0 Apply show; kill -CONT $p; sleep 2; file
mkdir $F.new; t "net_server cannot write" show mode=1 add=192.0.2.9 Apply mode=0 Apply show; file; rmdir $F.new
echo NS $v END
