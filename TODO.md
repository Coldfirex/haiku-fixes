# Known issues, not started

Found while testing other fixes. No patch yet.

## net_server: deadlock when the interface profile changes during DHCP

Seen 2026-11-30 on the Proxmox VM, RenkuOS main c8667a33. Stock and
patched net_server (net-server-reapply-gateway) both hang the same way;
stock 3 of 3, so it is not caused by that patch.

Repro (VM, net_server running):

1. Static IPv4 profile in /boot/system/settings/network/interfaces.
2. Rewrite the file with a static profile without a gateway, wait ~6 s.
3. Rewrite it with a DHCP profile (`address inet { auto_config true }`).
4. net_server stops answering: no DHCP packets are sent, later settings
   changes are ignored, `hey` to it hangs. The address stays, so SSH works.

Backtraces (Debugger -c --team, over ssh -tt):

- main thread: MessageReceived -> _ConfigureInterfacesFromSettings ->
  _ConfigureInterface -> _QuitLooperForDevice -> BLooper::Quit(), waiting
  for the autoconfig looper thread.
- autoconfig looper ("/dev/net/virtio/0"): ~AutoconfigLooper ->
  _RemoveClient -> ~DHCPClient, waiting for the negotiator thread.
- "DHCP negotiator": DHCPClient::_Negotiate -> BMessenger::SendMessage()
  with a reply, to the main thread, which never answers.

Each settings update calls _QuitLooperForDevice() for a non-auto-configured
message, so a second update while DHCP is still starting is enough.
A fix has to break the cycle without losing what _Negotiate() uses the
reply for (configuring the interface and the resolver).

Note: `Debugger -s` (save report) kills the team when it exits; use the
CLI and answer "r" (resume) at quit.

## net_server: no address at boot, one CPU at 100%

Seen once on 2026-11-30 on the VM with the udp-unicast-enqueue overlay.
DHCP_OFFER and DHCP_ACK were received, then "DHCP status = Bad port ID",
a retry, and net_server spun. Restarting net_server 10 times did not
reproduce it. Probably not the deadlock above: that one leaves the
threads waiting, not spinning. Not investigated (on request).
