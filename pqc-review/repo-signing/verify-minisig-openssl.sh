#!/bin/sh
# Verify a minisign "ED" (prehashed) signature with the openssl CLI only.
# usage: verify-minisig-openssl.sh <file> <file.minisig> <minisign public key base64>
# Proves RenkuOS can check Haiku's repo.minisig with the OpenSSL it already ships.
set -e
f=$1; m=$2; pub=$3; t=$(mktemp -d)
echo "$pub" | base64 -d > $t/pub.bin
sed -n 2p "$m" | base64 -d > $t/sig.bin
sed -n 4p "$m" | base64 -d > $t/gsig.bin
[ "$(head -c 2 $t/sig.bin)" = "ED" ] || { echo "not a prehashed (ED) signature"; exit 1; }
[ "$(head -c 10 $t/pub.bin | tail -c 8 | od -An -tx1)" = "$(head -c 10 $t/sig.bin | tail -c 8 | od -An -tx1)" ] \
	|| { echo "key id mismatch"; exit 1; }
{ printf '\060\052\060\005\006\003\053\145\160\003\041\000'; tail -c 32 $t/pub.bin; } > $t/pub.der
openssl pkey -pubin -inform DER -in $t/pub.der -out $t/pub.pem
tail -c 64 $t/sig.bin > $t/s64.bin
openssl dgst -blake2b512 -binary "$f" > $t/h.bin
openssl pkeyutl -verify -pubin -inkey $t/pub.pem -rawin -in $t/h.bin -sigfile $t/s64.bin
{ cat $t/s64.bin; sed -n 3p "$m" | sed 's/^trusted comment: //' | tr -d '\r\n'; } > $t/g.msg
openssl pkeyutl -verify -pubin -inkey $t/pub.pem -rawin -in $t/g.msg -sigfile $t/gsig.bin
sed -n 3p "$m"
rm -rf $t
