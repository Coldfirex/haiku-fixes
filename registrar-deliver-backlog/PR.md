# registrar: send a port's queued messages before queuing new ones

The registrar sends every `BMessageRunner` message in the system, and its roster, watching and broadcast notifications, through `MessageDeliverer`. That writes a message straight to the target port only while nothing is queued for the port. Once a burst had filled a port (a looper's holds 200 messages), every later message to it was queued, and the deliverer thread sends queued messages only every 100 ms (`kRetryDelay`). From then on the target got at most one port's capacity per 100 ms, 2000 messages/s for a looper, however fast it read them. Periodic message runner messages, which time out after one interval, were dropped. This lasts as long as the backlog does: a looper that stalled once kept receiving its message runner, roster and watching messages up to 100 ms late.

Now `DeliverMessage()` first sends the messages queued for the port, oldest first, so delivery resumes as soon as the target has caught up and the order is kept. The deliverer thread uses the same helper (`_SendQueuedMessages()`), which also drops timed-out messages first, as before.

What I am unsure about: nothing specific. For a target whose port stays full (a hung application), each new message now costs one more `write_port_etc()` with a zero timeout, which fails at once.

## Found by / Standard / Other systems

- Found by: `regscal`, written for a scaling audit: one looper, N message runners firing together; it counts the messages received against the expected rate. Delivery depended on the burst size, not on the rate: 30000 messages/s in bursts of 150 arrived in full, bursts of 300 at 10 ms got about 10%, 1000 runners 2% (2000 messages/s).
- Standard: none (BeOS API).
- Other systems: Linux and the BSDs have no server that sends other programs' timer messages; their timers (`timerfd`, kqueue `EVFILT_TIMER`, POSIX timers) are delivered by the kernel and count missed expirations instead of queuing or dropping them. Haiku has the same code as RenkuOS (`kRetryDelay` 100 ms, sending directly only while the queue is empty).

## Revert plan

Revert 94f02bef78 (`src/servers/registrar/MessageDeliverer.cpp`, `MessageDeliverer.h`). Nothing depends on it; a revert brings back the 100 ms throttling after a burst. Registrar-only, no ABI change.

## How this was tested

`regscal runners N interval`: one `BLooper` with N message runners at the interval, 5 s, messages received of expected (the registrar replaced in a repacked `haiku` package, everything else stock).

| Runners | x86_64 VM, 2 vCPUs: stock -> patched | x86 gcc2 VM, 2 vCPUs, 32-bit: stock -> patched |
|---|---|---|
| 150 every 5 ms (30000/s) | 22% -> 91% | 8% -> 3-67% (4 runs) |
| 190 every 10 ms | 47% -> 100% | 100% -> 98% |
| 300 every 10 ms | 10% -> 80% | 11% -> 70% |
| 1000 every 10 ms | 2% -> 5% | 2% -> 41% |

Roster requests (`GetAppList()` + `GetRunningAppInfo()` from 1, 2, 4 and 8 processes) are unchanged within noise. Launching StyledEdit, finding it in `roster`, quitting it with `hey` and the roster afterwards work as before on both. Built without warnings for x86_64 and x86 gcc2.

Machines: both VMs on the RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1); the registrar built from main f3139561f5 with this change.

## Known limits

- Rates the registrar's timer thread cannot keep up with are still limited by its cost per message (1000 runners at 10 ms on x86_64, 30000 messages/s on the 32-bit VM; the stock run at the same rates varies a lot too). A profile of that thread shows linear searches and moves of its runner and event lists per message (`BList::IndexOf()`, `memmove()`), and semaphore hand-offs; not changed here.

Assisted-by: Claude Opus 5.5
