/* attrgrow FILE: write an attribute in two parts, FIRST bytes and then the rest, and read it back. C89. */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <fs_attr.h>
#include <TypeConstants.h>
static unsigned char buf[8192], back[8192];
int main(int argc, char** argv)
{
	static const int first[] = { 1, 100, 1000, 1500, 4000 };
	unsigned i; int bad = 0;
	memset(buf, 'A', sizeof(buf));
	for (i = argc > 2 ? 99 : 0; i < sizeof(first) / sizeof(first[0]); i++) {
		int fd, k, wrong = 0; long a, b, r;
		unlink(argv[1]); fd = open(argv[1], O_CREAT | O_RDWR, 0644);
		a = fs_write_attr(fd, "big", B_RAW_TYPE, 0, buf, first[i]);
		b = fs_write_attr(fd, "big", B_RAW_TYPE, first[i], buf + first[i], sizeof(buf) - first[i]);
		memset(back, 'x', sizeof(back));
		r = fs_read_attr(fd, "big", B_RAW_TYPE, 0, back, sizeof(back));
		for (k = 0; k < (int)sizeof(buf); k++) if (back[k] != 'A') wrong++;
		setvbuf(stdout, NULL, _IONBF, 0); printf("first part %d: wrote %ld + %ld, read %ld, wrong bytes %d, first byte 0x%02x\n", first[i], a, b, r, wrong, back[0]);
		if (wrong) bad++;
		close(fd);
	}
	for (i = 0; i < 2; i++) {	/* change 10 bytes in the middle of an attribute of 8192 */
		int fd; long a, b, r; struct attr_info info; int at = i == 0 ? 100 : 6000;
		unlink(argv[1]); fd = open(argv[1], O_CREAT | O_RDWR, 0644);
		a = fs_write_attr(fd, "big", B_RAW_TYPE, 0, buf, sizeof(buf));
		b = fs_write_attr(fd, "big", B_RAW_TYPE, at, "BBBBBBBBBB", 10);
		memset(&info, 0, sizeof(info)); fs_stat_attr(fd, "big", &info); memset(back, 'x', sizeof(back));
		r = fs_read_attr(fd, "big", B_RAW_TYPE, 0, back, sizeof(back));
		setvbuf(stdout, NULL, _IONBF, 0); printf("change at %d: wrote %ld + %ld, size %ld, read %ld, first byte 0x%02x, changed byte 0x%02x\n", at, a, b, (long)info.size, r, back[0], back[at]);
		if (info.size != sizeof(buf) || back[0] != 'A') bad++;
		close(fd);
	}
	unlink(argv[1]); return bad;
}
