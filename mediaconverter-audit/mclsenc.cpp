/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mclsenc: list every writable file format and the audio encoders it offers
 * for 16-bit stereo 44.1 kHz input, one line each: "<ext>\t<encoder name>".
 */
#include <stdio.h>
#include <string.h>

#include <MediaDefs.h>
#include <MediaFormats.h>


int
main()
{
	media_format in;
	in.Clear();
	in.type = B_MEDIA_RAW_AUDIO;
	in.u.raw_audio.frame_rate = 44100;
	in.u.raw_audio.channel_count = 2;
	in.u.raw_audio.format = media_raw_audio_format::B_AUDIO_SHORT;
	in.u.raw_audio.byte_order = B_MEDIA_HOST_ENDIAN;
	in.u.raw_audio.buffer_size = 4096;

	media_file_format mff;
	int32 cookie = 0;
	while (get_next_file_format(&cookie, &mff) == B_OK) {
		if ((mff.capabilities & media_file_format::B_WRITABLE) == 0)
			continue;
		media_codec_info ci;
		media_format out;
		int32 encCookie = 0;
		while (get_next_encoder(&encCookie, &mff, &in, &out, &ci) == B_OK)
			printf("%s\t%s\n", mff.file_extension, ci.pretty_name);
	}
	return 0;
}
