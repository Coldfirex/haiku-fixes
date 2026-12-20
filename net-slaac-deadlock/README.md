Already fixed: this is RenkuOS #1529 (merged, "network/stack: don't hold the receive lock while a handler runs"),
the same two threads and locks. The VMs' stock 2732 predates it. Seen 2026-12-19 on VM 108 (KDL output here); my
search for an open PR then missed #1529. Nothing to do.
