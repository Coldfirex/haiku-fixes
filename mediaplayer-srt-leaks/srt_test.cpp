// srt_test.cpp: parse test SRT files with SubTitlesSRT and print what is shown at given times.
// Build: g++ -I<dir with SubTitles*.h> -I<haiku>/headers/private/shared srt_test.cpp SubTitles.cpp SubTitlesSRT.cpp -lbe
#include <stdio.h>
#include <File.h>
#include "SubTitlesSRT.h"

static void
check(const char* path, const bigtime_t* times, int count)
{
	BFile file(path, B_READ_ONLY);
	SubTitlesSRT subTitles(&file, "test");
	printf("%s:", path);
	for (int i = 0; i < count; i++) {
		const SubTitle* subTitle = subTitles.SubTitleAt(times[i]);
		BString text = subTitle != NULL ? subTitle->text : BString("-");
		text.ReplaceAll("\n", "|");
		printf(" [%.1fs: %s]", times[i] / 1000000.0, text.String());
	}
	printf("\n");
}

int
main(int argc, char** argv)
{
	const bigtime_t times[] = {1500000, 3500000, 5500000};
	for (int i = 1; i < argc; i++)
		check(argv[i], times, 3);
	return 0;
}
