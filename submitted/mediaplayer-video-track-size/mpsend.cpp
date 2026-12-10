// mpsend.cpp: send a message with the given "what" (hex) to MediaPlayer's first window,
// e.g. mpsend 10001 selects video track 1, mpsend 801 selects audio track 1.
#include <stdio.h>
#include <stdlib.h>
#include <Application.h>
#include <Messenger.h>
#include <Roster.h>

int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: mpsend <what in hex>\n");
		return 2;
	}
	BApplication app("application/x-vnd.test-mpsend");
	BMessenger player("application/x-vnd.Haiku-MediaPlayer");
	if (!player.IsValid()) {
		fprintf(stderr, "MediaPlayer not running\n");
		return 1;
	}
	BMessage get(B_GET_PROPERTY);
	get.AddSpecifier("Messenger");
	get.AddSpecifier("Window", (int32)0);
	BMessage reply;
	BMessenger window;
	if (player.SendMessage(&get, &reply, 2000000, 2000000) != B_OK
		|| reply.FindMessenger("result", &window) != B_OK) {
		fprintf(stderr, "no window messenger\n");
		return 1;
	}
	BMessage message((uint32)strtoul(argv[1], NULL, 16));
	status_t status = window.SendMessage(&message);
	printf("sent 0x%s: %s\n", argv[1], strerror(status));
	return status == B_OK ? 0 : 1;
}
