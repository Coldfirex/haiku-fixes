// nmwatch <folder> <command>: runs the command, and then prints the names that
// the node monitor reported as removed from the folder meanwhile.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <Entry.h>
#include <Looper.h>
#include <Message.h>
#include <Messenger.h>
#include <NodeMonitor.h>


static char sNames[4096];


class Watcher : public BLooper {
public:
	virtual void MessageReceived(BMessage* message)
	{
		const char* name = NULL;
		if (message->what == B_NODE_MONITOR
			&& message->FindInt32("opcode") == B_ENTRY_REMOVED) {
			if (message->FindString("name", &name) != B_OK)
				name = "?";
			size_t length = strlen(sNames);
			snprintf(sNames + length, sizeof(sNames) - length, " removed:%s", name);
		}
	}
};


int
main(int argc, char** argv)
{
	if (argc < 3)
		return 2;
	node_ref ref;
	BEntry entry(argv[1]);
	Watcher* watcher = new Watcher;
	watcher->Run();
	if (entry.GetNodeRef(&ref) != B_OK
		|| watch_node(&ref, B_WATCH_DIRECTORY, BMessenger(watcher)) != B_OK) {
		printf("cannot watch\n");
		return 2;
	}
	system(argv[2]);
	snooze(1000000);
	printf("%s end\n", sNames);
	fflush(stdout);
	_exit(0);
}
