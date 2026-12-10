/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * stsend <signature> <window index or title> <what> <count> [name=value]...
 *   Sends <count> messages <what> (4 characters) to a window of a running
 *   application through scripting (specifier "Window" by index or title), and prints
 *   the team's RAM before and after. Each name=value is added to the
 *   message: a bool for "true" or "false", a string otherwise.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Application.h>
#include <Messenger.h>
#include <OS.h>
#include <Roster.h>


static size_t
team_ram_kb(team_id team)
{
	area_info info;
	ssize_t cookie = 0;
	size_t total = 0;
	while (get_next_area_info(team, &cookie, &info) == B_OK)
		total += info.ram_size;
	return total / 1024;
}


int
main(int argc, char** argv)
{
	if (argc < 5 || strlen(argv[3]) != 4) {
		fprintf(stderr, "usage: stsend <signature> <window index or title> <what> "
			"<count> [name=value]...\n");
		return 1;
	}
	BApplication app("application/x-vnd.test-stsend");
	app_info info;
	if (be_roster->GetAppInfo(argv[1], &info) != B_OK) {
		fprintf(stderr, "%s is not running\n", argv[1]);
		return 1;
	}
	BMessenger target(NULL, info.team);
	char* end;
	int32 index = strtol(argv[2], &end, 10);
	bool byName = *end != '\0';
	uint32 what = ((uint32)argv[3][0] << 24) | ((uint32)argv[3][1] << 16)
		| ((uint32)argv[3][2] << 8) | (uint32)argv[3][3];
	long count = atol(argv[4]);

	BMessage message(what);
	for (int i = 5; i < argc; i++) {
		char* equal = strchr(argv[i], '=');
		if (equal == NULL)
			continue;
		*equal = '\0';
		if (strcmp(equal + 1, "true") == 0 || strcmp(equal + 1, "false") == 0)
			message.AddBool(argv[i], strcmp(equal + 1, "true") == 0);
		else
			message.AddString(argv[i], equal + 1);
	}
	if (byName)
		message.AddSpecifier("Window", argv[2]);
	else
		message.AddSpecifier("Window", index);

	size_t before = team_ram_kb(info.team);
	for (long i = 0; i < count; i++) {
		BMessage reply;
		status_t status = target.SendMessage(&message, &reply);
		if (status != B_OK) {
			printf("send %ld failed: %s\n", i, strerror(status));
			break;
		}
	}
	snooze(2000000);
	printf("team %" B_PRId32 ": RAM %zu KiB -> %zu KiB after %ld messages\n",
		info.team, before, team_ram_kb(info.team), count);
	return 0;
}
