/* toyvirt on RenkuOS: the <machine/specialreg.h> values it uses */
#define CR0_PE	0x00000001
#define CR0_ET	0x00000010
#define CR0_NW	0x20000000
#define CR0_CD	0x40000000
#ifndef PAGE_SIZE
#define PAGE_SIZE	4096
#endif
