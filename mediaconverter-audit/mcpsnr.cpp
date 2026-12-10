/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mcpsnr: decode the video track of an mcgen file and compare every frame with the frame mcgen drew
 * (same pattern as mcgen.cpp): PSNR over R, G and B, average and worst frame, frame count.
 * usage: mcpsnr <file>
 */
#include <MediaFile.h>
#include <MediaTrack.h>
#include <Entry.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint32
source_pixel(int x, int y, int f, int w)
{
	uint8 v = (uint8)((x + y + f * 7) & 0xff);
	return (v << 16) | ((f * 3) & 0xff) << 8 | (abs(x - (f * 4) % w) < 10 ? 0xff : 0);
}

int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: mcpsnr <file>\n");
		return 1;
	}
	entry_ref ref;
	if (get_ref_for_path(argv[1], &ref) != B_OK)
		return 1;
	BMediaFile file(&ref);
	if (file.InitCheck() != B_OK) {
		printf("%s: open failed: %s\n", argv[1], strerror(file.InitCheck()));
		return 1;
	}
	for (int32 i = 0; i < file.CountTracks(); i++) {
		BMediaTrack* track = file.TrackAt(i);
		media_format enc;
		track->EncodedFormat(&enc);
		if (!enc.IsVideo()) {
			file.ReleaseTrack(track);
			continue;
		}
		media_format dec;
		dec.Clear();
		dec.type = B_MEDIA_RAW_VIDEO;
		dec.u.raw_video.display.format = B_RGB32;
		track->DecodedFormat(&dec);
		int w = dec.u.raw_video.display.line_width;
		int h = dec.u.raw_video.display.line_count;
		int bpr = dec.u.raw_video.display.bytes_per_row;
		if (dec.u.raw_video.display.format != B_RGB32 || w <= 0 || h <= 0 || bpr < w * 4) {
			printf("%s: decoder gives no RGB32 (%d x %d, %d)\n", argv[1], w, h, bpr);
			return 1;
		}
		uint8* buffer = new uint8[(size_t)bpr * h + 65536];
		int64 n;
		media_header mh;
		int f = 0;
		double sum = 0, worst = 1e9;
		int worstFrame = -1;
		while (track->ReadFrames(buffer, &n, &mh) == B_OK) {
			double se = 0;
			for (int y = 0; y < h; y++) {
				uint32* row = (uint32*)(buffer + (size_t)y * bpr);
				for (int x = 0; x < w; x++) {
					uint32 a = row[x], b = source_pixel(x, y, f, w);
					for (int c = 0; c < 24; c += 8) {
						int d = (int)((a >> c) & 0xff) - (int)((b >> c) & 0xff);
						se += d * d;
					}
				}
			}
			double mse = se / ((double)w * h * 3);
			double psnr = mse > 0 ? 10 * log10(255.0 * 255.0 / mse) : 99;
			sum += psnr;
			if (psnr < worst) {
				worst = psnr;
				worstFrame = f;
			}
			f++;
		}
		printf("%s: %dx%d, %d frames, PSNR average %.2f dB, worst %.2f dB (frame %d)\n", argv[1], w, h,
			f, f > 0 ? sum / f : 0, worst, worstFrame);
		delete[] buffer;
		file.ReleaseTrack(track);
		return 0;
	}
	printf("%s: no video track\n", argv[1]);
	return 1;
}
