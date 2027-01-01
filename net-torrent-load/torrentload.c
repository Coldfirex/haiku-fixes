/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 */

/*!	Load like that of a torrent client: hundreds of slow two-way TCP
	connections that stay open for a long time, UDP to many ports beside them,
	one poll() (or select()) over all of the sockets, and the received data
	written in random order into a large sparse file.

	On the peer:
		torrentload peer [-p port] [-u udp ports] [-r rate %] [-t seconds]
	On the machine under test:
		torrentload client <IPv4 address of the peer> [-p port] [-n connections]
			[-t seconds] [-u udp ports] [-U udp packets per second]
			[-r rate %] [-c connections replaced per minute]
			[-f file] [-m file size in MiB] [-S]

	-S uses select() instead of poll(). The roles can be swapped, to test
	accept() instead of connect(). Give both sides the same port numbers.

	TCP carries numbered frames with a payload both sides can compute, so lost,
	repeated, reordered or changed data is found by the receiver. UDP packets
	are sent back by the peer; losing some is allowed and only counted. Every
	block of the file is read back and compared at the end, some also while the
	test runs. The client exits with 0 only if nothing was wrong.
*/


#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>


#define MAGIC			0x544c4f44
#define MAX_PAYLOAD		16384
#define MAX_CONNECTIONS	2000
#define MAX_UDP			1000
#define UDP_PAYLOAD		1200
#define QUEUE_SIZE		128
#define STALL_SECONDS	60
#define FINISH_SECONDS	120

enum { FRAME_HELLO = 1, FRAME_DATA, FRAME_END };
enum { FREE = 0, CONNECTING, OPEN };

typedef unsigned int u32;

struct frame {
	u32	magic;
	u32	type;
	u32	id;			/* number of the connection */
	u32	sequence;
	u32	length;		/* of the payload */
};

#define FRAME_SIZE	((int)sizeof(struct frame))

struct connection {
	int		fd;
	int		state;
	u32		id;
	int		greeted;		/* the peer knows the id */
	int		ending;			/* send the end frame next */
	int		end_queued;
	int		write_closed;
	int		end_received;
	int		read_closed;
	int		stalled;		/* already reported */
	u32		out_sequence;
	u32		in_sequence;
	double	rate;			/* bytes per second */
	double	budget;
	double	next_rate;
	double	last_refill;
	double	last_in;		/* last time data arrived */
	double	blocked_since;	/* unsent data waits since then, or 0 */
	double	ending_since;
	int		out_length;
	int		out_done;
	int		in_done;
	int		poll_index;
	char	out[FRAME_SIZE + MAX_PAYLOAD];
	char	in[FRAME_SIZE + MAX_PAYLOAD];
};

struct block {
	u32		id;
	u32		sequence;
	u32		length;
	char	data[MAX_PAYLOAD];
};

struct slot {
	u32		id;				/* 0: never written */
	u32		sequence;
	u32		length;
};

static int sIsClient;
static int sUseSelect;
static int sPort = 21000;
static int sTargetCount = 400;
static int sSeconds = 60;
static int sUDPPorts = 200;
static int sUDPRate = 500;
static int sRatePercent = 100;
static int sChurn = 0;
static const char* sFile;
static long sFileMB = 1024;
static struct sockaddr_in sPeer;

static struct connection* sConnections[MAX_CONNECTIONS];
/* connects that took under 0.5, 1.5, 3.5, 7.5 s, and longer */
static u32 sConnectTimes[5];
static double sConnectMax;
static int sUDP[MAX_UDP];
static int sUDPCount;
static int sListener = -1;
static u32 sNextID = 1;
static u32 sRandom = 2463534242U;
static volatile sig_atomic_t sStop;

/* statistics, main thread */
static double sBytesIn, sBytesOut;
static u32 sOpened, sFinished, sErrors, sStalls, sEmptyWakeups;
static u32 sUDPSent, sUDPBack, sUDPBad, sUDPForeign, sUDPSendErrors;
static double sLongestSilence, sLongestLoop, sLongestPause;

/* the file, written by a thread of its own */
static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t sWork = PTHREAD_COND_INITIALIZER;
static struct block* sQueue;
static int sQueueHead, sQueueCount, sQueueDone;
static struct slot* sSlots;
static long sSlotCount;
static u32 sFileErrors, sFileWrites, sFileChecks;
static double sLongestWrite;


static double
now(void)
{
	struct timespec time;
	clock_gettime(CLOCK_MONOTONIC, &time);
	return time.tv_sec + time.tv_nsec / 1000000000.0;
}


static u32
next_random(u32* state)
{
	*state ^= *state << 13;
	*state ^= *state >> 17;
	*state ^= *state << 5;
	return *state;
}


static u32
pattern_start(u32 id, u32 side, u32 sequence)
{
	u32 value = id * 2654435761U ^ (sequence + 1) * 2246822519U
		^ (side + 1) * 3266489917U;
	value ^= value >> 15;
	return value * 668265263U;
}


static void
fill_pattern(char* data, int length, u32 id, u32 side, u32 sequence)
{
	u32 value = pattern_start(id, side, sequence);
	int i;
	for (i = 0; i < length; i++) {
		if ((i & 3) == 0)
			value = value * 1664525U + 1013904223U;
		data[i] = (char)(value >> (8 * (i & 3)));
	}
}


/*!	Returns the offset of the first wrong byte, or -1. */
static int
check_pattern(const char* data, int length, u32 id, u32 side, u32 sequence)
{
	u32 value = pattern_start(id, side, sequence);
	int i;
	for (i = 0; i < length; i++) {
		if ((i & 3) == 0)
			value = value * 1664525U + 1013904223U;
		if (data[i] != (char)(value >> (8 * (i & 3))))
			return i;
	}
	return -1;
}


static void
stop(int signal)
{
	(void)signal;
	sStop = 1;
}


static int
set_nonblocking(int fd)
{
	int flags = fcntl(fd, F_GETFL, 0);
	return fcntl(fd, F_SETFL, flags | O_NONBLOCK);
}


/* #pragma mark - file */


static int
check_slot(int fd, long index, const char* when)
{
	static char buffer[MAX_PAYLOAD];
	struct slot* slot = &sSlots[index];
	int length = slot->id != 0 ? (int)slot->length : MAX_PAYLOAD;
	int bad = -1;
	int i;
	ssize_t result = pread(fd, buffer, length, (off_t)index * MAX_PAYLOAD);

	sFileChecks++;
	if (result != length) {
		printf("FILE ERROR (%s): slot %ld: read %ld of %d: %s\n", when, index,
			(long)result, length, result < 0 ? strerror(errno) : "short");
		sFileErrors++;
		return -1;
	}
	if (slot->id != 0) {
		bad = check_pattern(buffer, length, slot->id, 1, slot->sequence);
	} else {
		for (i = 0; i < length && bad < 0; i++) {
			if (buffer[i] != 0)
				bad = i;
		}
	}
	if (bad >= 0) {
		printf("FILE ERROR (%s): slot %ld (connection %u frame %u length %d): "
			"wrong from byte %d\n", when, index, slot->id, slot->sequence,
			length, bad);
		sFileErrors++;
		return -1;
	}
	return 0;
}


static void*
file_writer(void* data)
{
	int fd = *(int*)data;
	u32 random = 88172645U;

	for (;;) {
		struct block* block;
		struct slot* slot;
		long index;
		double start;
		double elapsed;
		ssize_t result;

		pthread_mutex_lock(&sLock);
		while (sQueueCount == 0 && !sQueueDone)
			pthread_cond_wait(&sWork, &sLock);
		if (sQueueCount == 0) {
			pthread_mutex_unlock(&sLock);
			break;
		}
		block = &sQueue[sQueueHead];
		pthread_mutex_unlock(&sLock);

		index = next_random(&random) % sSlotCount;
		slot = &sSlots[index];
		start = now();
		result = pwrite(fd, block->data, block->length,
			(off_t)index * MAX_PAYLOAD);
		elapsed = now() - start;
		if (elapsed > sLongestWrite)
			sLongestWrite = elapsed;
		sFileWrites++;
		if (result != (ssize_t)block->length) {
			printf("FILE ERROR (write): slot %ld: wrote %ld of %u: %s\n",
				index, (long)result, block->length,
				result < 0 ? strerror(errno) : "short");
			sFileErrors++;
		} else {
			slot->id = block->id;
			slot->sequence = block->sequence;
			slot->length = block->length;
		}

		pthread_mutex_lock(&sLock);
		sQueueHead = (sQueueHead + 1) % QUEUE_SIZE;
		sQueueCount--;
		pthread_mutex_unlock(&sLock);

		if (sFileWrites % 16 == 0) {
			index = next_random(&random) % sSlotCount;
			if (sSlots[index].id != 0)
				check_slot(fd, index, "running");
		}
	}
	return NULL;
}


static int
queue_full(void)
{
	int full;
	if (sQueue == NULL)
		return 0;
	pthread_mutex_lock(&sLock);
	full = sQueueCount == QUEUE_SIZE;
	pthread_mutex_unlock(&sLock);
	return full;
}


/*!	There must be room; only the main thread adds blocks. */
static void
queue_block(struct connection* connection, struct frame* frame,
	const char* data)
{
	struct block* block;
	pthread_mutex_lock(&sLock);
	block = &sQueue[(sQueueHead + sQueueCount) % QUEUE_SIZE];
	pthread_mutex_unlock(&sLock);

	block->id = connection->id;
	block->sequence = frame->sequence;
	block->length = frame->length;
	memcpy(block->data, data, frame->length);

	pthread_mutex_lock(&sLock);
	sQueueCount++;
	pthread_cond_signal(&sWork);
	pthread_mutex_unlock(&sLock);
}


/* #pragma mark - connections */


static void
drop(int index, const char* reason, int error)
{
	struct connection* connection = sConnections[index];
	if (reason != NULL) {
		printf("TCP ERROR: connection %u: %s%s%s (sent %u frames, received "
			"%u, ending %d)\n", connection->id, reason, error != 0 ? ": " : "",
			error != 0 ? strerror(error) : "", connection->out_sequence,
			connection->in_sequence, connection->ending);
		sErrors++;
	} else
		sFinished++;
	close(connection->fd);
	free(connection);
	sConnections[index] = NULL;
}


static struct connection*
add_connection(int fd, int state)
{
	struct connection* connection;
	int i;
	for (i = 0; i < MAX_CONNECTIONS && sConnections[i] != NULL; i++)
		;
	if (i == MAX_CONNECTIONS)
		return NULL;
	connection = (struct connection*)calloc(1, sizeof(struct connection));
	if (connection == NULL)
		return NULL;
	connection->fd = fd;
	connection->state = state;
	connection->last_in = connection->last_refill = now();
	connection->poll_index = -1;
	sConnections[i] = connection;
	sOpened++;
	return connection;
}


static void
queue_frame(struct connection* connection, u32 type, u32 length)
{
	struct frame frame;
	frame.magic = MAGIC;
	frame.type = type;
	frame.id = connection->id;
	frame.sequence = connection->out_sequence++;
	frame.length = length;
	memcpy(connection->out, &frame, FRAME_SIZE);
	fill_pattern(connection->out + FRAME_SIZE, length, connection->id,
		sIsClient ? 0 : 1, frame.sequence);
	connection->out_length = FRAME_SIZE + length;
	connection->out_done = 0;
}


static int
open_connection(void)
{
	struct connection* connection;
	int fd = socket(AF_INET, SOCK_STREAM, 0);
	if (fd < 0) {
		printf("TCP ERROR: socket(): %s\n", strerror(errno));
		sErrors++;
		return -1;
	}
	set_nonblocking(fd);
	if (connect(fd, (struct sockaddr*)&sPeer, sizeof(sPeer)) != 0
		&& errno != EINPROGRESS) {
		printf("TCP ERROR: connect(): %s\n", strerror(errno));
		sErrors++;
		close(fd);
		return -1;
	}
	connection = add_connection(fd, CONNECTING);
	if (connection == NULL) {
		printf("TCP ERROR: no room for another connection\n");
		sErrors++;
		close(fd);
		return -1;
	}
	connection->id = sNextID++;
	connection->greeted = 1;
	queue_frame(connection, FRAME_HELLO, 0);
	return 0;
}


/* The retransmit timer runs after 1 s, 3 s, 7 s: each step shows up. */
static void
count_connect(double took)
{
	sConnectTimes[took < 0.5 ? 0 : took < 1.5 ? 1 : took < 3.5 ? 2
		: took < 7.5 ? 3 : 4]++;
	if (took > sConnectMax)
		sConnectMax = took;
}


static void
pick_rate(struct connection* connection, double time)
{
	u32 kind = next_random(&sRandom) % 10;
	double rate = kind == 0 ? 64 : kind < 6 ? 1024 : kind < 9 ? 10240 : 51200;
	connection->rate = rate * sRatePercent / 100;
	if (connection->rate < 64)
		connection->rate = 64;
	connection->next_rate = time + 5 + next_random(&sRandom) % 26;
	if (connection->budget < 0)
		connection->budget = 0;
}


/*!	Queues the next frame if the connection may send one now. */
static void
prepare_output(struct connection* connection, double time)
{
	int limit;
	int length;

	if (!connection->greeted || connection->end_queued
		|| connection->state != OPEN) {
		return;
	}
	if (time >= connection->next_rate)
		pick_rate(connection, time);
	connection->budget += (time - connection->last_refill) * connection->rate;
	connection->last_refill = time;
	if (connection->budget > 2 * MAX_PAYLOAD)
		connection->budget = 2 * MAX_PAYLOAD;
	if (connection->out_done < connection->out_length)
		return;

	if (connection->ending) {
		queue_frame(connection, FRAME_END, 0);
		connection->end_queued = 1;
		return;
	}
	if (connection->budget <= 0)
		return;

	limit = (int)(connection->rate * 8);
	if (limit > MAX_PAYLOAD)
		limit = MAX_PAYLOAD;
	/* whole blocks half of the time, as a torrent client has them */
	length = (next_random(&sRandom) & 1) != 0
		? limit : 1 + (int)(next_random(&sRandom) % limit);
	queue_frame(connection, FRAME_DATA, length);
	connection->budget -= FRAME_SIZE + length;
}


/*!	Returns 0, or -1 if the connection is gone. */
static int
write_output(int index, double time)
{
	struct connection* connection = sConnections[index];
	while (connection->out_done < connection->out_length) {
		ssize_t result = send(connection->fd,
			connection->out + connection->out_done,
			connection->out_length - connection->out_done, 0);
		if (result < 0 && errno == EINTR)
			continue;
		if (result < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
			if (connection->blocked_since == 0)
				connection->blocked_since = time;
			return 0;
		}
		if (result <= 0) {
			drop(index, "send()", result < 0 ? errno : 0);
			return -1;
		}
		connection->out_done += result;
		connection->blocked_since = 0;
		sBytesOut += result;
	}
	if (connection->end_queued && !connection->write_closed) {
		if (shutdown(connection->fd, SHUT_WR) != 0) {
			drop(index, "shutdown()", errno);
			return -1;
		}
		connection->write_closed = 1;
	}
	return 0;
}


/*!	Handles a complete frame. Returns 0, or -1 if the connection is gone. */
static int
handle_frame(int index, struct frame* frame)
{
	struct connection* connection = sConnections[index];
	const char* payload = connection->in + FRAME_SIZE;
	int bad;

	if (frame->sequence != connection->in_sequence) {
		drop(index, "wrong frame number", 0);
		return -1;
	}
	connection->in_sequence++;

	if (frame->type == FRAME_HELLO && !sIsClient && !connection->greeted) {
		connection->id = frame->id;
		connection->greeted = 1;
		return 0;
	}
	if (!connection->greeted || frame->id != connection->id
		|| connection->end_received) {
		drop(index, "unexpected frame", 0);
		return -1;
	}
	if (frame->type == FRAME_END) {
		connection->end_received = 1;
		if (!connection->ending) {
			connection->ending = 1;
			connection->ending_since = now();
		}
		return 0;
	}
	if (frame->type != FRAME_DATA) {
		drop(index, "unknown frame type", 0);
		return -1;
	}
	bad = check_pattern(payload, frame->length, frame->id, sIsClient ? 1 : 0,
		frame->sequence);
	if (bad >= 0) {
		printf("frame %u, length %u, first wrong byte %d\n", frame->sequence,
			frame->length, bad);
		drop(index, "WRONG DATA", 0);
		return -1;
	}
	if (sQueue != NULL)
		queue_block(connection, frame, payload);
	return 0;
}


static void
read_input(int index, double time)
{
	struct connection* connection = sConnections[index];
	int rounds;

	for (rounds = 0; rounds < 8; rounds++) {
		struct frame frame;
		int wanted = FRAME_SIZE;
		ssize_t result;

		if (queue_full())
			return;
		if (connection->in_done >= FRAME_SIZE) {
			memcpy(&frame, connection->in, FRAME_SIZE);
			wanted += frame.length;
		}
		result = recv(connection->fd, connection->in + connection->in_done,
			wanted - connection->in_done, 0);
		if (result < 0 && errno == EINTR)
			continue;
		if (result < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
			if (rounds == 0)
				sEmptyWakeups++;
			return;
		}
		if (result < 0) {
			drop(index, "recv()", errno);
			return;
		}
		if (result == 0) {
			if (!connection->end_received || connection->in_done != 0)
				drop(index, "closed before the end frame", 0);
			else
				connection->read_closed = 1;
			return;
		}

		if (time - connection->last_in > sLongestSilence)
			sLongestSilence = time - connection->last_in;
		connection->last_in = time;
		connection->stalled = 0;
		sBytesIn += result;
		connection->in_done += result;

		if (connection->in_done == FRAME_SIZE && wanted == FRAME_SIZE) {
			memcpy(&frame, connection->in, FRAME_SIZE);
			if (frame.magic != MAGIC || frame.length > MAX_PAYLOAD) {
				drop(index, "WRONG DATA in a frame header", 0);
				return;
			}
			wanted += frame.length;
		}
		if (connection->in_done >= FRAME_SIZE
			&& connection->in_done == wanted) {
			connection->in_done = 0;
			if (handle_frame(index, &frame) != 0)
				return;
		}
	}
}


/* #pragma mark - UDP */


static int
bind_udp(int port)
{
	struct sockaddr_in address;
	int size = 256 * 1024;
	int fd = socket(AF_INET, SOCK_DGRAM, 0);
	if (fd < 0)
		return -1;
	memset(&address, 0, sizeof(address));
	address.sin_family = AF_INET;
	address.sin_port = htons(port);
	if (bind(fd, (struct sockaddr*)&address, sizeof(address)) != 0) {
		close(fd);
		return -1;
	}
	setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
	set_nonblocking(fd);
	return fd;
}


static void
send_udp(void)
{
	char packet[UDP_PAYLOAD];
	struct sockaddr_in address = sPeer;
	u32 sequence = sUDPSent;
	u32 length = 16 + next_random(&sRandom) % (UDP_PAYLOAD - 15);
	u32 magic = MAGIC;

	memcpy(packet, &sequence, 4);
	memcpy(packet + 4, &length, 4);
	memcpy(packet + 8, &magic, 4);
	fill_pattern(packet + 12, length - 12, sequence, 2, length);
	address.sin_port = htons(sPort + 1 + next_random(&sRandom) % sUDPPorts);
	if (sendto(sUDP[0], packet, length, 0, (struct sockaddr*)&address,
			sizeof(address)) != (ssize_t)length)
		sUDPSendErrors++;
	sUDPSent++;
}


static void
read_udp(int fd)
{
	char packet[2048];
	int rounds;
	for (rounds = 0; rounds < 64; rounds++) {
		struct sockaddr_in from;
		socklen_t fromLength = sizeof(from);
		u32 sequence;
		u32 length;
		u32 magic = 0;
		ssize_t result = recvfrom(fd, packet, sizeof(packet), 0,
			(struct sockaddr*)&from, &fromLength);
		if (result < 0)
			return;
		if (result >= 16)
			memcpy(&magic, packet + 8, 4);
		if (magic != MAGIC) {
			/* broadcasts of other devices, or damaged */
			sUDPForeign++;
			continue;
		}
		sUDPBack++;
		if (result >= 16) {
			memcpy(&sequence, packet, 4);
			memcpy(&length, packet + 4, 4);
		}
		if (result < 16 || length != (u32)result
			|| check_pattern(packet + 12, length - 12, sequence, 2, length)
				>= 0) {
			sUDPBad++;
			continue;
		}
		if (!sIsClient) {
			sUDPSent++;
			if (sendto(fd, packet, result, 0, (struct sockaddr*)&from,
					fromLength) != result)
				sUDPSendErrors++;
		}
	}
}


/* #pragma mark - main loop */


static int
count_connections(void)
{
	int count = 0;
	int i;
	for (i = 0; i < MAX_CONNECTIONS; i++) {
		if (sConnections[i] != NULL)
			count++;
	}
	return count;
}


/*!	poll(), or the same with select(). */
static int
wait_for_events(struct pollfd* fds, int count, int timeout)
{
	fd_set readSet;
	fd_set writeSet;
	struct timeval time;
	int highest = -1;
	int result;
	int i;

	if (!sUseSelect)
		return poll(fds, count, timeout);

	FD_ZERO(&readSet);
	FD_ZERO(&writeSet);
	for (i = 0; i < count; i++) {
		if (fds[i].fd >= FD_SETSIZE) {
			errno = EINVAL;
			return -1;
		}
		if ((fds[i].events & POLLIN) != 0)
			FD_SET(fds[i].fd, &readSet);
		if ((fds[i].events & POLLOUT) != 0)
			FD_SET(fds[i].fd, &writeSet);
		if (fds[i].fd > highest)
			highest = fds[i].fd;
	}
	time.tv_sec = timeout / 1000;
	time.tv_usec = (timeout % 1000) * 1000;
	result = select(highest + 1, &readSet, &writeSet, NULL, &time);
	for (i = 0; i < count; i++) {
		fds[i].revents = 0;
		if (result > 0 && FD_ISSET(fds[i].fd, &readSet))
			fds[i].revents |= POLLIN;
		if (result > 0 && FD_ISSET(fds[i].fd, &writeSet))
			fds[i].revents |= POLLOUT;
	}
	return result;
}


static void
report(double elapsed)
{
	printf("%6.0f s: %d connections (opened %u, finished %u), in %.1f MB, out "
		"%.1f MB, errors %u, stalls %u, silence max %.1f s, loop max %.2f s, "
		"empty wakeups %u, udp sent %u received %u bad %u foreign %u failed %u",
		elapsed, count_connections(), sOpened, sFinished, sBytesIn / 1e6,
		sBytesOut / 1e6, sErrors, sStalls, sLongestSilence, sLongestLoop,
		sEmptyWakeups, sUDPSent, sUDPBack, sUDPBad, sUDPForeign, sUDPSendErrors);
	if (sFile != NULL) {
		printf(", file writes %u checks %u errors %u, write max %.2f s, "
			"paused max %.1f s", sFileWrites, sFileChecks, sFileErrors,
			sLongestWrite, sLongestPause);
	}
	printf("\n");
	fflush(stdout);
}


static void
accept_connections(void)
{
	int rounds;
	for (rounds = 0; rounds < 64; rounds++) {
		int fd = accept(sListener, NULL, NULL);
		if (fd < 0) {
			if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) {
				printf("TCP ERROR: accept(): %s\n", strerror(errno));
				sErrors++;
			}
			return;
		}
		set_nonblocking(fd);
		if (add_connection(fd, OPEN) == NULL) {
			printf("TCP ERROR: no room for an accepted connection\n");
			sErrors++;
			close(fd);
		}
	}
}


static void
run(void)
{
	static struct pollfd fds[MAX_CONNECTIONS + MAX_UDP + 1];
	double start = now();
	double end = sSeconds > 0 ? start + sSeconds : 0;
	double lastReport = start;
	double lastLoop = start;
	double nextChurn = start + 10;
	double udpDue = 0;
	double pausedSince = 0;
	int finishing = 0;

	for (;;) {
		double time = now();
		int paused = queue_full();
		int count = 0;
		int connecting = 0;
		int alive = 0;
		int result;
		int i;

		if (time - lastLoop > sLongestLoop)
			sLongestLoop = time - lastLoop;

		if (!finishing && (sStop || (end != 0 && time >= end))) {
			finishing = 1;
			printf("%6.0f s: finishing\n", time - start);
			fflush(stdout);
		}

		/* a full queue is the disk's fault, not a stalled connection */
		if (paused && pausedSince == 0)
			pausedSince = time;
		if (pausedSince != 0) {
			if (time - pausedSince > sLongestPause)
				sLongestPause = time - pausedSince;
			for (i = 0; i < MAX_CONNECTIONS; i++) {
				if (sConnections[i] != NULL)
					sConnections[i]->last_in = time;
			}
			if (!paused)
				pausedSince = 0;
		}

		if (sIsClient && !finishing && sChurn > 0 && time >= nextChurn) {
			i = next_random(&sRandom) % MAX_CONNECTIONS;
			while (sConnections[i] == NULL && count_connections() > 0)
				i = (i + 1) % MAX_CONNECTIONS;
			if (sConnections[i] != NULL && sConnections[i]->state == OPEN
				&& !sConnections[i]->ending) {
				sConnections[i]->ending = 1;
				sConnections[i]->ending_since = time;
			}
			nextChurn += 60.0 / sChurn;
		}

		if (sListener >= 0) {
			fds[count].fd = sListener;
			fds[count++].events = POLLIN;
		}
		for (i = 0; i < sUDPCount; i++) {
			fds[count].fd = sUDP[i];
			fds[count++].events = POLLIN;
		}

		for (i = 0; i < MAX_CONNECTIONS; i++) {
			struct connection* connection = sConnections[i];
			if (connection == NULL)
				continue;

			if (finishing && !connection->ending
				&& connection->state == OPEN && connection->greeted) {
				connection->ending = 1;
				connection->ending_since = time;
			}
			prepare_output(connection, time);
			if (connection->state == OPEN && write_output(i, time) != 0)
				continue;
			if (connection->write_closed && connection->read_closed) {
				drop(i, NULL, 0);
				continue;
			}
			if (connection->ending
				&& time - connection->ending_since > FINISH_SECONDS) {
				drop(i, "did not finish", 0);
				continue;
			}
			if (connection->state == CONNECTING
				&& time - connection->last_refill > 90) {
				drop(i, "connect() takes over 90 s", 0);
				continue;
			}
			if (!connection->stalled && connection->state == OPEN
				&& !connection->read_closed
				&& (time - connection->last_in > STALL_SECONDS
					|| (connection->blocked_since != 0
						&& time - connection->blocked_since
							> STALL_SECONDS))) {
				printf("%6.0f s: STALL: connection %u: nothing received for "
					"%.0f s, send blocked for %.0f s\n", time - start,
					connection->id, time - connection->last_in,
					connection->blocked_since != 0
						? time - connection->blocked_since : 0.0);
				fflush(stdout);
				connection->stalled = 1;
				sStalls++;
			}

			alive++;
			if (connection->state == CONNECTING)
				connecting++;
			connection->poll_index = -1;
			fds[count].fd = connection->fd;
			fds[count].events = 0;
			if (connection->state == CONNECTING
				|| connection->out_done < connection->out_length)
				fds[count].events |= POLLOUT;
			if (connection->state == OPEN && !paused
				&& !connection->read_closed)
				fds[count].events |= POLLIN;
			if (fds[count].events != 0)
				connection->poll_index = count++;
		}

		if (sIsClient && !finishing) {
			/* not all at once: the peer's listen queue is limited */
			while (alive < sTargetCount && connecting < 32) {
				if (open_connection() != 0)
					break;
				alive++;
				connecting++;
			}
			if (sUDPCount > 0) {
				udpDue += (time - lastLoop) * sUDPRate;
				if (udpDue > sUDPRate)
					udpDue = sUDPRate;
				for (; udpDue >= 1; udpDue--)
					send_udp();
			}
		}
		lastLoop = time;

		if (time - lastReport >= 10) {
			report(time - start);
			lastReport = time;
		}
		if (finishing && alive == 0)
			break;

		result = wait_for_events(fds, count, 20);
		if (result < 0 && errno != EINTR) {
			printf("POLL ERROR: %s with %d descriptors\n", strerror(errno),
				count);
			sErrors++;
			break;
		}
		if (result <= 0)
			continue;

		time = now();
		count = 0;
		if (sListener >= 0 && (fds[count++].revents & POLLIN) != 0)
			accept_connections();
		for (i = 0; i < sUDPCount; i++) {
			if (fds[count++].revents != 0)
				read_udp(sUDP[i]);
		}
		for (i = 0; i < MAX_CONNECTIONS; i++) {
			struct connection* connection = sConnections[i];
			int events;
			if (connection == NULL || connection->poll_index < 0)
				continue;
			events = fds[connection->poll_index].revents;
			connection->poll_index = -1;
			if ((events & POLLNVAL) != 0) {
				drop(i, "POLLNVAL from poll()", 0);
				continue;
			}
			if (connection->state == CONNECTING) {
				int error = 0;
				socklen_t length = sizeof(error);
				if (events == 0)
					continue;
				getsockopt(connection->fd, SOL_SOCKET, SO_ERROR, &error,
					&length);
				if (error != 0) {
					drop(i, "connect()", error);
					continue;
				}
				count_connect(time - connection->last_refill);
				connection->state = OPEN;
				connection->last_in = connection->last_refill = time;
				continue;
			}
			if ((events & (POLLIN | POLLHUP | POLLERR)) != 0
				&& !connection->read_closed)
				read_input(i, time);
		}
	}
	report(now() - start);
}


static int
usage(void)
{
	fprintf(stderr, "usage: torrentload peer|client <address> [options], see "
		"the top of torrentload.c\n");
	return 2;
}


int
main(int argc, char** argv)
{
	pthread_t writer;
	struct rlimit limit;
	int fileFD = -1;
	int failed;
	int option;
	int i;

	if (argc < 2)
		return usage();
	memset(&sPeer, 0, sizeof(sPeer));
	sPeer.sin_family = AF_INET;
	if (strcmp(argv[1], "client") == 0 && argc >= 3) {
		sIsClient = 1;
		if (inet_aton(argv[2], &sPeer.sin_addr) == 0)
			return usage();
		argc -= 2;
		argv += 2;
	} else if (strcmp(argv[1], "peer") == 0) {
		sSeconds = 0;
		argc--;
		argv++;
	} else
		return usage();

	while ((option = getopt(argc, argv, "p:n:t:u:U:r:c:f:m:S")) != -1) {
		switch (option) {
			case 'p': sPort = atoi(optarg); break;
			case 'n': sTargetCount = atoi(optarg); break;
			case 't': sSeconds = atoi(optarg); break;
			case 'u': sUDPPorts = atoi(optarg); break;
			case 'U': sUDPRate = atoi(optarg); break;
			case 'r': sRatePercent = atoi(optarg); break;
			case 'c': sChurn = atoi(optarg); break;
			case 'f': sFile = optarg; break;
			case 'm': sFileMB = atol(optarg); break;
			case 'S': sUseSelect = 1; break;
			default: return usage();
		}
	}
	if (sTargetCount < 1 || sTargetCount > MAX_CONNECTIONS || sUDPPorts < 0
		|| sUDPPorts > MAX_UDP || sFileMB < 1 || (!sIsClient && sFile != NULL))
		return usage();
	sPeer.sin_port = htons(sPort);
	sRandom ^= (u32)time(NULL) * 2654435761U;
	if (sRandom == 0)
		sRandom = 1;

	/* RenkuOS starts programs with a limit of 256 */
	if (getrlimit(RLIMIT_NOFILE, &limit) == 0
		&& limit.rlim_cur < MAX_CONNECTIONS + MAX_UDP + 32) {
		limit.rlim_cur = MAX_CONNECTIONS + MAX_UDP + 32;
		if (limit.rlim_max != RLIM_INFINITY && limit.rlim_max < limit.rlim_cur)
			limit.rlim_cur = limit.rlim_max;
		if (setrlimit(RLIMIT_NOFILE, &limit) != 0)
			perror("setrlimit(RLIMIT_NOFILE)");
	}

	signal(SIGPIPE, SIG_IGN);
	signal(SIGINT, stop);
	signal(SIGTERM, stop);

	if (sIsClient) {
		if (sUDPPorts > 0) {
			sUDP[0] = bind_udp(0);
			if (sUDP[0] < 0) {
				perror("UDP socket");
				return 1;
			}
			sUDPCount = 1;
		}
	} else {
		struct sockaddr_in address;
		int on = 1;
		for (i = 0; i < sUDPPorts; i++) {
			sUDP[i] = bind_udp(sPort + 1 + i);
			if (sUDP[i] < 0) {
				fprintf(stderr, "UDP port %d: %s\n", sPort + 1 + i,
					strerror(errno));
				return 1;
			}
			sUDPCount++;
		}
		memset(&address, 0, sizeof(address));
		address.sin_family = AF_INET;
		address.sin_port = htons(sPort);
		sListener = socket(AF_INET, SOCK_STREAM, 0);
		setsockopt(sListener, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));
		if (bind(sListener, (struct sockaddr*)&address, sizeof(address)) != 0
			|| listen(sListener, 128) != 0) {
			perror("listening socket");
			return 1;
		}
		set_nonblocking(sListener);
	}

	if (sFile != NULL) {
		sSlotCount = sFileMB * (1024 * 1024 / MAX_PAYLOAD);
		sSlots = (struct slot*)calloc(sSlotCount, sizeof(struct slot));
		sQueue = (struct block*)malloc(QUEUE_SIZE * sizeof(struct block));
		fileFD = open(sFile, O_RDWR | O_CREAT | O_TRUNC, 0644);
		if (sSlots == NULL || sQueue == NULL || fileFD < 0
			|| ftruncate(fileFD, (off_t)sSlotCount * MAX_PAYLOAD) != 0) {
			perror(sFile);
			return 1;
		}
		if (pthread_create(&writer, NULL, file_writer, &fileFD) != 0) {
			fprintf(stderr, "no writer thread\n");
			return 1;
		}
	}

	run();

	if (sFile != NULL) {
		long written = 0;
		pthread_mutex_lock(&sLock);
		sQueueDone = 1;
		pthread_cond_signal(&sWork);
		pthread_mutex_unlock(&sLock);
		pthread_join(writer, NULL);
		if (fsync(fileFD) != 0) {
			printf("FILE ERROR: fsync(): %s\n", strerror(errno));
			sFileErrors++;
		}
		for (i = 0; i < sSlotCount; i++) {
			if (sSlots[i].id != 0)
				written++;
			check_slot(fileFD, i, "at the end");
		}
		printf("file: %ld of %ld slots written, all slots compared, errors "
			"%u\n", written, sSlotCount, sFileErrors);
		close(fileFD);
	}

	if (sIsClient) {
		printf("connects: %u under 0.5 s, %u under 1.5 s, %u under 3.5 s, %u "
			"under 7.5 s, %u longer, max %.1f s\n", sConnectTimes[0],
			sConnectTimes[1], sConnectTimes[2], sConnectTimes[3],
			sConnectTimes[4], sConnectMax);
	}

	failed = sErrors != 0 || sStalls != 0 || sUDPBad != 0 || sFileErrors != 0
		|| sFinished == 0 || sFinished != sOpened;
	printf("RESULT: %s\n", failed ? "FAILED" : "passed");
	return failed ? 1 : 0;
}
