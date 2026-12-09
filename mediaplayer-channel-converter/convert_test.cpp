// convert_test.cpp: unit test of AudioChannelConverter's convert() template, extracted from the source.
// Build: g++ -DINC='"convert_new.inc"' convert_test.cpp (or convert_old.inc)
#include <stdio.h>
#include <string.h>
#include <SupportDefs.h>
#include INC

static int failures = 0;

template<typename T>
static void
check(const char* name, const T* got, const T* want, int n)
{
	bool ok = memcmp(got, want, n * sizeof(T)) == 0;
	printf("%-44s %s  got:", name, ok ? "ok  " : "FAIL");
	for (int i = 0; i < n; i++)
		printf(" %g", (double)got[i]);
	printf("\n");
	if (!ok)
		failures++;
}

int
main()
{
	{	// stereo -> mono, loud int16: average must not wrap
		int16 in[] = {20000, 20000, -20000, -30000};
		int16 out[2] = {7, 7}, want[] = {20000, -25000};
		convert<int16, int32>(in, out, 2, 1, 2);
		check("2->1 int16 loud", out, want, 2);
	}
	{	// stereo -> mono, uint8
		uint8 in[] = {200, 250, 0, 10};
		uint8 out[2] = {7, 7}, want[] = {225, 5};
		convert<uint8, uint16>(in, out, 2, 1, 2);
		check("2->1 uint8", out, want, 2);
	}
	{	// mono -> stereo float
		float in[] = {0.5f, -0.25f};
		float out[4] = {9, 9, 9, 9}, want[] = {0.5f, 0.5f, -0.25f, -0.25f};
		convert<float, float>(in, out, 1, 2, 2);
		check("1->2 float", out, want, 4);
	}
	{	// 5.1 -> stereo: frame stride must be 6 input samples
		float in[] = {1, 2, 3, 4, 5, 6, 11, 12, 13, 14, 15, 16, 21, 22, 23, 24, 25, 26};
		float out[6] = {9, 9, 9, 9, 9, 9}, want[] = {1, 2, 11, 12, 21, 22};
		convert<float, float>(in, out, 6, 2, 3);
		check("6->2 float (front channels)", out, want, 6);
	}
	{	// stereo -> 5.1: output fully written, extra channels silent
		int16 in[] = {1, 2, 3, 4};
		int16 out[12], want[] = {1, 2, 0, 0, 0, 0, 3, 4, 0, 0, 0, 0};
		memset(out, 0x55, sizeof(out));
		convert<int16, int32>(in, out, 2, 6, 2);
		check("2->6 int16", out, want, 12);
	}
	{	// stereo -> 4 channels uint8: silence is 128
		uint8 in[] = {10, 20};
		uint8 out[4] = {7, 7, 7, 7}, want[] = {10, 20, 128, 128};
		convert<uint8, uint16>(in, out, 2, 4, 1);
		check("2->4 uint8 (silence 128)", out, want, 4);
	}
	{	// 6 -> mono int32: average of all channels
		int32 in[] = {600, 600, 600, 600, 600, 600};
		int32 out[1] = {7}, want[] = {600};
		convert<int32, int64>(in, out, 6, 1, 1);
		check("6->1 int32", out, want, 1);
	}
	{	// mono -> 6 channels
		int8 in[] = {-5};
		int8 out[6] = {7, 7, 7, 7, 7, 7}, want[] = {-5, -5, -5, -5, -5, -5};
		convert<int8, int16>(in, out, 1, 6, 1);
		check("1->6 int8", out, want, 6);
	}
	printf("%d failure(s)\n", failures);
	return failures != 0;
}
