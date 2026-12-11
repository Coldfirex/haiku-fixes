#ifndef COMPAT_MACHINE_SEGMENTS_H
#define COMPAT_MACHINE_SEGMENTS_H
#define SEL_KPL		0
#define GCODE_SEL	1
#define GDATA_SEL	2
#define GSEL(s, r)	(((s) << 3) | (r))
#define SDT_SYSTSS	9
#define SDT_SYSIGT	14
#ifndef __ASSEMBLER__
#include <stdint.h>
struct gate_descriptor {
	uint64_t gd_looffset:16;
	uint64_t gd_selector:16;
	uint64_t gd_ist:3;
	uint64_t gd_xx:5;
	uint64_t gd_type:5;
	uint64_t gd_dpl:2;
	uint64_t gd_p:1;
	uint64_t gd_hioffset:48;
	uint64_t gd_xx1:32;
} __attribute__((__packed__));
struct system_segment_descriptor {
	uint64_t sd_lolimit:16;
	uint64_t sd_lobase:24;
	uint64_t sd_type:5;
	uint64_t sd_dpl:2;
	uint64_t sd_p:1;
	uint64_t sd_hilimit:4;
	uint64_t sd_xx0:3;
	uint64_t sd_gran:1;
	uint64_t sd_hibase:40;
	uint64_t sd_xx1:8;
	uint64_t sd_mbz:5;
	uint64_t sd_xx2:19;
} __attribute__((__packed__));
struct region_descriptor {
	uint64_t rd_limit:16;
	uint64_t rd_base:64;
} __attribute__((__packed__));
_Static_assert(sizeof(struct gate_descriptor) == 16, "gate");
_Static_assert(sizeof(struct system_segment_descriptor) == 16, "sys seg");
_Static_assert(sizeof(struct region_descriptor) == 10, "region");
#endif
#endif
