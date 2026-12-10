/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mcprobe: decode every track of a media file and print what was really in it.
 *	mcprobe <file>...
 * Per track: codec, CountFrames(), Duration(), frames actually decoded and
 * the start time of the last decoded buffer. Also the file size.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Entry.h>
#include <MediaFile.h>
#include <MediaTrack.h>
#include <Node.h>


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	for (int a = 1; a < argc; a++) {
		BEntry entry(argv[a]);
		off_t size = 0;
		entry.GetSize(&size);
		entry_ref ref;
		entry.GetRef(&ref);
		BMediaFile file(&ref);
		if (file.InitCheck() != B_OK) {
			printf("%s: open failed: %s\n", argv[a], strerror(file.InitCheck()));
			continue;
		}
		printf("%s: %lld bytes, %d tracks\n", argv[a], (long long)size,
			(int)file.CountTracks());
		for (int32 i = 0; i < file.CountTracks(); i++) {
			BMediaTrack* track = file.TrackAt(i);
			media_format enc;
			track->EncodedFormat(&enc);
			media_codec_info ci;
			ci.pretty_name[0] = 0;
			track->GetCodecInfo(&ci);
			media_format dec;
			dec.Clear();
			bool video = enc.IsVideo();
			dec.type = video ? B_MEDIA_RAW_VIDEO : B_MEDIA_RAW_AUDIO;
			track->DecodedFormat(&dec);
			size_t bufSize = video
				? dec.u.raw_video.display.bytes_per_row
					* dec.u.raw_video.display.line_count
				: dec.u.raw_audio.buffer_size;
			uint8* buffer = new uint8[bufSize + 65536];
			int64 decoded = 0, reads = 0;
			bigtime_t last = -1;
			int firstIndex = -1, lastIndex = -1;
			media_header mh;
			int64 n;
			status_t s;
			int64 emptyReads = 0;
			while ((s = track->ReadFrames(buffer, &n, &mh)) == B_OK) {
				if ((n == 0 && ++emptyReads > 1000) || reads > 2000000) {
					printf("  (stopped: no progress or over 2000000 reads)\n");
					break;
				}
				decoded += n;
				if (getenv("MCPROBE_TRACE") != NULL && (reads < 5 || reads % 20000 == 0))
					printf("    read %lld: %lld frames, start %lld\n", (long long)reads, (long long)n, (long long)mh.start_time);
				reads++;
				last = mh.start_time;
				if (video && dec.u.raw_video.display.format == B_RGB32) {
					// mcgen frames: pixel (0,0) red = 7f, green = 3f (mod 256): index mod 256
					uint32 p = *(uint32*)buffer;
					int r = (p >> 16) & 0xff, g = (p >> 8) & 0xff;
					int best = -1, bestError = 1 << 30;
					for (int f = 0; f < 256; f++) {
						int dr = abs(r - ((f * 7) & 0xff)), dg = abs(g - ((f * 3) & 0xff));
						if (dr + dg < bestError) { bestError = dr + dg; best = f; }
					}
					if (firstIndex < 0) firstIndex = best;
					lastIndex = best;
				}
			}
			printf("  track %d: %s %s, CountFrames %lld, Duration %lld us,"
				" decoded %lld frames in %lld reads, last start %lld us (end: %s)",
				(int)i, video ? "video" : (enc.IsAudio() ? "audio" : "other"),
				ci.pretty_name, (long long)track->CountFrames(),
				(long long)track->Duration(), (long long)decoded,
				(long long)reads, (long long)last, strerror(s));
			if (firstIndex >= 0)
				printf(", mcgen frames %d..%d", firstIndex, lastIndex);
			if (video) {
				printf(", %dx%d", (int)dec.u.raw_video.display.line_width,
					(int)dec.u.raw_video.display.line_count);
			} else {
				printf(", %.0f Hz %d ch", dec.u.raw_audio.frame_rate,
					(int)dec.u.raw_audio.channel_count);
			}
			printf("\n");
			delete[] buffer;
			file.ReleaseTrack(track);
		}
	}
	return 0;
}
