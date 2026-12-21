// bt <team>: print every thread's state, the semaphore it waits on and its
// user stack with symbols. Uses only libroot + libdebug (no registrar).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <OS.h>
#include <debugger.h>
#include <debug_support.h>


static void
print_frame(debug_symbol_lookup_context* lookup, int index, void* address)
{
	void* base = NULL;
	char symbol[256] = "";
	char image[B_PATH_NAME_LENGTH] = "";
	bool exact = false;
	if (debug_lookup_symbol_address(lookup, address, &base, symbol,
			sizeof(symbol), image, sizeof(image), &exact) == B_OK) {
		const char* imageName = strrchr(image, '/');
		printf("    #%-2d %p  %s + %#lx  (%s)\n", index, address,
			symbol[0] != '\0' ? symbol : "?",
			(unsigned long)((addr_t)address - (addr_t)base),
			imageName != NULL ? imageName + 1 : image);
	} else
		printf("    #%-2d %p  ?\n", index, address);
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s <team>\n", argv[0]);
		return 1;
	}
	team_id team = atoi(argv[1]);

	port_id port = create_port(50, "bt debugger");
	port_id nub = install_team_debugger(team, port);
	if (nub < 0) {
		fprintf(stderr, "install_team_debugger: %s\n", strerror(nub));
		return 1;
	}
	debug_context context;
	if (init_debug_context(&context, team, nub) != B_OK) {
		fprintf(stderr, "init_debug_context failed\n");
		remove_team_debugger(team);
		return 1;
	}
	debug_symbol_lookup_context* lookup = NULL;
	if (debug_create_symbol_lookup_context(&context, -1, &lookup) != B_OK)
		fprintf(stderr, "no symbol lookup\n");

	static const char* kStates[] = { "?", "running", "ready", "receive",
		"asleep", "suspended", "waiting" };

	int32 cookie = 0;
	thread_info info;
	while (get_next_thread_info(team, &cookie, &info) == B_OK) {
		printf("thread %" B_PRId32 " \"%s\" state %s", info.thread, info.name,
			info.state >= 1 && info.state <= 6 ? kStates[info.state] : "?");
		if (info.sem >= 0) {
			sem_info semInfo;
			if (get_sem_info(info.sem, &semInfo) == B_OK) {
				printf(" sem %" B_PRId32 " \"%s\" (owner team %" B_PRId32
					", count %" B_PRId32 ")", info.sem, semInfo.name,
					semInfo.team, semInfo.count);
			} else
				printf(" sem %" B_PRId32, info.sem);
		}
		printf("\n");

		if (debug_thread(info.thread) != B_OK) {
			printf("    (debug_thread failed)\n");
			continue;
		}
		// wait for this thread to stop
		bool stopped = false;
		for (int i = 0; i < 20; i++) {
			int32 code;
			debug_debugger_message_data message;
			ssize_t size = read_port_etc(port, &code, &message,
				sizeof(message), B_RELATIVE_TIMEOUT, 300000);
			if (size < 0)
				break;
			if (code == B_DEBUGGER_MESSAGE_THREAD_DEBUGGED
				&& message.origin.thread == info.thread) {
				stopped = true;
				break;
			}
		}
		if (!stopped) {
			printf("    (did not stop within 6 s: blocked in the kernel)\n");
			continue;
		}

		void* ip = NULL;
		void* frame = NULL;
		if (debug_get_instruction_pointer(&context, info.thread, &ip, &frame)
				== B_OK) {
			print_frame(lookup, 0, ip);
			for (int i = 1; i < 40 && frame != NULL; i++) {
				debug_stack_frame_info frameInfo;
				if (debug_get_stack_frame(&context, frame, &frameInfo) != B_OK)
					break;
				if (frameInfo.return_address == NULL)
					break;
				print_frame(lookup, i, frameInfo.return_address);
				frame = frameInfo.parent_frame;
			}
		} else
			printf("    (no cpu state)\n");

		debug_nub_continue_thread continueMessage;
		continueMessage.thread = info.thread;
		continueMessage.handle_event = B_THREAD_DEBUG_HANDLE_EVENT;
		continueMessage.single_step = false;
		write_port(nub, B_DEBUG_MESSAGE_CONTINUE_THREAD, &continueMessage,
			sizeof(continueMessage));
	}

	if (lookup != NULL)
		debug_delete_symbol_lookup_context(lookup);
	destroy_debug_context(&context);
	remove_team_debugger(team);
	return 0;
}
