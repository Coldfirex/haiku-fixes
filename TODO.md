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

## setsockopt: MCAST_* options always fail with EINVAL

Found 2026-11-30 while testing ipv4-multicast-refs. _user_setsockopt()
(src/system/kernel/fs/socket.cpp) copies the value into a
MAX_SOCKET_OPTION_LENGTH (128) byte buffer and returns B_BAD_VALUE for
anything longer. struct group_req is 136 bytes on x86_64 and
group_source_req is larger, so MCAST_JOIN_GROUP, MCAST_LEAVE_GROUP and the
source variants (RFC 3678) can never be used from userland, IPv4 and IPv6.
Same in Haiku master; _user_getsockopt has the same limit. Likely fix:
raise the limit to at least sizeof(struct group_source_req).

## HaikuWebKit: synchronous XMLHttpRequest can freeze WebPositive for good

Found 2026-12-01 on the VM (haikuwebkit 1.10.0-2) with
https://mmatechnical.com/download-test-files/ open: the page loads, then a
script timer sends a synchronous XHR and WebPositive stops responding
(cannot navigate or quit; kill -9 needed). Backtrace of the app thread,
which is WebKit's main thread:

    BApplication::Run -> RunLoop timer -> DOMTimer::fired -> JS
    -> XMLHttpRequest::send -> ThreadableLoader::loadResourceSynchronously
    -> FrameLoader::loadResourceSynchronously
    -> ResourceHandle::platformLoadResourceSynchronously
    -> ParkingLot / pthread_cond_wait   (never returns)

The window thread is idle in its looper and curlThread is idle in
curl_multi_poll, so the request is not in progress. The wait is the loop in
Source/WebCore/platform/network/curl/ResourceHandleCurl.cpp:
`do { waitForMessage(); task(); } while (!killed && !cancelledOrClientless)`,
with no timeout. Something the request needs is probably queued for the
main thread (which is the one waiting) instead of the synchronous client's
message queue. Not WebPositive and not related to webpositive-reload-button.
Not investigated further. Fix would be a HaikuWebKit patch (RenkuOSPorts).

## WebPositive: crash on quit with media or workers running (HaikuWebKit)

Seen 2026-12-01 on the Proxmox VM, WebPositive from webpositive-history-save
(not caused by it: no WebPositive frames). Report:
`~/Desktop/WebPositive-6582-debug-01-12-2026-11-39-02.report` on the VM.

Main thread already in `_kern_exit_team` (main() returned, static
destructors ran). Still running, and crashing on freed library state:

- "WebCore: Worker": DOMTimer -> JSC GC -> RunLoop::TimerBase::start ->
  BBlockCache::Get -> pthread_mutex_lock (segment violation)
- "HTML5 Audio control": SoundPlayNode::FillNextBuffer ->
  BBufferGroup::RequestBuffer -> SharedBufferList::Lock (segment violation)
- "BUrlProtocol.HTTP": unsymbolized (segment violation)

About 30 media threads (video decoders, H.264, audio control) were still
alive although every window and tab had been closed. HaikuWebKit should
stop workers, media players and network threads in page teardown or
BWebPage::ShutdownOnce(). Not yet checked whether stock crashes the same
way (likely: page with video or a worker open, then quit).

## WebPositive: saved logins wiped by a second launch or any quit

CredentialsStorage.cpp: both static instances save in their destructor
without checking fPersistent or fSettingsLoaded. A process that never
needed a login (normal quit with no auth prompt, or a second launch that
only forwards its arguments) writes an empty CredentialsStorage; the
session-only instance also writes "don't remember" logins to the same
file first. Seen 2026-12-01: the file was rewritten as an empty BMessage
by a forwarding second launch. Fix: save only from the persistent
instance, only if loaded and changed (same as webpositive-history-save).

## WebPositive: history order is undefined

BrowsingHistoryItem::operator< is `date < || url <` (not a strict weak
ordering) and _AddItem inserts at the last index where item < existing,
so the list order is arbitrary. Anything that assumes it is sorted (the
old autocomplete grouping) is unreliable. Left alone in
webpositive-history-save.
