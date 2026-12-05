# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: network: keep the static gateway across interface down/up

Target: RenkuOS/Source `main`. Two commits:
  net_server: restore static default route when interface goes up
  Network: show the saved gateway when there is no default route
Branch: Coldfirex/Source `network-static-gateway`.
(Also covers network-prefs-gateway-fallback/.)

Taking an interface down (`ifconfig down`, or Disable/Enable in Network
preferences) drops its default route, and bringing it up again only
recreates the host and subnet routes. With a static IPv4 setup the
machine then has no default route until reboot, and Network preferences
shows an empty Gateway field; pressing Apply then saves the settings
without the gateway.

- net_server watches interface changes and, when an interface goes from
  down to up, adds the default route again for every static address in
  its settings that has a gateway. DHCP addresses are left alone.
- Network preferences shows the gateway from the saved settings when
  there is no default route, so Apply keeps it. Clearing the field still
  removes it.

https://dev.haiku-os.org/ticket/16349
https://dev.haiku-os.org/ticket/9695

## How this was tested

Proxmox/QEMU VM, x86_64, static IPv4 profile with a gateway; net_server
and Network built from main with and without these commits.

net_server, `ifconfig down` then `up`:

| | Unpatched | Patched |
|---|---|---|
| Default route after down/up | gone (2 of 2) | restored (5 of 5) |
| Static profile without a gateway | no route | no route |
| DHCP profile | route gone (#9695) | same, DHCP left alone |

Network preferences, after down/up with the route gone:

| | Unpatched | Patched |
|---|---|---|
| Gateway field | empty | 192.168.250.254 (saved) |
| Apply | gateway removed from settings | gateway kept |
| Clear the field, Apply | n/a | gateway removed |
