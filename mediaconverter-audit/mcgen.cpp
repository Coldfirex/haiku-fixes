/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mcgen: write a test media file for MediaConverter tests.
 *	mcgen <out> <ext> <videoFrames> <fps> <audioSeconds> [videoCodec] [audioCodec]
 * ext picks the file format by extension (mkv, avi, ...). videoFrames 0 = no
 * video track, audioSeconds 0 = no audio track. Codec names are substrings of
 * the encoder's pretty name (default "MPEG-4" and "AC-3").
 * Environment: MCGEN_SIZE=WxH, MCGEN_RATE=<Hz>, MCGEN_NOFLUSH (drain in
 * CloseFile()), MCGEN_WRITEAFTER, MCGEN_RELEASE (ReleaseTrack() before
 * CloseFile(), with MCGEN_NOFLUSH), MCGEN_LIST (print the encoders offered).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

#include <Entry.h>
#include <File.h>
#include <MediaDefs.h>
#include <MediaFile.h>
#include <MediaFormats.h>
#include <MediaTrack.h>


static bool
find_encoder(media_file_format* mff, media_format* in, const char* name,
	media_codec_info* out)
{
	int32 cookie = 0;
	media_format outFormat;
	while (get_next_encoder(&cookie, mff, in, &outFormat, out) == B_OK) {
		// MCGEN_LIST: print the encoders in the order they are offered
		if (getenv("MCGEN_LIST") != NULL)
			printf("encoder: %s\n", out->pretty_name);
		if (strstr(out->pretty_name, name) != NULL)
			return true;
	}
	return false;
}


int
main(int argc, char** argv)
{
	if (argc < 6) {
		fprintf(stderr, "usage: mcgen out ext videoFrames fps audioSeconds"
			" [videoCodec] [audioCodec]\n");
		return 1;
	}
	const char* ext = argv[2];
	int frames = atoi(argv[3]);
	float fps = atof(argv[4]);
	float audioSeconds = atof(argv[5]);
	const char* vName = argc > 6 ? argv[6] : "MPEG-4";
	const char* aName = argc > 7 ? argv[7] : "AC-3";

	media_file_format mff;
	int32 cookie = 0;
	bool found = false;
	while (get_next_file_format(&cookie, &mff) == B_OK) {
		if ((mff.capabilities & media_file_format::B_WRITABLE) != 0
			&& strcmp(mff.file_extension, ext) == 0) {
			found = true;
			break;
		}
	}
	if (!found) {
		fprintf(stderr, "no writable format .%s\n", ext);
		return 1;
	}

	{
		// named, so that gcc2 can parse it
		BFile create(argv[1], B_CREATE_FILE | B_ERASE_FILE | B_WRITE_ONLY);
	}
	entry_ref ref;
	get_ref_for_path(argv[1], &ref);
	BMediaFile file(&ref, &mff);
	if (file.InitCheck() != B_OK) {
		fprintf(stderr, "BMediaFile: %s\n", strerror(file.InitCheck()));
		return 1;
	}

	// MCGEN_SIZE=<w>x<h>: video size (default 320x240)
	int w = 320, h = 240;
	if (getenv("MCGEN_SIZE") != NULL)
		sscanf(getenv("MCGEN_SIZE"), "%dx%d", &w, &h);
	BMediaTrack* vTrack = NULL;
	BMediaTrack* aTrack = NULL;
	media_format vFormat, aFormat;
	if (frames > 0) {
		vFormat.Clear();
		vFormat.type = B_MEDIA_RAW_VIDEO;
		media_raw_video_format& rv = vFormat.u.raw_video;
		rv.field_rate = fps;
		rv.interlace = 1;
		rv.first_active = 0;
		rv.last_active = h - 1;
		rv.orientation = B_VIDEO_TOP_LEFT_RIGHT;
		rv.pixel_width_aspect = 1;
		rv.pixel_height_aspect = 1;
		rv.display.format = B_RGB32;
		rv.display.line_width = w;
		rv.display.line_count = h;
		rv.display.bytes_per_row = w * 4;
		media_codec_info ci;
		if (!find_encoder(&mff, &vFormat, vName, &ci)) {
			fprintf(stderr, "no video encoder %s\n", vName);
			return 1;
		}
		vTrack = file.CreateTrack(&vFormat, &ci);
		if (vTrack == NULL) {
			fprintf(stderr, "CreateTrack video failed\n");
			return 1;
		}
	}
	// MCGEN_RATE: audio sample rate (default 44100)
	const float rate = getenv("MCGEN_RATE") != NULL
		? atof(getenv("MCGEN_RATE")) : 44100;
	if (audioSeconds > 0) {
		aFormat.Clear();
		aFormat.type = B_MEDIA_RAW_AUDIO;
		media_raw_audio_format& ra = aFormat.u.raw_audio;
		ra.frame_rate = rate;
		ra.channel_count = 2;
		ra.format = media_raw_audio_format::B_AUDIO_SHORT;
		ra.byte_order = B_MEDIA_HOST_ENDIAN;
		ra.buffer_size = 1024 * 4;
		media_codec_info ci;
		if (!find_encoder(&mff, &aFormat, aName, &ci)) {
			fprintf(stderr, "no audio encoder %s\n", aName);
			return 1;
		}
		aTrack = file.CreateTrack(&aFormat, &ci);
		if (aTrack == NULL) {
			fprintf(stderr, "CreateTrack audio failed\n");
			return 1;
		}
	}
	file.CommitHeader();

	if (vTrack != NULL) {
		uint32* pixels = new uint32[w * h];
		for (int f = 0; f < frames; f++) {
			// moving bar + frame dependent background, so frames differ
			for (int y = 0; y < h; y++) {
				for (int x = 0; x < w; x++) {
					uint8 v = (uint8)((x + y + f * 7) & 0xff);
					pixels[y * w + x] = 0xff000000 | (v << 16) | ((f * 3) & 0xff) << 8
						| (abs(x - (f * 4) % w) < 10 ? 0xff : 0);
				}
			}
			status_t s = vTrack->WriteFrames(pixels, 1,
				f == 0 ? B_MEDIA_KEY_FRAME : 0);
			if (s != B_OK) {
				fprintf(stderr, "video WriteFrames %d: %s\n", f, strerror(s));
				return 1;
			}
		}
		delete[] pixels;
		vTrack->Flush();
	}
	if (aTrack != NULL) {
		int64 total = (int64)(audioSeconds * rate);
		int16 buf[1024 * 2];
		for (int64 done = 0; done < total; ) {
			int n = total - done < 1024 ? (int)(total - done) : 1024;
			for (int i = 0; i < n; i++) {
				int16 s = (int16)(8000 * sin(2 * M_PI * 440 * (done + i) / rate));
				buf[2 * i] = buf[2 * i + 1] = s;
			}
			status_t s = aTrack->WriteFrames(buf, n);
			if (s != B_OK) {
				fprintf(stderr, "audio WriteFrames: %s\n", strerror(s));
				return 1;
			}
			done += n;
		}
		// MCGEN_NOFLUSH: leave the drain to CloseFile(); MCGEN_WRITEAFTER: try
		// one more WriteFrames() after Flush() and print its result.
		if (getenv("MCGEN_NOFLUSH") == NULL) {
			status_t fs = aTrack->Flush();
			if (fs != B_OK)
				fprintf(stderr, "audio Flush: %s\n", strerror(fs));
			if (getenv("MCGEN_WRITEAFTER") != NULL) {
				fprintf(stderr, "WriteFrames after Flush: %s\n",
					strerror(aTrack->WriteFrames(buf, 1024)));
			}
		}
		// MCGEN_RELEASE (with MCGEN_NOFLUSH): release the track before
		// CloseFile(), without Flush().
		if (getenv("MCGEN_RELEASE") != NULL) {
			status_t rs = file.ReleaseTrack(aTrack);
			if (rs != B_OK)
				fprintf(stderr, "ReleaseTrack: %s\n", strerror(rs));
			aTrack = NULL;
		}
	}
	status_t cs = file.CloseFile();
	if (cs != B_OK)
		fprintf(stderr, "CloseFile: %s\n", strerror(cs));
	printf("wrote %s: %d video frames @ %.2f fps, %.2f s audio\n", argv[1],
		frames, fps, audioSeconds);
	return 0;
}
