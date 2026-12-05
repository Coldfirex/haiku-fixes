# pch-i2c-bus-recovery

The touchpad on a Dell XPS 15 9560 stops completely after a while and
stays dead until reboot. Syslog:

```
KERN: pch_i2c_pci: exec_command timed out reading 34 bytes
KERN: i2c_hid: failed to fetch HID report
KERN: i2c_hid: scheduling transfer failed
KERN: i2c_hid: error waiting for report: General system error
KERN: i2c_hid: failed to fetch HID report
KERN: i2c_hid: scheduling transfer failed
KERN: i2c_hid: error waiting for report: Device not ready
... (repeats forever)
```

Cause: when a read times out, `exec_command_unlocked()` returns with the
rest of the read still queued and no STOP sent. The DesignWare I2C
controller then holds the clock line low waiting for more commands, and
`IC_STATUS` says "active" forever. Every later transfer sees that, waits
100 ms and returns `B_BUSY`. `hid_shared/HIDReport.cpp` turns `B_BUSY`
into `B_DEV_NOT_READY`, which is the endless "Device not ready".

Fix: new `recover_bus()` aborts the stuck transfer (`IC_ENABLE.ABORT`,
which sends a STOP) and disables the controller to empty both FIFOs,
the same thing Linux does in `__i2c_dw_disable()`. It is called after a
read timeout, after a STOP timeout, and when a new transfer finds the bus
still active. The read-timeout message now also prints the raw interrupt
status, to help find out why the first read timed out.

Only one file changes in the build: the `pch_i2c` kernel add-on.

The patch is against **RenkuOS/Source** (34e90a6). It does not apply to
upstream Haiku, whose `pch_i2c.cpp` is different.

Tested on the XPS 15 9560 on 2026-11-30: it fixes the dead touchpad.
See "Hardware result" below.

## Build

On the XPS, in a RenkuOS/Source checkout. If you don't have one:

```
mkdir -p /boot/home/Desktop/sources
cd /boot/home/Desktop/sources
git clone https://github.com/RenkuOS/Source renku
```

Then:

```
export HAIKU_SRC=/boot/home/Desktop/sources/renku
cd /boot/home/Desktop/sources/haiku-fixes && git pull
cd $HAIKU_SRC
git checkout -- src/add-ons/kernel/busses/i2c/pch
git pull
git apply --check /boot/home/Desktop/sources/haiku-fixes/pch-i2c-bus-recovery/pch-i2c-bus-recovery.patch
git apply /boot/home/Desktop/sources/haiku-fixes/pch-i2c-bus-recovery/pch-i2c-bus-recovery.patch
git diff --stat
```

`git diff --stat` must show `pch_i2c.cpp` and `pch_i2c_hardware.h` only.

If `generated/` does not exist yet (fresh clone), configure once:

```
mkdir -p $HAIKU_SRC/generated && cd $HAIKU_SRC/generated
../configure
```

Build only the add-on:

```
cd $HAIKU_SRC/generated
jam -q pch_i2c
find . -name pch_i2c -type f -path '*busses/i2c*'
```

The `find` prints the built file, normally
`./objects/haiku/x86_64/release/add-ons/kernel/busses/i2c/pch/pch_i2c`.

## Install (overlay) and reboot

Plug in a USB mouse before rebooting, in case the touchpad does not come
up.

```
mkdir -p ~/config/non-packaged/add-ons/kernel/busses/i2c
cp $HAIKU_SRC/generated/objects/haiku/x86_64/release/add-ons/kernel/busses/i2c/pch/pch_i2c \
   ~/config/non-packaged/add-ons/kernel/busses/i2c/pch_i2c
shutdown -r
```

After reboot, check that the patched copy is the one loaded:

```
listimage | grep pch_i2c
```

It must show `/boot/home/config/non-packaged/add-ons/kernel/busses/i2c/pch_i2c`.
If it shows `/boot/system/add-ons/...`, the overlay did not load and the
test below does not count.

## Test

Leave a terminal watching syslog, then use the laptop normally until the
touchpad would have died before:

```
tail -f /var/log/syslog | grep -E 'pch_i2c|i2c_hid'
```

What to look for:

- **Fixed:** you see `exec_command timed out reading ... raw intr stat ...`
  and/or `exec_command: bus stuck, raw intr stat ..., recovering`,
  maybe one or two `failed to fetch HID report`, then the messages stop
  and the touchpad keeps working (at most a short hiccup).
- **Not fixed:** the endless `Device not ready` loop comes back and the
  touchpad stays dead. Save the log:
  `grep -E 'pch_i2c|i2c_hid' /var/log/syslog > ~/pch_i2c-fail.txt`
- **No timeout at all for a long time:** inconclusive; it just didn't
  happen yet. Keep using it.

Either way, save the `raw intr stat` values and the `init_bus()` lines
from boot (`grep init_bus /var/log/syslog`). They say why the first read
timed out, which this patch does not fix.

## Hardware result

XPS 15 9560, RenkuOS hrev60072+1418, i7-7700HQ. Unplugging the AC
cable reproduces the hang every time.

| | stock `pch_i2c` | patched `pch_i2c` |
|---|---|---|
| after AC unplug | one read timeout, then `Device not ready` ~9x/s until reboot | 42 read timeouts in one burst, each recovered, then quiet |
| touchpad | dead until reboot | kept working |

The `bus stuck ... recovering` path never ran; recovering right after
the read timeout was enough.

Why the reads time out is still open:

- The trigger is AC unplug itself, not the scheduler switch. On the
  patched boot the scheduler was already in power saving mode from
  boot, with no errors, and unplugging still caused the burst.
- Every timeout is mid-report (e.g. 13 of 58 bytes left). Raw intr stat
  is `0x500` (ACTIVITY | START_DET), sometimes with RX_FULL or TX_EMPTY
  (`0x504`, `0x510`, `0x514`): the transfer started and never finished.
  That fits the touchpad or its rail glitching during the switch to
  battery. The burst then stops by itself.

## Remove

```
rm -f ~/config/non-packaged/add-ons/kernel/busses/i2c/pch_i2c
shutdown -r
cd $HAIKU_SRC && git checkout -- src/add-ons/kernel/busses/i2c/pch
```

If the system does not boot with the overlay: at the boot loader hold
Space (or Shift), choose **Safe mode options → Disable user add-ons**,
boot, then run the `rm` above.
