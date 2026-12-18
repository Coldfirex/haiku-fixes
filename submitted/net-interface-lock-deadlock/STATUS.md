
## Seen again 2026-12-18 (PR watcher, many-disks test on VM 108, stock 2732)
4 of 36 cold boots of VM 108 with 9 extra disks hung without network. The kernel debugger showed this deadlock:
device consumer 194 (receive lock held) waiting for the interface lock in AddressForDestination(), DHCPv6 200
(interface lock held, CreateDomainDatalinkIfNeeded) waiting for the receive lock in register_device_handler().
Stacks: many-disks-stability/phase2-108/hang-kdl-stacks.txt.
