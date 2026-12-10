/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mkwav: write a 16-bit stereo 44.1 kHz PCM WAV file with a 440 Hz tone.
 *	mkwav <out.wav> <seconds>
 */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static void
put32(FILE* f, uint32_t v)
{
	fputc(v & 0xff, f); fputc((v >> 8) & 0xff, f);
	fputc((v >> 16) & 0xff, f); fputc((v >> 24) & 0xff, f);
}


static void
put16(FILE* f, uint16_t v)
{
	fputc(v & 0xff, f); fputc((v >> 8) & 0xff, f);
}


int
main(int argc, char** argv)
{
	if (argc < 3)
		return 1;
	const uint32_t rate = 44100;
	uint32_t frames = (uint32_t)(atof(argv[2]) * rate);
	uint32_t dataBytes = frames * 4;
	FILE* f = fopen(argv[1], "wb");
	if (f == NULL)
		return 1;
	fwrite("RIFF", 1, 4, f); put32(f, 36 + dataBytes); fwrite("WAVE", 1, 4, f);
	fwrite("fmt ", 1, 4, f); put32(f, 16); put16(f, 1); put16(f, 2);
	put32(f, rate); put32(f, rate * 4); put16(f, 4); put16(f, 16);
	fwrite("data", 1, 4, f); put32(f, dataBytes);
	for (uint32_t i = 0; i < frames; i++) {
		int16_t s = (int16_t)(8000 * sin(2 * M_PI * 440.0 * i / rate));
		put16(f, (uint16_t)s); put16(f, (uint16_t)s);
	}
	fclose(f);
	printf("wrote %s: %u frames\n", argv[1], frames);
	return 0;
}
