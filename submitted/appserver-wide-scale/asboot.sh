#!/bin/sh
# asboot.sh main|fix|off: select the app_server for the next boot and reboot.
F=/boot/system/settings/user_launch/zz-astest
mkdir -p /boot/system/settings/user_launch
case "$1" in
off) rm -f "${F:?}" ;;
*) printf 'service x-vnd.Haiku-app_server {\n\tenv /system/boot/SetupEnvironment\n\tlaunch /boot/home/astest/as-%s/app_server\n}\n' "$1" > "$F" ;;
esac
ls -la /boot/system/settings/user_launch; sync
(sleep 999998 &)
shutdown -r &
