// bmtest.cpp: create BBitmaps with the flags MediaPlayer's VideoConsumer uses and print InitCheck().
#include <stdio.h>
#include <string.h>
#include <Application.h>
#include <Bitmap.h>

static void
try_bitmap(const char* name, uint32 flags, color_space space)
{
	BBitmap bitmap(BRect(0, 0, 319, 239), flags, space);
	printf("%-36s %s\n", name, strerror(bitmap.InitCheck()));
}

int
main()
{
	BApplication app("application/x-vnd.test-bmtest");
	try_bitmap("RGB32 no flags", 0, B_RGB32);
	try_bitmap("RGB32 B_BITMAP_IS_LOCKED", B_BITMAP_IS_LOCKED, B_RGB32);
	try_bitmap("RGB32 B_BITMAP_IS_CONTIGUOUS", B_BITMAP_IS_CONTIGUOUS, B_RGB32);
	try_bitmap("RGB32 WILL_OVERLAY|RESERVE", B_BITMAP_WILL_OVERLAY | B_BITMAP_RESERVE_OVERLAY_CHANNEL, B_RGB32);
	try_bitmap("YCbCr422 B_BITMAP_IS_LOCKED", B_BITMAP_IS_LOCKED, B_YCbCr422);
	return 0;
}
