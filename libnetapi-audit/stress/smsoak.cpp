/*
 * BSocketMessenger soak over loopback: <senders> client threads share one
 * messenger and send <count> messages each, random sizes up to <maxsize>,
 * each waiting for a reply carrying a checksum of what the server got.
 * Then a client disconnects in the middle of a large message, and the
 * server must notice instead of hanging or crashing.
 * Usage: smsoak <senders> <count> <maxsize>
 */

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Message.h>
#include <OS.h>
#include <Socket.h>
#include <SocketMessenger.h>


static uint32
checksum(const uint8* data, size_t size)
{
	uint32 sum = 2166136261u;
	for (size_t i = 0; i < size; i++)
		sum = (sum ^ data[i]) * 16777619u;
	return sum;
}


static int32 sServed;
static int32 sBad;


static status_t
server(void* data)
{
	BSocket* listener = (BSocket*)data;
	for (int connection = 0; connection < 2; connection++) {
		BAbstractSocket* accepted;
		if (listener->Accept(accepted) != B_OK)
			return B_ERROR;
		BSocketMessenger messenger(*(BSocket*)accepted);
		delete accepted;

		for (;;) {
			BMessage message;
			status_t status = messenger.ReceiveMessage(message, 30000000);
			if (status != B_OK) {
				printf("server: connection %d ended: %s\n", connection,
					strerror(status));
				break;
			}
			const void* blob;
			ssize_t size = 0;
			message.FindData("blob", B_RAW_TYPE, &blob, &size);
			BMessage reply('RPLY');
			reply.AddInt32("sum", checksum((const uint8*)blob, size));
			reply.AddInt64("size", size);
			if (messenger.SendReply(message, reply) != B_OK)
				atomic_add(&sBad, 1);
			atomic_add(&sServed, 1);
		}
	}
	return B_OK;
}


struct sender_args {
	BSocketMessenger*	messenger;
	int					count;
	size_t				maxSize;
	uint32				seed;
	int					errors;
};


static status_t
sender(void* data)
{
	sender_args* args = (sender_args*)data;
	uint32 seed = args->seed;
	for (int i = 0; i < args->count; i++) {
		seed = seed * 1103515245 + 12345;
		size_t size = (i % 10 == 0) ? 0 : (seed >> 4) % args->maxSize;
		uint8* blob = (uint8*)malloc(size > 0 ? size : 1);
		for (size_t j = 0; j < size; j++)
			blob[j] = (uint8)(j * 7 + seed);

		BMessage message('BLOB');
		message.AddData("blob", B_RAW_TYPE, blob, size, false);
		BMessage reply;
		status_t status = args->messenger->SendMessage(message, reply,
			60000000);
		if (status != B_OK || reply.GetInt64("size", -1) != (int64)size
			|| (uint32)reply.GetInt32("sum", 0) != checksum(blob, size)) {
			if (args->errors++ < 3) {
				printf("sender %lu message %d (%lu bytes): %s, reply size"
					" %lld\n", (unsigned long)args->seed, i,
					(unsigned long)size, strerror(status),
					(long long)reply.GetInt64("size", -1));
			}
		}
		free(blob);
	}
	return B_OK;
}


int
main(int argc, char** argv)
{
	int senders = argc > 1 ? atoi(argv[1]) : 4;
	int count = argc > 2 ? atoi(argv[2]) : 100;
	size_t maxSize = argc > 3 ? strtoul(argv[3], NULL, 10) : 4 << 20;
	signal(SIGPIPE, SIG_IGN);
		// so a broken connection shows up as an error, not a dead team

	BSocket listener;
	BNetworkAddress local;
	local.SetToLoopback(AF_INET, 0);
	if (listener.Bind(local, true) != B_OK || listener.Listen() != B_OK)
		return 1;
	thread_id serverThread = spawn_thread(server, "server", B_NORMAL_PRIORITY,
		&listener);
	resume_thread(serverThread);

	bigtime_t start = system_time();
	int errors = 0;
	{
		BSocketMessenger messenger(listener.Local(), 5000000);
		sender_args args[16];
		thread_id threads[16];
		for (int i = 0; i < senders && i < 16; i++) {
			args[i].messenger = &messenger;
			args[i].count = count;
			args[i].maxSize = maxSize;
			args[i].seed = i + 1;
			args[i].errors = 0;
			threads[i] = spawn_thread(sender, "sender", B_NORMAL_PRIORITY,
				&args[i]);
			resume_thread(threads[i]);
		}
		for (int i = 0; i < senders && i < 16; i++) {
			status_t result;
			wait_for_thread(threads[i], &result);
			errors += args[i].errors;
		}
	}
	printf("soak: %d senders x %d messages up to %lu bytes: %d errors,"
		" %ld served, %.1f s\n", senders, count, (unsigned long)maxSize,
		errors, (long)sServed, (system_time() - start) / 1e6);

	// Disconnect in the middle of an 8 MB message.
	{
		BSocket raw;
		raw.Connect(listener.Local());
		ssize_t claimed = 8 << 20;
		raw.Write(&claimed, sizeof(claimed));
		char half[65536];
		memset(half, 0, sizeof(half));
		raw.Write(half, sizeof(half));
	}
	status_t result;
	status_t waited = wait_for_thread_etc(serverThread, B_RELATIVE_TIMEOUT,
		40000000, &result);
	printf("mid-message disconnect: server %s\n", waited == B_OK
		? "noticed and returned" : "did NOT return (hang)");
	return errors == 0 && waited == B_OK ? 0 : 1;
}
