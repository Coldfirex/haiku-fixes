/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mcrefs: send B_REFS_RECEIVED with the given files to MediaConverter.
 *	mcrefs [-w] <file>...
 * -w sends it to the main window (as the open panel does) instead of the
 * application.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Entry.h>
#include <Message.h>
#include <Messenger.h>


int
main(int argc, char** argv)
{
	bool toWindow = argc > 1 && strcmp(argv[1], "-w") == 0;
	BMessage message(B_REFS_RECEIVED);
	for (int i = toWindow ? 2 : 1; i < argc; i++) {
		entry_ref ref;
		if (get_ref_for_path(argv[i], &ref) != B_OK) {
			fprintf(stderr, "no ref for %s\n", argv[i]);
			return 1;
		}
		message.AddRef("refs", &ref);
	}
	BMessenger target("application/x-vnd.Haiku-MediaConverter");
	if (toWindow) {
		BMessage get(B_GET_PROPERTY);
		get.AddSpecifier("Messenger");
		get.AddSpecifier("Window", (int32)0);
		BMessage reply;
		if (target.SendMessage(&get, &reply) != B_OK
			|| reply.FindMessenger("result", &target) != B_OK) {
			fprintf(stderr, "no window messenger\n");
			return 1;
		}
	}
	status_t status = target.SendMessage(&message);
	if (status != B_OK)
		fprintf(stderr, "send: %s\n", strerror(status));
	return status == B_OK ? 0 : 1;
}
