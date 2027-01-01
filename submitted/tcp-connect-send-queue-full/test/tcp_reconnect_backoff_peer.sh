#!/bin/bash
# tcp_reconnect_backoff_peer.sh PORT (root, Linux): drop for 12 s, reset until 21.5 s, drop until 25.5 s, then normal
r() { iptables $1 INPUT -p tcp --dport $P -j ${@:2}; }
P=$1; A="REJECT --reject-with tcp-reset"
trap 'r -D DROP 2>/dev/null; r -D $A 2>/dev/null' EXIT
r -I DROP; echo ready; sleep 12; r -I $A; r -D DROP; sleep 9.5; r -I DROP; r -D $A; sleep 4
