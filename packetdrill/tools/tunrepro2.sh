#!/bin/sh
# Control: same as tunrepro.sh, but tun/1 stays up, so the tunnel module
# keeps a reference and is not unloaded when tun/0 goes away.
gifa=$1
ifconfig tun/1 10.97.0.1 netmask 255.255.0.0 up; echo "tun1 add=$?"
ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up; echo "tun0 add=$?"
( exec 3<> /dev/tun/0; exec sleep 5 ) &
sleep 1
ifconfig --delete tun/0; echo "delete tun0 while open=$?"
ls /dev/tun/
$gifa | tail -1
sleep 6; echo "holder exited"
ls /dev/tun/
ifconfig tun/0 10.98.0.1 netmask 255.255.0.0 up; echo "re-add tun0=$?"
$gifa | tail -1
ifconfig --delete tun/0; echo "delete tun0=$?"
ifconfig --delete tun/1; echo "delete tun1=$?"
ls /dev/tun/ 2>&1
$gifa | tail -1
