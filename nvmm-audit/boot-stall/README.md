# Boot stalls on test VMs: SOLVED (the #1529 network deadlock in stock 3365)

Moved from IN-PROGRESS.md on 2026-12-23. It ends when the test machines move to a base with #1529 (update from 2026-12-23 15:00).

t192 B: after the mkfs panic, qm reset; the boot stopped right after package_daemon verified /boot/home/config, where a good boot
publishes graphics/virtio/0 (virtio_gpu) next; no ping, CPU in HLT, 20 min. Phase A's warm reset came back fine. Suspect virtio_gpu
after a reset without power-off. Evidence: scsi-lun0-not-connected/evidence/t192-B-warm-reset-boot-stall.txt. Low priority; repeat later.
UPDATE 2026-12-21: seen again on VM 109 (t226 try 1, stock 3092, after qm shutdown + qm start, not a reset): the boot stopped after
package_daemon verified /boot/home/config, no ping, both CPUs in HLT with IF set, no panic, 15 min; fine on the next boot.
Evidence: submitted/bfs-init-remove-vnode/evidence/t226-vm109-main-dma-panic.txt (section try1). So not only after a warm reset.
UPDATE 2026-12-22 (perf-scaling, 2 more): VM 109 stock 3092 after qm rollback + start (13:30): stopped after package_daemon
verified /boot/home/config (last line a slab area), no ping, CPU HLT with IF set, 19 min; one warm reset, fine. VM 110 x86_64
stock 3365 after another session's rollback + my qm start with a serial log (15:28): stopped 6 min, no network, but NOT
clearly the same place: the serial log (kernel only, no package_daemon lines) already shows virtio_gpu frame buffer/EDID
calls, then driver probing ending in "hda: bad codec status" and a slab area. Logs kept on perf-scaling's side (scratch
bi109-hungboot-previous_syslog.txt, wk-try1-bootstall-serial.txt).

UPDATE 2026-12-22 (nvmm-audit, 1 more): VM 108 x86_64, stock 3365 + kernel 7f3c3d80 (main 41e3a916cf) + bfs #1732, after a
hard power-off (qm stop/start) in t272: the serial log ends with package_daemon verifying /boot/home/config, app_server
"desktop is not composited", EDID lines and a slab area; no ssh for 11 min, no panic. Not diagnosed (no ping/registers taken):
the test scripts now check ping, ssh banner, registers and a screendump before giving up. Log: alan-be scratch
lapn/b272/serial-t272.txt (last boot from line 8876).
UPDATE 2026-12-22 (nvmm-audit, t276): VM 108, plain main 41e3a916cf (kernel 7f3c3d80, bfs 99c19667), after a hard power cut
(qm stop/start) under a write load: same place (package_daemon verified /boot/home/config, then hda probing "bad codec
status", slab area). No ping, no ssh banner for 25 min; RIP ffffffff8017d391 = halt_idle()+1, so the CPU is idle: something
WAITS, nothing spins. Screen black 1280x800 (mode set, nothing drawn); 0 KDL prompts. Next time: t278 and later scripts
enter KDL via qm sendkey alt-sysrq-d, "paging off", teams, threads, sc of every waiting thread, then reset and go on.
- 2026-12-23 05:47 (perf-scaling): VM 110 STOCK 3365 (x86_64, ide0) stalled at boot before any test package; serial
  ends after "hda: ... No such device(80007007)" and "slab memory manager: created area", the same place as the 12-22
  VM 110 sighting. Log: nvmm-audit/boot-stall/2026-12-23-vm110-stock3365-serial.txt. So it happens on stock too.
  perf-scaling's watcher now takes registers + Alt+SysRq+D + threads/bt if it recurs.
- 2026-12-23 04:26 (t285, VM 108, #1718 r3 = main b2f4bd0324 + #1495 + r3, which HAS #1529): first KDL dump of a
  "stall". It is NOT a boot stall: app_server, Tracker, Deskbar and input_server run; only the network is dead (no ping,
  no ssh). Lock chain: SLAAC 159 holds the virtio Interface lock (CreateDomainDatalinkIfNeeded) + device_interfaces
  sLock and waits for the virtio device interface's receive_lock in register_device_deframer() (ethernet_frame_init);
  the consumer 155 waits for the Interface lock in ipv4_receive_data -> AddressForDestination; DHCPv6 160 waits for
  the Interface lock; net_server 77 (loopback_frame_init) waits for sLock; Tracker/Deskbar wait in count_interfaces().
  Same family as #1529 (merged), but the receive_lock holder is not visible: per main's code the consumer drops
  receive_lock while a handler runs (#1529) and the reader 157 is idle in virtio_net_ioctl. Capture script did not
  ask KDL for the owner. Next capture: "mutex <addr>" for every lock a thread waits on (owner), then sc of the owner.
  Dump: nvmm-audit/boot-stall/2026-12-23-t285-vm108-r3-kdl-threads.txt.
- t288 (2026-12-23, VM 108 stock 3365, idle): 60 cold boots, 60/60 with network, no dump. So it needs load or the
  post-power-cut boot of t285. Code (main): every receive_lock user is short (register/unregister handler and
  deframer, consumer drops it around handlers per #1529) except up_device_interface(), which holds it across the
  driver's up(); no thread in the dump is in any of them. Release kernels keep no mutex holder, but recursive_lock has
  a holder field after the mutex: capture scripts now also do "dl <lock> 6" (mine: kdl.sh; perf-scaling's watcher).
- SOLVED 2026-12-23 (t289, VM 108 stock 3365, first boot after a power cut; KDL with lock owners): the consumer 153
  HOLDS the device interface receive lock and the "net interfaces" lock while in ipv4_receive_data ->
  AddressForDestination, waiting for the virtio Interface lock held by SLAAC 157, which waits for the receive lock.
  That is exactly the #1529 deadlock. Stock 3365's network stack add-on is from 2026-12-19 04:35 and has no
  run_device_handler (added by #1529, merged 13:20 UTC that day), and test packages replace only kernel/bfs/fat, so
  every test machine still runs the pre-#1529 stack (t285's r3 run too: same device_consumer_thread+0x154). Main is
  fixed. No new bug. It stays until the test machines move to a base with #1529 (test-machine update at a quiet
  point). Dump: nvmm-audit/boot-stall/2026-12-23-t289-vm108-stock-kdl-owners.txt. The hda line where serial logs
  stop is only the last boot message; the system comes up without network.
- t289 second dump (2026-12-23 09:20, VM 108 stock 3365, series 6 cut 2): the same chain again (holders 153 consumer and
  157 SLAAC; consumer in ipv4_receive_data -> Interface::AddressForDestination).
