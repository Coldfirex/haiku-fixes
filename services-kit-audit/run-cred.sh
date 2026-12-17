#!/bin/bash
# one.sh <arch> <tree>: the five credential tests
cd ~/prw; B=~/prw/out-$1-$2/sktest
case $1 in x86) run="setarch x86" ;; *) run="" ;; esac
md5sum $B
for t in credredirect credsame credport "credscheme $HOME/prw/both.pem" authscope; do
	echo "### $1 $2: $t"; $run timeout -s KILL 40 $B $t; echo "(exit $?)"; done
