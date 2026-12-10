/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mclsenc2: list, for every writable file format, the audio and video encoders get_next_encoder()
 * offers for MediaConverter-like raw input (both the 5- and the 7-argument variants).
 */
#include <MediaFormats.h>
#include <stdio.h>

static void
list(const media_file_format& mff, const media_format& in, const char* kind)
{
	media_codec_info ci;
	media_format out, wanted, acceptedIn, acceptedOut;
	int32 cookie = 0;
	printf("%s\t%s\t", mff.file_extension, kind);
	while (get_next_encoder(&cookie, &mff, &in, &out, &ci) == B_OK)
		printf("%s|", ci.short_name);
	wanted.Clear();
	wanted.type = in.type == B_MEDIA_RAW_AUDIO ? B_MEDIA_ENCODED_AUDIO : B_MEDIA_ENCODED_VIDEO;
	cookie = 0;
	printf("\t7arg:");
	while (get_next_encoder(&cookie, &mff, &in, &wanted, &ci, &acceptedIn, &acceptedOut) == B_OK)
		printf("%s|", ci.short_name);
	printf("\n");
}

int
main()
{
	media_format audio, video;
	audio.Clear();
	audio.type = B_MEDIA_RAW_AUDIO;
	audio.u.raw_audio = media_raw_audio_format::wildcard;
	video.Clear();
	video.type = B_MEDIA_RAW_VIDEO;
	video.u.raw_video.last_active = 239;
	video.u.raw_video.orientation = B_VIDEO_TOP_LEFT_RIGHT;
	video.u.raw_video.display.format = B_RGB32;
	video.u.raw_video.display.line_width = 320;
	video.u.raw_video.display.line_count = 240;
	video.u.raw_video.display.bytes_per_row = 4 * 320;

	media_file_format mff;
	int32 cookie = 0;
	while (get_next_file_format(&cookie, &mff) == B_OK) {
		if ((mff.capabilities & media_file_format::B_WRITABLE) == 0)
			continue;
		list(mff, audio, "audio");
		list(mff, video, "video");
	}
	media_codec_info ci;
	media_format out;
	cookie = 0;
	int n = 0;
	while (get_next_encoder(&cookie, NULL, &audio, &out, &ci) == B_OK)
		n++;
	printf("NULL file format, audio: %d encoders\n", n);
	return 0;
}
