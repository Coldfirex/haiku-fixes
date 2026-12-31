// tally: reads the RTL815x's own frame counters (read only)
#include <USBKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
struct tally { uint64 tx, rx, txerr; uint32 rxerr; uint16 missed, align; uint32 onecol, multicol; uint64 uni, bcast; uint32 mcast; uint16 aborted, underrun; } _PACKED;
int main(int c, char** v) {
	BUSBDevice d(v[1]);
	if (d.InitCheck() != B_OK || d.VendorID() != 0x0bda) { printf("no Realtek device\n"); return 1; }
	tally t; memset(&t, 0, sizeof(t));
	ssize_t n = d.ControlTransfer(0xc0, 5, 0xe890, 0x0100, sizeof(t), &t);
	printf("got %ld of %ld: tx %llu rx %llu txerr %llu rxerr %u missed %u align %u uni %llu bcast %llu mcast %u aborted %u underrun %u\n", (long)n, (long)sizeof(t),
		(unsigned long long)t.tx, (unsigned long long)t.rx, (unsigned long long)t.txerr, (unsigned)t.rxerr, t.missed, t.align, (unsigned long long)t.uni, (unsigned long long)t.bcast, (unsigned)t.mcast, t.aborted, t.underrun);
	return n < 0;
}
