/*
 * sockmsgdiag: the "nltest sockmsg" case (one 1 MB BSocketMessenger message
 * over loopback) with a step log and timeouts, to see which step stalls when
 * it hangs. Usage: sockmsgdiag <size> <rounds>
 */

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Message.h>
#include <OS.h>
#include <Socket.h>
#include <SocketMessenger.h>


static bigtime_t sStart;
static char sLog[4096];
static int32 sLogLength;


static void
note(const char* what, status_t status)
{
	char line[128];
	int length = snprintf(line, sizeof(line), "  %7.3f s %s: %s\n",
		(system_time() - sStart) / 1e6, what, strerror(status));
	int32 offset = atomic_add(&sLogLength, length);
	if (offset + length < (int32)sizeof(sLog))
		memcpy(sLog + offset, line, length);
}


static void
dump_threads()
{
	thread_info info;
	int32 cookie = 0;
	while (get_next_thread_info(0, &cookie, &info) == B_OK) {
		sem_info sem;
		const char* semName = "";
		if (info.sem >= 0 && get_sem_info(info.sem, &sem) == B_OK)
			semName = sem.name;
		printf("  thread %ld \"%s\": state %d, sem %ld \"%s\"\n",
			(long)info.thread, info.name, (int)info.state, (long)info.sem,
			semName);
	}
}


struct server_args {
	BSocket*	listener;
	status_t	status;
	ssize_t		received;
};


static status_t
server_thread(void* data)
{
	server_args* args = (server_args*)data;
	BAbstractSocket* accepted;
	args->status = args->listener->Accept(accepted);
	note("server Accept", args->status);
	if (args->status != B_OK)
		return args->status;

	BSocketMessenger messenger(*(BSocket*)accepted);
	delete accepted;
	note("server messenger InitCheck", messenger.InitCheck());
	BMessage message;
	args->status = messenger.ReceiveMessage(message, 20000000);
	note("server ReceiveMessage", args->status);
	const void* blob;
	args->received = 0;
	if (args->status == B_OK)
		message.FindData("blob", B_RAW_TYPE, &blob, &args->received);
	return B_OK;
}


int
main(int argc, char** argv)
{
	size_t size = argc > 1 ? strtoul(argv[1], NULL, 10) : 1048576;
	int rounds = argc > 2 ? atoi(argv[2]) : 20;
	signal(SIGPIPE, SIG_IGN);
	int bad = 0;

	for (int round = 0; round < rounds; round++) {
		sStart = system_time();
		sLogLength = 0;

		BSocket listener;
		BNetworkAddress local;
		local.SetToLoopback(AF_INET, 0);
		if (listener.Bind(local, true) != B_OK || listener.Listen() != B_OK) {
			printf("round %d: listen failed\n", round);
			return 1;
		}
		server_args args = {&listener, B_ERROR, 0};
		thread_id thread = spawn_thread(server_thread, "server",
			B_NORMAL_PRIORITY, &args);
		resume_thread(thread);

		status_t sendStatus;
		{
			BSocketMessenger client(listener.Local(), 5000000);
			note("client InitCheck", client.InitCheck());
			char* blob = (char*)malloc(size);
			memset(blob, 'b', size);
			BMessage message('BLOB');
			message.AddData("blob", B_RAW_TYPE, blob, size, false);
			sendStatus = client.SendMessage(message);
			note("client SendMessage", sendStatus);
			free(blob);

			status_t exitValue;
			status_t waited = wait_for_thread_etc(thread, B_RELATIVE_TIMEOUT,
				30000000, &exitValue);
			note("wait for server", waited);
			if (waited != B_OK) {
				dump_threads();
				kill_thread(thread);
				bad++;
			} else if (args.received != (ssize_t)size)
				bad++;
		}
		note("client destroyed", B_OK);

		if (args.received != (ssize_t)size || bad > 0) {
			printf("round %d: received %ld of %lu\n%.*s", round,
				(long)args.received, (unsigned long)size, (int)sLogLength,
				sLog);
			if (bad > 0)
				break;
		}
	}
	printf("%d rounds of %lu bytes: %s\n", rounds, (unsigned long)size,
		bad == 0 ? "all received" : "STALLED or short");
	return bad == 0 ? 0 : 1;
}
