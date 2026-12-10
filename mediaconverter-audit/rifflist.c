/* rifflist <file>: list RIFF/AVI chunks (id, offset, size) and report where the
 * file's last non-zero byte is. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

static FILE* f;
static long fileSize;

static uint32_t le32(const unsigned char* p) { return p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }

static void list(long start, long end, int depth)
{
	unsigned char h[12];
	long pos = start;
	int movi = 0;
	while (pos + 8 <= end) {
		fseek(f, pos, SEEK_SET);
		if (fread(h, 1, 12, f) < 8) return;
		uint32_t size = le32(h + 4);
		int isList = !memcmp(h, "RIFF", 4) || !memcmp(h, "LIST", 4);
		if (isList && !memcmp(h + 8, "movi", 4)) movi = 1; else movi = 0;
		if (!movi || depth < 2)
			printf("%*s%.4s%s%.4s @%ld size %u\n", depth * 2, "", h, isList ? " " : "", isList ? (char*)h + 8 : "", pos, size);
		if (isList && !movi) list(pos + 12, pos + 8 + size, depth + 1);
		else if (isList && movi) {
			long p = pos + 12, n = 0; unsigned char c[8];
			while (p + 8 <= pos + 8 + size) { fseek(f, p, SEEK_SET); fread(c, 1, 8, f); n++; p += 8 + ((le32(c + 4) + 1) & ~1); }
			printf("%*s  (%ld chunks in movi)\n", depth * 2, "", n);
		}
		pos += 8 + ((size + 1) & ~1);
	}
	if (pos < end) printf("%*s(%ld bytes left over)\n", depth * 2, "", end - pos);
}

int main(int argc, char** argv)
{
	f = fopen(argv[1], "rb");
	if (!f) return 1;
	fseek(f, 0, SEEK_END); fileSize = ftell(f);
	list(0, fileSize, 0);
	long last = -1; int c; long i = 0;
	fseek(f, 0, SEEK_SET);
	while ((c = getc(f)) != EOF) { if (c) last = i; i++; }
	printf("file size %ld, last non-zero byte at %ld\n", fileSize, last);
	return 0;
}
