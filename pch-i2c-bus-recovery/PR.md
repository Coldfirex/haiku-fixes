# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: pch_i2c: recover the bus after a timed-out transfer

Target: RenkuOS/Source `main`. One commit: `pch_i2c.cpp` and `pch_i2c_hardware.h`.

When a read timed out, exec_command_unlocked() returned with the
remaining read commands still queued and no STOP sent. The DesignWare
controller then holds SCL low waiting for more commands (MST_ON_HOLD)
and IC_STATUS keeps reporting activity, so every later transfer gave up
with B_BUSY. i2c_hid turns that into B_DEV_NOT_READY and the touchpad
stays dead until reboot (seen on a Dell XPS 15 9560).

Add recover_bus(), which aborts the transfer through IC_ENABLE.ABORT and
disables the controller to flush both FIFOs, as Linux does in
`__i2c_dw_disable()`. Call it after a read or STOP_DET timeout, and when a
new transfer finds the bus still active. Also log the raw interrupt
status when a read times out, to show why the device went quiet.

## How this was tested

Dell XPS 15 9560 (i7-7700HQ, Elan I2C-HID touchpad), RenkuOS hrev60072+1418.
Plugging or unplugging the AC adapter reproduces the hang every time.

| | Unpatched | Patched |
|---|---|---|
| After the AC switch | one read timeout, then "Device not ready" about 9 times a second until reboot | a burst of read timeouts, each recovered, then quiet |
| Touchpad | dead until reboot | keeps working |

The patched driver then ran for about 8 hours with six AC switches (three
unplugs, three plug-ins). Each one caused a burst of 8 to 30 recovered
timeouts, 133 in total, never "Device not ready", and nothing between the
switches. The `bus stuck` recovery path never ran; recovering right after
the timeout was enough.

Why the reads time out is not fixed here. Every timeout is mid-report (raw
interrupt status 0x500, sometimes with RX_FULL or TX_EMPTY): the transfer
started and never finished, which fits the touchpad or its rail glitching
while the laptop switches power source.
