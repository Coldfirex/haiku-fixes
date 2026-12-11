#ifndef COMPAT_MACHINE_TSS_H
#define COMPAT_MACHINE_TSS_H
#include <stdint.h>
struct x86_64tss {
	uint32_t tss_rsvd0;
	uint64_t tss_rsp0, tss_rsp1, tss_rsp2;
	uint64_t tss_rsvd1;
	uint64_t tss_ist1, tss_ist2, tss_ist3, tss_ist4, tss_ist5, tss_ist6, tss_ist7;
	uint64_t tss_rsvd2;
	uint16_t tss_rsvd3;
	uint16_t tss_iobase;
} __attribute__((__packed__));
_Static_assert(sizeof(struct x86_64tss) == 104, "tss");
#endif
