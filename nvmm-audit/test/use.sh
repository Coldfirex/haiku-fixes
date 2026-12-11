#!/bin/sh
# use.sh <variant|none> : install ~/nvmm/bin/<variant>/nvmm as the non-packaged nvmm driver
# (none = remove the override), then reboot. Marker process detects the reboot.
N=/boot/system/non-packaged/add-ons/kernel/drivers
rm -f $N/bin/nvmm $N/dev/misc/nvmm
if [ "$1" != none ]; then
	mkdir -p $N/bin $N/dev/misc
	cp ~/nvmm/bin/$1/nvmm $N/bin/nvmm && ln -s ../../bin/nvmm $N/dev/misc/nvmm || exit 1
fi
echo "$1" > ~/nvmm/current-variant
sync
(sleep 999998 &)
shutdown -r -q > /dev/null 2>&1 &
