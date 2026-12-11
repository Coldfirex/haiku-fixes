#ifndef COMPAT_SYS_PARAM_H
#define COMPAT_SYS_PARAM_H
#include <machine/param.h>
#ifndef __ASSEMBLER__
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
typedef uint64_t paddr_t;
typedef uint64_t vaddr_t;
typedef uint64_t pt_entry_t;
typedef uint64_t pd_entry_t;
typedef unsigned int u_int;
#define nitems(x)	(sizeof(x) / sizeof((x)[0]))
#endif
#endif
