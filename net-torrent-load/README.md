# Torrent-like network load

Many slow two-way TCP connections for a long time, UDP beside them, and writes at random offsets into a BFS file.
torrentload.c runs on RenkuOS and on Linux, one on each end, and checks the data on both. Options are at the top of the file.
Done 2026-12-31 by "Network Testing - Torrent-like". Base everywhere: hrev60072+4281 (built 2026-12-25). Other end: a Linux VM.

## Results

- VMs, x86_64 and x86_gcc2h, stock: short, many connections, incoming connections, 75 minutes with delay and 1 % loss. All passed, checkfs clean.
- Laptop, x86_64, Wi-Fi, stock: two bugs, both below. A third was seen once with a test build.
- Laptop with both fixes, 65 minutes: 2345 connections, 14 GB each way, no data errors, no stalls, 69,854 file checks without error.
  The longest single write took 1.86 s. 204 of 1,949,990 UDP packets could not be sent, all others arrived.
- Real client: Transmission 3.00 on the stock laptop over USB Ethernet, two Linux images, 10.45 GB in about 20 minutes, up to about
  370 peers. Both SHA-256 sums match the published ones. This was not done over Wi-Fi.

## Bugs found

1. connect() fails with ENOBUFS when the send queue of the card is full: ../submitted/tcp-connect-send-queue-full.
2. Incoming connections that never see the end of the stream (stock: 274 stalls, 176 of 450 finished). Already fixed on main by #2422;
   with it all finish.
3. 3 of 450 connections stayed in CLOSE_WAIT because the FIN was never sent. Seen once, in the first of four rounds on stock + #2422,
   not reproduced since. The code of #2210 and #2328, both merged, matches the failure; not proven, as the repeats without them passed too.

## Seen on the way, not looked into

- Transmission 3.00 crashed (segment violation) when it was closed after the downloads. Cause not known.
- checkfs -c on the laptop's boot disk: 11,462,125 blocks could be freed. The same number before and after the 65 minutes of load.
  Not repaired, origin not known.
- virtio_net uses an MTU of 1486.
- netstat is slow with many connections, because it looks up names.

## Not covered

- hrev60072+4281 is older than main. Only the TCP module was also tested at the level of main (a9d43d758f).
- The laptop runs are x86_64 only; 32-bit was tested on a VM.
