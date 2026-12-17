/* LD_PRELOAD: report what a failed fwrite() in ld really returned */
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <dlfcn.h>
#include <OS.h>
size_t fwrite(const void* p, size_t s, size_t n, FILE* f)
{
	static size_t (*real)(const void*, size_t, size_t, FILE*);
	if (real == NULL) real = dlsym(RTLD_NEXT, "fwrite");
	errno = 0;
	size_t r = real(p, s, n, f);
	if (r != n) {
		int e = errno; area_info info; memset(&info, 0, sizeof(info));
		area_id a = area_for((void*)p); if (a >= 0) get_area_info(a, &info);
		fprintf(stderr, "SHIM fwrite %zu of %zu, ferror %d, errno %s, buffer in area \"%s\"\n", r * s, n * s, ferror(f), strerror(e), info.name);
		errno = e;
	}
	return r;
}
