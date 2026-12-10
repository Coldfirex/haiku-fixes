/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * Distributed under the terms of the MIT License.
 *
 * mcseek <file>: read the first audio track to the end as raw audio, seek
 * back to frame 0 and to the middle, and read to the end again. Prints the
 * frame count of each pass; after a drain at the end of the stream, the
 * decoder must work again after a seek.
 */


#include <stdio.h>
#include <string.h>

#include <Entry.h>
#include <MediaDefs.h>
#include <MediaFile.h>
#include <MediaTrack.h>


static int64
read_to_end(BMediaTrack* track, char* buffer)
{
	int64 total = 0;
	int64 frames;
	media_header header;
	status_t status;
	while ((status = track->ReadFrames(buffer, &frames, &header)) == B_OK)
		total += frames;
	if (status != B_LAST_BUFFER_ERROR)
		printf("  (ended with %s)\n", strerror(status));
	return total;
}


int
main(int argc, char** argv)
{
	if (argc != 2) {
		fprintf(stderr, "usage: mcseek <file>\n");
		return 1;
	}

	entry_ref ref;
	if (get_ref_for_path(argv[1], &ref) != B_OK)
		return 1;
	BMediaFile file(&ref);
	if (file.InitCheck() != B_OK) {
		printf("%s: %s\n", argv[1], strerror(file.InitCheck()));
		return 1;
	}

	for (int32 i = 0; i < file.CountTracks(); i++) {
		BMediaTrack* track = file.TrackAt(i);
		media_format format;
		format.type = B_MEDIA_RAW_AUDIO;
		format.u.raw_audio = media_raw_audio_format::wildcard;
		if (track->DecodedFormat(&format) != B_OK
			|| format.type != B_MEDIA_RAW_AUDIO) {
			file.ReleaseTrack(track);
			continue;
		}

		char* buffer = new char[format.u.raw_audio.buffer_size * 4];
		int64 first = read_to_end(track, buffer);
		int64 again = read_to_end(track, buffer);

		int64 frame = 0;
		status_t seek = track->SeekToFrame(&frame, B_MEDIA_SEEK_CLOSEST_BACKWARD);
		int64 fromStart = read_to_end(track, buffer);

		frame = first / 2;
		status_t seekMiddle = track->SeekToFrame(&frame,
			B_MEDIA_SEEK_CLOSEST_BACKWARD);
		int64 middleFrame = frame;
		int64 fromMiddle = read_to_end(track, buffer);

		printf("%s track %" B_PRId32 ": first pass %" B_PRId64
			", read after end %" B_PRId64 ", after seek to 0 (%s) %" B_PRId64
			", after seek to %" B_PRId64 " (%s) %" B_PRId64 " (sum %" B_PRId64
			")\n", argv[1], i, first, again, strerror(seek), fromStart,
			middleFrame, strerror(seekMiddle), fromMiddle,
			middleFrame + fromMiddle);
		delete[] buffer;
		file.ReleaseTrack(track);
		return 0;
	}
	printf("%s: no audio track\n", argv[1]);
	return 1;
}
