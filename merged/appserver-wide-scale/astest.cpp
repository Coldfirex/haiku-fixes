// astest: exercise app_server's scaled bitmap drawing through an offscreen view.
//
// astest seam W H DW DH        source W x H, every column encodes its x (R = x >> 8, G = x & 255);
//                              draw scaled to DW x DH, nearest neighbor and bilinear; report the
//                              largest error between the decoded column and the expected one.
// astest hash                  draw a set of ordinary bitmaps at several scales, offsets and
//                              clippings with both filters; print one hash per case (for comparing
//                              two app_servers: identical output expected).
#include <Application.h>
#include <Bitmap.h>
#include <Region.h>
#include <View.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>


static BBitmap*
make_source(int32 w, int32 h, bool columnCode, uint32 seed)
{
	BBitmap* b = new BBitmap(BRect(0, 0, w - 1, h - 1), B_RGB32);
	if (b->InitCheck() != B_OK) {
		printf("source %dx%d: %s\n", (int)w, (int)h, strerror(b->InitCheck()));
		exit(1);
	}
	uint8* bits = (uint8*)b->Bits();
	int32 bpr = b->BytesPerRow();
	uint32 s = seed;
	for (int32 y = 0; y < h; y++) {
		uint8* p = bits + (size_t)y * bpr;
		for (int32 x = 0; x < w; x++, p += 4) {
			if (columnCode) {
				p[0] = (uint8)((int64)x * 255 / (w - 1)); p[1] = x & 255; p[2] = (x >> 8) & 255;
			} else {
				s = s * 1103515245 + 12345;
				p[0] = s >> 24; p[1] = s >> 16; p[2] = (x * 7 + y * 3) & 255;
			}
			p[3] = 255;
		}
	}
	return b;
}


static BBitmap*
draw(BBitmap* src, BRect srcRect, BRect dstRect, int32 dw, int32 dh, uint32 options,
	BRect* clip)
{
	BBitmap* dst = new BBitmap(BRect(0, 0, dw - 1, dh - 1), B_BITMAP_ACCEPTS_VIEWS, B_RGB32);
	BView* view = new BView(dst->Bounds(), "v", 0, 0);
	dst->AddChild(view);
	dst->Lock();
	view->SetHighColor(0, 0, 0);
	view->FillRect(view->Bounds());
	if (clip != NULL) {
		BRegion region(*clip);
		view->ConstrainClippingRegion(&region);
	}
	view->DrawBitmap(src, srcRect, dstRect, options);
	view->Sync();
	dst->Unlock();
	return dst;
}


static uint32
hash(BBitmap* b)
{
	uint32 h = 2166136261u;
	const uint8* bits = (const uint8*)b->Bits();
	int32 w = b->Bounds().IntegerWidth() + 1, hh = b->Bounds().IntegerHeight() + 1;
	for (int32 y = 0; y < hh; y++) {
		const uint8* p = bits + (size_t)y * b->BytesPerRow();
		for (int32 i = 0; i < w * 4; i++)
			h = (h ^ p[i]) * 16777619u;
	}
	return h;
}


static int
seam(int32 w, int32 h, int32 dw, int32 dh)
{
	BBitmap* src = make_source(w, h, true, 0);
	const char* names[] = { "nearest", "bilinear" };
	uint32 opts[] = { 0, B_FILTER_BITMAP_BILINEAR };
	int failed = 0;
	for (int k = 0; k < 2; k++) {
		BBitmap* dst = draw(src, src->Bounds(), BRect(0, 0, dw - 1, dh - 1), dw, dh, opts[k],
			NULL);
		const uint8* row = (const uint8*)dst->Bits() + (size_t)(dh / 2) * dst->BytesPerRow();
		double maxErr = 0;
		int32 worst = -1, backwards = 0, prev = -1;
		for (int32 i = 0; i < dw; i++) {
			const uint8* p = row + i * 4;
			int32 x = p[2] * 256 + p[1];
				// bilinear mixes neighbors: G may carry; good enough within +-256 except at
				// the R steps, where the decoded value is still between the two neighbors
			double expect = (double)i * (w - 1) / (dw - 1);
			double err = x - expect;
			if (err < 0)
				err = -err;
			if (err > maxErr) {
				maxErr = err;
				worst = i;
			}
			if (x < prev - 256)
				backwards++;
			prev = x;
		}
		// B is a linear ramp over the source width, which bilinear filtering keeps exact
		int32 rampErr = 0;
		for (int32 i = 0; i < dw; i++) {
			int32 e = row[i * 4] - (int32)((double)i * 255 / (dw - 1) + 0.5);
			if (e < 0)
				e = -e;
			if (e > rampErr)
				rampErr = e;
		}
		double scale = (double)w / dw;
		bool ok = (k == 0 ? maxErr <= scale + 1 : maxErr <= scale + 1024) && rampErr <= 255.0 * scale / (w - 1) + 4
			&& backwards == 0;
		printf("seam %dx%d -> %dx%d %s: max column error %.0f at dst %d (scale %.1f), "
			"jumps back %d, ramp error %d: %s\n", (int)w, (int)h, (int)dw, (int)dh, names[k],
			maxErr, (int)worst, scale, (int)backwards, (int)rampErr, ok ? "OK" : "WRONG");
		if (!ok)
			failed++;
		delete dst;
	}
	delete src;
	return failed;
}


static void
hashes()
{
	struct { int32 w, h; } sizes[] = { {1, 1}, {2, 3}, {17, 9}, {640, 480}, {1920, 1080},
		{4000, 3000}, {16383, 64}, {16384, 64} };
	struct { int32 dw, dh; } dsts[] = { {1, 1}, {13, 7}, {320, 240}, {800, 600}, {1600, 1200},
		{3000, 2000} };
	const char* names[] = { "nn", "bil" };
	uint32 opts[] = { 0, B_FILTER_BITMAP_BILINEAR };
	for (size_t s = 0; s < sizeof(sizes) / sizeof(sizes[0]); s++) {
		BBitmap* src = make_source(sizes[s].w, sizes[s].h, false, s + 1);
		for (size_t d = 0; d < sizeof(dsts) / sizeof(dsts[0]); d++) {
			int32 dw = dsts[d].dw, dh = dsts[d].dh;
			for (int k = 0; k < 2; k++) {
				// whole bitmap scaled into the whole target
				BBitmap* r = draw(src, src->Bounds(), BRect(0, 0, dw - 1, dh - 1), dw, dh,
					opts[k], NULL);
				printf("%dx%d->%dx%d %s full %08x\n", (int)sizes[s].w, (int)sizes[s].h,
					(int)dw, (int)dh, names[k], (unsigned)hash(r));
				delete r;
				// partly outside the target, with a clipping region and a source sub-rect
				BRect srcRect = src->Bounds();
				srcRect.left = srcRect.Width() / 4;
				srcRect.top = srcRect.Height() / 5;
				BRect dstRect(-dw / 3, -dh / 4, dw + dw / 2, dh + dh / 3);
				BRect clip(dw / 6, dh / 7, dw - dw / 5, dh - 1);
				r = draw(src, srcRect, dstRect, dw, dh, opts[k], &clip);
				printf("%dx%d->%dx%d %s clip %08x\n", (int)sizes[s].w, (int)sizes[s].h,
					(int)dw, (int)dh, names[k], (unsigned)hash(r));
				delete r;
			}
		}
		delete src;
	}
}


static void
firstdraw()
{
	struct { int32 w, h; } sizes[] = { {1920, 1080}, {4000, 3000}, {8000, 6000} };
	BBitmap* dst = new BBitmap(BRect(0, 0, 1279, 959), B_BITMAP_ACCEPTS_VIEWS, B_RGB32);
	BView* view = new BView(dst->Bounds(), "v", 0, 0);
	dst->AddChild(view);
	for (int round = 0; round < 3; round++) {
		for (size_t s = 0; s < sizeof(sizes) / sizeof(sizes[0]); s++) {
			BBitmap* src = make_source(sizes[s].w, sizes[s].h, false, 3);
			bigtime_t t[3];
			for (int i = 0; i < 3; i++) {
				dst->Lock();
				bigtime_t start = system_time();
				view->DrawBitmap(src, src->Bounds(), view->Bounds(), B_FILTER_BITMAP_BILINEAR);
				view->Sync();
				t[i] = system_time() - start;
				dst->Unlock();
			}
			printf("firstdraw %dx%d: 1st %.1f ms, 2nd %.1f ms, 3rd %.1f ms\n", (int)sizes[s].w,
				(int)sizes[s].h, t[0] / 1000.0, t[1] / 1000.0, t[2] / 1000.0);
			delete src;
		}
	}
}


static void
bench()
{
	struct { int32 w, h, dw, dh; } cases[] = { {4000, 3000, 1920, 1080}, {1920, 1080, 3000, 2000},
		{16000, 9000, 1920, 1080} };
	const char* names[] = { "nn", "bil" };
	uint32 opts[] = { 0, B_FILTER_BITMAP_BILINEAR };
	for (size_t c = 0; c < sizeof(cases) / sizeof(cases[0]); c++) {
		BBitmap* src = make_source(cases[c].w, cases[c].h, false, 7);
		BBitmap* dst = new BBitmap(BRect(0, 0, cases[c].dw - 1, cases[c].dh - 1),
			B_BITMAP_ACCEPTS_VIEWS, B_RGB32);
		BView* view = new BView(dst->Bounds(), "v", 0, 0);
		dst->AddChild(view);
		for (int k = 0; k < 2; k++) {
			bigtime_t best = B_INFINITE_TIMEOUT;
			for (int round = 0; round < 5; round++) {
				dst->Lock();
				view->Sync();
				bigtime_t start = system_time();
				for (int i = 0; i < 10; i++)
					view->DrawBitmap(src, src->Bounds(), view->Bounds(), opts[k]);
				view->Sync();
				bigtime_t t = (system_time() - start) / 10;
				dst->Unlock();
				if (t < best)
					best = t;
			}
			printf("bench %dx%d->%dx%d %s: %.2f ms\n", (int)cases[c].w, (int)cases[c].h,
				(int)cases[c].dw, (int)cases[c].dh, names[k], best / 1000.0);
		}
		delete dst;
		delete src;
	}
}


int
main(int argc, char** argv)
{
	BApplication app("application/x-vnd.test-astest");
	if (argc >= 2 && strcmp(argv[1], "firstdraw") == 0) {
		firstdraw();
		return 0;
	}
	if (argc >= 2 && strcmp(argv[1], "bench") == 0) {
		bench();
		return 0;
	}
	if (argc >= 6 && strcmp(argv[1], "seam") == 0)
		return seam(atoi(argv[2]), atoi(argv[3]), atoi(argv[4]), atoi(argv[5]));
	if (argc >= 2 && strcmp(argv[1], "hash") == 0) {
		hashes();
		return 0;
	}
	fprintf(stderr, "usage: astest seam W H DW DH | astest hash\n");
	return 2;
}
