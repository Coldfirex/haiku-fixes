#!/bin/bash
# S7: run sktest certscope against openssl s_server with a fresh
# self-signed certificate. Usage: certscope.sh <sktest binary> [setarch]
# Run after SetupEnvironment.
D=~/ska/certscope; mkdir -p $D; cd $D || exit 1
[ -f cert.pem ] || openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=sktest \
	-days 2 -keyout key.pem -out cert.pem > gen.log 2>&1
port=$((40000 + RANDOM % 20000))
openssl s_server -accept 127.0.0.1:$port -cert cert.pem -key key.pem -www -quiet \
	> server.log 2>&1 &
srv=$!
# (a bare port does not accept connections to 127.0.0.1 here)
sleep 1
$2 timeout -s KILL 30 $1 certscope $port
echo "(exit $?)"
kill $srv 2>/dev/null
wait $srv 2>/dev/null
