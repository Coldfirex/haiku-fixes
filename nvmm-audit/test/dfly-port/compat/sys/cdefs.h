#ifndef COMPAT_SYS_CDEFS_H
#define COMPAT_SYS_CDEFS_H
#ifndef __ASSEMBLER__
#define __aligned(x)		__attribute__((__aligned__(x)))
#define __packed		__attribute__((__packed__))
#define __unused		__attribute__((__unused__))
#define __BIT(n)		(1ULL << (n))
#define __LOWEST_SET_BIT(m)	((((m) - 1) & (m)) ^ (m))
#define __SHIFTOUT(x, m)	(((x) & (m)) / __LOWEST_SET_BIT(m))
#endif
#endif
