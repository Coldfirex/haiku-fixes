/* findpages <source> <copy>: for each wrong page of the copy: zeros, or which page of the source it equals */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int c, char** v)
{
	FILE *a = fopen(v[1], "rb"), *b = fopen(v[2], "rb"); static char z[4096]; long n, m, i, j, start = -1, from = -2, len = 0; char *s, *d; const char* kind = "";
	fseek(a, 0, SEEK_END); n = ftell(a) / 4096; rewind(a); fseek(b, 0, SEEK_END); m = ftell(b) / 4096; rewind(b);
	s = malloc(n * 4096); d = malloc(m * 4096); fread(s, 4096, n, a); fread(d, 4096, m, b); printf("%s: source %ld pages, copy %ld pages\n", v[2], n, m);
	for (i = 0; i <= m; i++) { long f = -2; int bad = i < m && (i >= n || memcmp(s + i * 4096, d + i * 4096, 4096) != 0);
		if (bad) { if (!memcmp(d + i * 4096, z, 4096)) f = -3; else { f = -4; for (j = 0; j < n; j++) if (!memcmp(s + j * 4096, d + i * 4096, 4096)) { f = j; break; } } }
		if (start >= 0 && !(bad && (f == -3 || f == -4 ? from == f : from >= 0 && f == from + (i - start)))) { printf("  wrong pages %ld..%ld (%ld): ", start, i - 1, i - start); if (from == -3) puts("zeros"); else if (from == -4) puts("other data, not in the source"); else printf("equal source pages %ld.. (shift %ld pages)\n", from, from - start); start = -1; }
		if (bad && start < 0) { start = i; from = f; } }
	return 0;
}
