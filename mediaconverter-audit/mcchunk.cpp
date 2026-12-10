/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * Distributed under the terms of the MIT License.
 *
 * mcchunk <file> [delay ms]: read the encoded chunks of the first track to
 * the end with BMediaTrack::ReadChunk(), wait, then ask for three more
 * chunks. Prints the status of each read after the end: it should be
 * "Last buffer" every time.
 */


#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Entry.h>
#include <MediaFile.h>
#include <MediaTrack.h>
#include <OS.h>


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: mcchunk <file> [delay ms]\n");
		return 1;
	}
	bigtime_t delay = argc > 2 ? atoi(argv[2]) * 1000LL : 0;

	entry_ref ref;
	if (get_ref_for_path(argv[1], &ref) != B_OK)
		return 1;
	BMediaFile file(&ref);
	if (file.InitCheck() != B_OK || file.CountTracks() < 1) {
		printf("%s: cannot open\n", argv[1]);
		return 1;
	}
	BMediaTrack* track = file.TrackAt(0);

	char* buffer;
	int32 size;
	media_header header;
	int32 chunks = 0;
	status_t status;
	while ((status = track->ReadChunk(&buffer, &size, &header)) == B_OK)
		chunks++;

	printf("%s: %" B_PRId32 " chunks, end: %s; after the end:", argv[1],
		chunks, strerror(status));
	snooze(delay);
	for (int i = 0; i < 3; i++)
		printf(" %s;", strerror(track->ReadChunk(&buffer, &size, &header)));
	printf("\n");

	file.ReleaseTrack(track);
	return 0;
}
