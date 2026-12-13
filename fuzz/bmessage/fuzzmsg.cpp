/*
 * fuzzmsg: fuzz BMessage::Unflatten() in all the formats it accepts (Haiku,
 * R5, R5 swapped, Dano, Dano swapped, KMessage), then use the result the way
 * applications do. Run it under the guarded heap.
 *
 * Inputs are random valid messages, flattened in one of the formats and then
 * mutated, or plain random bytes behind a valid magic. Each input is written
 * to fuzzmsg-current-<seed>.bin (a shared mapping, so it is there after a
 * crash, a guarded heap stop or a kill) before it is parsed. A watchdog
 * thread stops a run that makes no progress for 10 s ("HANG").
 *
 * Usage: fuzzmsg <iterations> <seed>      fuzz
 *        fuzzmsg -r <file>                 replay one input
 */

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#include <ByteOrder.h>
#include <image.h>
#include <Message.h>
#include <OS.h>
#include <String.h>

#include <KMessage.h>
#include <MessageAdapter.h>
#include <MessagePrivate.h>


static const size_t kMaxInput = 256 * 1024;
static const uint32 kKMessageMagic = 'kMsG';
	// KMessage::kMessageHeaderMagic, which is private

static uint32 sState;
static long sIteration;
static volatile long sProgress;
static uint8* sCurrent;		// shared mapping: uint32 size, then the input
static const char* sSeedText = "1";
static int sCurrentFormat;
static long sParsedOK[8];
static long sUnmutated[8];
static long sUnmutatedOK[8];


static void
save_input(const char* kind)
{
	// a copy of the current input, for findings that are not crashes
	char path[96];
	snprintf(path, sizeof(path), "%s-%s-%ld.bin", kind, sSeedText,
		sIteration);
	FILE* file = fopen(path, "wb");
	if (file == NULL)
		return;
	uint32 size;
	memcpy(&size, sCurrent, sizeof(size));
	fwrite(sCurrent, 1, sizeof(size) + size, file);
	fclose(file);
}


static uint32
rnd()
{
	// xorshift32, so runs are repeatable from the seed
	sState ^= sState << 13;
	sState ^= sState >> 17;
	sState ^= sState << 5;
	return sState;
}


// #pragma mark - random valid messages


static void
random_name(char* name, size_t size)
{
	static const char* kNames[] = {"be:a", "name", "refs", "specifiers",
		"_previous_", "x", "field", "be:what", "_name"};
	if (rnd() % 3 != 0) {
		strlcpy(name, kNames[rnd() % (sizeof(kNames) / sizeof(kNames[0]))],
			size);
		return;
	}
	size_t length = 1 + rnd() % (rnd() % 8 == 0 ? size - 1 : 12);
	for (size_t i = 0; i < length; i++)
		name[i] = 'a' + rnd() % 26;
	name[length] = '\0';
}


// #pragma mark - nothing leaves this team


/*	A parsed message can ask for a reply to any port in the system: BMessage
	sends B_NO_REPLY there when it is destroyed or emptied (also when
	_ValidateMessage() rejects it), and may give the port or an area to another
	team on the way. The executable's definitions come first in the symbol
	lookup, so libbe's calls end here: while an input is being parsed and used
	(sBlocking), they write nothing and give nothing away. At other times they
	call the real functions in libroot, which libbe needs at startup (it asks
	the launch_daemon for the registrar).
*/

static int32 sBlockedSends;
static bool sBlocking;

typedef status_t (*write_port_etc_func)(port_id, int32, const void*, size_t,
	uint32, bigtime_t);
typedef status_t (*set_port_owner_func)(port_id, team_id);
typedef area_id (*transfer_area_func)(area_id, void**, uint32, team_id);


static void*
libroot_function(const char* name)
{
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		// libroot.so, or libroot_debug.so under the guarded heap
		if (strstr(info.name, "/libroot") == NULL)
			continue;
		void* function;
		if (get_image_symbol(info.id, name, B_SYMBOL_TYPE_TEXT, &function)
				== B_OK) {
			return function;
		}
	}
	fprintf(stderr, "fuzzmsg: %s not found in libroot\n", name);
	abort();
}


extern "C" status_t
write_port_etc(port_id port, int32 code, const void* buffer, size_t size,
	uint32 flags, bigtime_t timeout)
{
	if (sBlocking) {
		atomic_add(&sBlockedSends, 1);
		return B_OK;
	}
	static write_port_etc_func real
		= (write_port_etc_func)libroot_function("write_port_etc");
	return real(port, code, buffer, size, flags, timeout);
}


extern "C" status_t
write_port(port_id port, int32 code, const void* buffer, size_t size)
{
	return write_port_etc(port, code, buffer, size, 0, 0);
}


extern "C" status_t
set_port_owner(port_id port, team_id team)
{
	if (sBlocking) {
		atomic_add(&sBlockedSends, 1);
		return B_OK;
	}
	static set_port_owner_func real
		= (set_port_owner_func)libroot_function("set_port_owner");
	return real(port, team);
}


extern "C" area_id
_kern_transfer_area(area_id area, void** address, uint32 addressSpec,
	team_id target)
{
	if (sBlocking) {
		atomic_add(&sBlockedSends, 1);
		return B_NOT_ALLOWED;
	}
	static transfer_area_func real
		= (transfer_area_func)libroot_function("_kern_transfer_area");
	return real(area, address, addressSpec, target);
}


/*	The sizes in a message header are allocated before the data is read, so a
	few bytes can ask for gigabytes; the guarded heap takes minutes for that.
	While an input is parsed, larger allocations fail, as when memory is
	short (which the parsers have to handle anyway).
*/

static const size_t kMaxAllocation = 64 * 1024 * 1024;
static int32 sRefusedAllocations;

typedef void* (*malloc_func)(size_t);


extern "C" void*
malloc(size_t size)
{
	static malloc_func real = NULL;
	if (real == NULL)
		real = (malloc_func)libroot_function("malloc");
	if (sBlocking && size > kMaxAllocation) {
		atomic_add(&sRefusedAllocations, 1);
		return NULL;
	}
	return real(size);
}


static bool
sends_are_blocked()
{
	// A message that wants a reply on a port of ours: destroying it must not
	// write there.
	port_id port = create_port(5, "fuzzmsg self test");
	BMessage message('test');
	message.AddInt32("x", 1);
	BMessage::Private(message).SetReply(B_SYSTEM_TEAM, port, 0);
	BMessage::Private(message).GetMessageHeader()->flags
		|= MESSAGE_FLAG_REPLY_REQUIRED;
	int32 before = sBlockedSends;
	sBlocking = true;
	message.MakeEmpty();
	sBlocking = false;
	ssize_t queued = port_count(port);
	delete_port(port);
	printf("self test: %ld message(s) on our port, %ld send(s) blocked\n",
		(long)queued, (long)(sBlockedSends - before));
	return queued == 0 && sBlockedSends > before;
}


static void random_message(BMessage& message, int depth);


static void
random_field(BMessage& message, int depth)
{
	char name[256];
	random_name(name, sizeof(name));
	int count = 1 + (rnd() % 4 == 0 ? rnd() % 20 : 0);

	switch (rnd() % 14) {
		case 0:
			for (int i = 0; i < count; i++)
				message.AddInt8(name, rnd());
			break;
		case 1:
			for (int i = 0; i < count; i++)
				message.AddInt16(name, rnd());
			break;
		case 2:
			for (int i = 0; i < count; i++)
				message.AddInt32(name, rnd());
			break;
		case 3:
			for (int i = 0; i < count; i++)
				message.AddInt64(name, ((int64)rnd() << 32) | rnd());
			break;
		case 4:
			for (int i = 0; i < count; i++)
				message.AddBool(name, rnd() & 1);
			break;
		case 5:
			for (int i = 0; i < count; i++)
				message.AddFloat(name, (float)(int32)rnd() / 7);
			break;
		case 6:
			for (int i = 0; i < count; i++)
				message.AddDouble(name, (double)(int32)rnd() / 7);
			break;
		case 7:
		{
			for (int i = 0; i < count; i++) {
				char text[300];
				size_t length = rnd() % (rnd() % 4 == 0 ? 299 : 20);
				for (size_t j = 0; j < length; j++)
					text[j] = ' ' + rnd() % 95;
				text[length] = '\0';
				message.AddString(name, text);
			}
			break;
		}
		case 8:
			for (int i = 0; i < count; i++)
				message.AddPoint(name, BPoint(rnd() % 100, rnd() % 100));
			break;
		case 9:
			for (int i = 0; i < count; i++) {
				message.AddRect(name, BRect(rnd() % 100, rnd() % 100,
					rnd() % 200, rnd() % 200));
			}
			break;
		case 10:
			for (int i = 0; i < count; i++)
				message.AddPointer(name, (void*)(addr_t)rnd());
			break;
		case 11:
		{
			if (depth >= 3) {
				message.AddInt32(name, 1);
				break;
			}
			for (int i = 0; i < count && i < 3; i++) {
				BMessage nested(rnd());
				random_message(nested, depth + 1);
				message.AddMessage(name, &nested);
			}
			break;
		}
		case 12:
		{
			// raw data, variable size
			for (int i = 0; i < count; i++) {
				uint8 data[200];
				size_t size = 1 + rnd() % sizeof(data);
				for (size_t j = 0; j < size; j++)
					data[j] = rnd();
				message.AddData(name, B_RAW_TYPE, data, size, false);
			}
			break;
		}
		case 13:
		{
			// an unknown type, fixed size
			uint32 type = rnd();
			size_t size = 1 + rnd() % 16;
			for (int i = 0; i < count; i++) {
				uint8 data[16];
				for (size_t j = 0; j < size; j++)
					data[j] = rnd();
				message.AddData(name, type, data, size, true, count);
			}
			break;
		}
	}
}


static void
random_message(BMessage& message, int depth)
{
	message.what = rnd() % 4 == 0 ? B_SIMPLE_DATA : rnd();
	int fields = rnd() % (depth == 0 ? 10 : 4);
	for (int i = 0; i < fields; i++)
		random_field(message, depth);
	if (depth == 0 && rnd() % 6 == 0)
		message.AddSpecifier("Frame", (int32)(rnd() % 4));
}


// #pragma mark - formats


static size_t
put(uint8* buffer, size_t position, const void* data, size_t size)
{
	if (position + size <= kMaxInput)
		memcpy(buffer + position, data, size);
	return position + size;
}


static size_t
put32(uint8* buffer, size_t position, uint32 value, bool swap)
{
	if (swap)
		value = __swap_int32(value);
	return put(buffer, position, &value, sizeof(value));
}


static size_t
pad8(size_t value)
{
	return (value + 7) & ~(size_t)7;
}


/*!	Writes \a message in the Dano format, the way BeOS Dano flattened it
	(one section per field). The sizes in it are 32 bit values, also on
	64 bit systems.
*/
static size_t
flatten_dano(const BMessage& message, uint8* buffer, bool swap)
{
	size_t position = 0;
	position = put32(buffer, position,
		swap ? MESSAGE_FORMAT_DANO_SWAPPED : MESSAGE_FORMAT_DANO, false);
	size_t sizePosition = position;
	position = put32(buffer, position, 0, swap);
	position = put32(buffer, position, message.what, swap);
	position = put32(buffer, position, 0, swap);

	char* name;
	type_code type;
	int32 count;
	for (int32 i = 0; message.GetInfo(B_ANY_TYPE, i, &name, &type, &count)
			== B_OK; i++) {
		size_t nameLength = strlen(name);
		if (nameLength > 255)
			continue;
		size_t sectionStart = position;
		const void* data;
		ssize_t size;
		bool fixed = false;
		message.FindData(name, type, 0, &data, &size);
		if (count > 1) {
			fixed = true;
			for (int32 j = 1; j < count; j++) {
				const void* other;
				ssize_t otherSize;
				message.FindData(name, type, j, &other, &otherSize);
				if (otherSize != size)
					fixed = false;
			}
		}

		uint32 code = count == 1 ? 'SGDa' : fixed ? 'FADa' : 'VADa';
		position = put32(buffer, position, code, false);
		size_t sectionSizePosition = position;
		position = put32(buffer, position, 0, swap);
		position = put32(buffer, position, type, swap);
		position = put32(buffer, position,
			code == 'VADa' ? 0 : (uint32)size, swap);
		uint8 length = nameLength;
		position = put(buffer, position, &length, 1);
		position = put(buffer, position, name, nameLength + 1);
		while ((position - sectionStart - 8) % 8 != 0)
			position = put(buffer, position, "", 1);

		if (code == 'SGDa') {
			position = put(buffer, position, data, size);
		} else if (code == 'FADa') {
			position = put32(buffer, position, count, swap);
			position = put32(buffer, position, 0, swap);
			for (int32 j = 0; j < count; j++) {
				message.FindData(name, type, j, &data, &size);
				position = put(buffer, position, data, size);
			}
		} else {
			position = put32(buffer, position, count, swap);
			size_t totalPosition = position;
			position = put(buffer, position, "\0\0\0\0", sizeof(int32));
			size_t dataStart = position;
			int32 ends[64];
			for (int32 j = 0; j < count && j < 64; j++) {
				message.FindData(name, type, j, &data, &size);
				while ((position - dataStart) % 8 != 0)
					position = put(buffer, position, "", 1);
				position = put(buffer, position, data, size);
				ends[j] = position - dataStart;
			}
			int32 total = position - dataStart;
			put32(buffer, totalPosition, total, swap);
			for (int32 j = 0; j < count && j < 64; j++)
				position = put32(buffer, position, ends[j], swap);
		}
		while ((position - sectionStart) % 8 != 0)
			position = put(buffer, position, "", 1);
		if (sectionSizePosition + 4 <= kMaxInput)
			put32(buffer, sectionSizePosition, position - sectionStart, swap);
	}
	if (sizePosition + 4 <= kMaxInput)
		put32(buffer, sizePosition, position, swap);
	return position > kMaxInput ? kMaxInput : position;
}


static size_t
make_input(uint8* buffer, int* formatOut)
{
	BMessage message;
	random_message(message, 0);

	int format = rnd() % 8;
	*formatOut = format;
	size_t size = 0;
	switch (format) {
		case 0:
		case 1:
		{
			// Haiku format
			ssize_t flatSize = message.FlattenedSize();
			if (flatSize <= 0 || (size_t)flatSize > kMaxInput)
				return 0;
			if (message.Flatten((char*)buffer, flatSize) != B_OK)
				return 0;
			size = flatSize;
			break;
		}
		case 2:
		case 3:
		{
			// R5 format
			ssize_t flatSize = BPrivate::MessageAdapter::FlattenedSize(
				MESSAGE_FORMAT_R5, &message);
			if (flatSize <= 0 || (size_t)flatSize > kMaxInput)
				return 0;
			ssize_t written = flatSize;
			if (BPrivate::MessageAdapter::Flatten(MESSAGE_FORMAT_R5, &message,
					(char*)buffer, &written) != B_OK) {
				return 0;
			}
			size = flatSize;
			if (format == 3) {
				// claim it is byte swapped: the parser swaps every value
				uint32 magic = MESSAGE_FORMAT_R5_SWAPPED;
				memcpy(buffer, &magic, sizeof(magic));
			}
			break;
		}
		case 4:
		case 5:
			size = flatten_dano(message, buffer, format == 5);
			break;
		case 6:
		{
			// KMessage, as the kernel and the registrar send them
			KMessage kMessage;
			if (BPrivate::MessageAdapter::ConvertToKMessage(&message, kMessage)
					!= B_OK) {
				return 0;
			}
			size = kMessage.ContentSize();
			if (size > kMaxInput)
				return 0;
			memcpy(buffer, kMessage.Buffer(), size);
			break;
		}
		case 7:
		{
			// random bytes behind a valid magic
			static const uint32 kMagics[] = {MESSAGE_FORMAT_HAIKU,
				MESSAGE_FORMAT_R5, MESSAGE_FORMAT_R5_SWAPPED,
				MESSAGE_FORMAT_DANO, MESSAGE_FORMAT_DANO_SWAPPED,
				kKMessageMagic};
			size = 4 + rnd() % (rnd() % 8 == 0 ? 4096 : 300);
			for (size_t i = 0; i < size; i++)
				buffer[i] = rnd();
			uint32 magic = kMagics[rnd() % 6];
			memcpy(buffer, &magic, sizeof(magic));
			break;
		}
	}
	return size;
}


// #pragma mark - mutation


static void
put_interesting(uint8* buffer, size_t size)
{
	static const int32 kValues[] = {0, 1, -1, 2, 4, 7, 8, 16, 255, 256,
		0x7f, 0x80, 0xff, 0x7fff, 0x8000, 0xffff, 0x7fffffff,
		(int32)0x80000000, (int32)0xfffffff8, 0x10000000, 1 << 20};
	if (size < 4)
		return;
	size_t position = rnd() % (size - 3);
	int32 value = kValues[rnd() % (sizeof(kValues) / sizeof(kValues[0]))];
	if (rnd() & 1) {
		// relative to what is there
		int32 old;
		memcpy(&old, buffer + position, 4);
		value = old + (int32)(rnd() % 17) - 8;
	}
	if (rnd() % 4 == 0)
		value = __swap_int32(value);
	memcpy(buffer + position, &value, 4);
}


static size_t
mutate(uint8* buffer, size_t size)
{
	int rounds = 1 + rnd() % (rnd() % 4 == 0 ? 16 : 3);
	for (int r = 0; r < rounds && size > 0; r++) {
		switch (rnd() % 7) {
			case 0:
				buffer[rnd() % size] ^= 1 << (rnd() % 8);
				break;
			case 1:
			{
				static const uint8 kBytes[] = {0, 1, 0x7f, 0x80, 0xfe, 0xff};
				buffer[rnd() % size] = kBytes[rnd() % 6];
				break;
			}
			case 2:
			case 3:
				put_interesting(buffer, size);
				break;
			case 4:
				// truncate
				size = rnd() % size;
				break;
			case 5:
			{
				// append garbage
				size_t extra = rnd() % 64;
				if (size + extra > kMaxInput)
					extra = kMaxInput - size;
				for (size_t i = 0; i < extra; i++)
					buffer[size + i] = rnd();
				size += extra;
				break;
			}
			case 6:
			{
				// copy a chunk over another place
				size_t from = rnd() % size;
				size_t to = rnd() % size;
				size_t length = rnd() % 32;
				if (from + length > size)
					length = size - from;
				if (to + length > size)
					length = size - to;
				memmove(buffer + to, buffer + from, length);
				break;
			}
		}
	}
	// keep the magic most of the time, so the parsers are reached
	return size;
}


// #pragma mark - use the result


static void
use_message(const BMessage& message, int depth)
{
	volatile size_t sink = 0;
	char* name;
	type_code type;
	int32 count;

	sink += message.CountNames(B_ANY_TYPE) + message.IsEmpty()
		+ message.IsSystem() + message.IsReply() + message.WasDelivered()
		+ message.HasSpecifiers();

	for (int32 i = 0; message.GetInfo(B_ANY_TYPE, i, &name, &type, &count)
			== B_OK && i < 1000; i++) {
		sink += strlen(name) + count;
		bool fixedSize;
		type_code infoType;
		int32 infoCount;
		message.GetInfo(name, &infoType, &infoCount, &fixedSize);
		for (int32 j = 0; j < count && j < 100; j++) {
			const void* data;
			ssize_t size;
			if (message.FindData(name, type, j, &data, &size) == B_OK) {
				// touch every byte, so the guarded heap sees overruns
				for (ssize_t k = 0; k < size; k++)
					sink += ((const uint8*)data)[k];
			}
			switch (type) {
				case B_STRING_TYPE:
				{
					const char* string;
					if (message.FindString(name, j, &string) == B_OK)
						sink += strlen(string);
					BString text;
					message.FindString(name, j, &text);
					sink += text.Length();
					break;
				}
				case B_MESSAGE_TYPE:
				{
					BMessage nested;
					if (depth < 8 && message.FindMessage(name, j, &nested)
							== B_OK) {
						use_message(nested, depth + 1);
					}
					break;
				}
				case B_RECT_TYPE:
				{
					BRect rect;
					message.FindRect(name, j, &rect);
					break;
				}
				case B_POINT_TYPE:
				{
					BPoint point;
					message.FindPoint(name, j, &point);
					break;
				}
				case B_INT32_TYPE:
				{
					int32 value;
					message.FindInt32(name, j, &value);
					break;
				}
				case B_INT64_TYPE:
				{
					int64 value;
					message.FindInt64(name, j, &value);
					break;
				}
				case B_BOOL_TYPE:
				{
					bool value;
					message.FindBool(name, j, &value);
					break;
				}
				case B_DOUBLE_TYPE:
				{
					double value;
					message.FindDouble(name, j, &value);
					break;
				}
				case B_MESSENGER_TYPE:
				{
					BMessenger value;
					message.FindMessenger(name, j, &value);
					break;
				}
				case B_REF_TYPE:
				{
					entry_ref ref;
					message.FindRef(name, j, &ref);
					break;
				}
				case B_NODE_REF_TYPE:
				{
					node_ref ref;
					message.FindNodeRef(name, j, &ref);
					break;
				}
			}
		}
	}

	if (depth == 0) {
		int32 index;
		BMessage specifier;
		int32 what;
		const char* property;
		message.GetCurrentSpecifier(&index, &specifier, &what, &property);

		// copy, compare, flatten again
		BMessage copy(message);
		sink += copy.HasSameData(message);
		ssize_t size = copy.FlattenedSize();
		if (size > 0 && size < (ssize_t)(16 * 1024 * 1024)) {
			char* flat = (char*)malloc(size);
			if (flat != NULL && copy.Flatten(flat, size) == B_OK) {
				BMessage back;
				status_t status = back.Unflatten(flat, size);
				if (status != B_OK) {
					save_input("roundtrip");
					printf("ROUNDTRIP: iteration %ld, seed %s, format %d: a "
						"message that unflattened does not unflatten after "
						"Flatten(): %s\n", sIteration, sSeedText,
						sCurrentFormat, strerror(status));
				}
			}
			free(flat);
		}

		KMessage kMessage;
		BPrivate::MessageAdapter::ConvertToKMessage(&message, kMessage);

		// change it, as handlers do
		BMessage changed(message);
		if (changed.GetInfo(B_ANY_TYPE, 0, &name, &type, &count) == B_OK) {
			BString copyName(name);
			changed.AddInt32("added", 1);
			changed.RemoveData(copyName.String(), count - 1);
			changed.RemoveName(copyName.String());
		}
		changed.MakeEmpty();
	}
	(void)sink;
}


// #pragma mark - running


static void
record_input(const uint8* buffer, size_t size)
{
	uint32 size32 = size;
	memcpy(sCurrent, &size32, sizeof(size32));
	memcpy(sCurrent + sizeof(size32), buffer, size);
}


static void
print_address(const char* what, addr_t address)
{
	// image and offset, for addr2line
	char text[300];
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		addr_t text_start = (addr_t)info.text;
		if (address >= text_start && address < text_start + info.text_size) {
			int length = snprintf(text, sizeof(text), "  %s %#lx = %s + %#lx\n",
				what, (unsigned long)address, info.name,
				(unsigned long)(address - text_start));
			write(STDOUT_FILENO, text, length);
			return;
		}
	}
	int length = snprintf(text, sizeof(text), "  %s %#lx\n", what,
		(unsigned long)address);
	write(STDOUT_FILENO, text, length);
}


static void
crash_handler(int signal, siginfo_t* info, void* contextPointer)
{
	char text[200];
	int length = snprintf(text, sizeof(text), "CRASH: signal %d (address %p) "
		"at iteration %ld, seed %s; input in fuzzmsg-current-%s.bin\n",
		signal, info != NULL ? info->si_addr : NULL, sIteration, sSeedText,
		sSeedText);
	write(STDOUT_FILENO, text, length);

	ucontext_t* context = (ucontext_t*)contextPointer;
#if defined(__x86_64__)
	addr_t pc = context->uc_mcontext.rip;
	addr_t* frame = (addr_t*)context->uc_mcontext.rbp;
#elif defined(__i386__)
	addr_t pc = context->uc_mcontext.eip;
	addr_t* frame = (addr_t*)context->uc_mcontext.ebp;
#else
	addr_t pc = 0;
	addr_t* frame = NULL;
#endif
	print_address("pc", pc);
	// frame pointer chain; good enough where the code keeps frame pointers
	for (int i = 0; i < 24 && frame != NULL
			&& ((addr_t)frame & (sizeof(addr_t) - 1)) == 0; i++) {
		area_info areaInfo;
		if (get_area_info(area_for(frame), &areaInfo) != B_OK)
			break;
		addr_t* next = (addr_t*)frame[0];
		print_address("ret", frame[1]);
		if (next <= frame)
			break;
		frame = next;
	}
	_exit(2);
}


static void
install_crash_handler()
{
	struct sigaction action;
	memset(&action, 0, sizeof(action));
	action.sa_sigaction = crash_handler;
	action.sa_flags = SA_SIGINFO;
	sigaction(SIGSEGV, &action, NULL);
	sigaction(SIGBUS, &action, NULL);
	sigaction(SIGILL, &action, NULL);
	sigaction(SIGFPE, &action, NULL);
	sigaction(SIGABRT, &action, NULL);
}


static status_t
watchdog(void*)
{
	long last = -1;
	while (true) {
		snooze(10000000);
		if (sProgress == last) {
			printf("HANG: no progress for 10 s at iteration %ld, seed %s; "
				"input in fuzzmsg-current-%s.bin\n", sIteration, sSeedText,
				sSeedText);
			fflush(stdout);
			_exit(3);
		}
		last = sProgress;
	}
	return B_OK;
}


static void
parse_one(const uint8* input, size_t size)
{
	// exactly as large as the input, so the guarded heap catches overreads
	uint8* copy = (uint8*)malloc(size > 0 ? size : 1);
	memcpy(copy, input, size);
	sBlocking = true;
	{
		BMessage message;
		if (size >= 4 && message.Unflatten(copy, size) == B_OK) {
			sParsedOK[sCurrentFormat]++;
			use_message(message, 0);
		}
	}
	sBlocking = false;
	free(copy);
}


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	install_crash_handler();
	if (!sends_are_blocked()) {
		if (getenv("FUZZMSG_THROWAWAY_SYSTEM") == NULL) {
			printf("self test FAILED: messages could reach other teams, not "
				"running\n");
			return 1;
		}
		// Only on a system that is rolled back afterwards (VM snapshot):
		// the gcc2 runtime loader does not let the executable replace
		// libroot functions for libbe.
		printf("WARNING: sends are NOT blocked (FUZZMSG_THROWAWAY_SYSTEM)\n");
	}

	if (argc == 4 && strcmp(argv[1], "-w") == 0) {
		// write the first unmutated input of a format, for checking the
		// generator: fuzzmsg -w <format> <file>
		int wanted = atoi(argv[2]);
		static uint8 input[kMaxInput];
		sState = 1;
		for (int i = 0; i < 100000; i++) {
			int format;
			size_t size = make_input(input, &format);
			if (format != wanted || size == 0)
				continue;
			FILE* file = fopen(argv[3], "wb");
			uint32 size32 = size;
			fwrite(&size32, sizeof(size32), 1, file);
			fwrite(input, 1, size, file);
			fclose(file);
			BMessage message;
			sBlocking = true;
			status_t status = message.Unflatten(input, size);
			sBlocking = false;
			printf("format %d: %zu bytes written, unflatten: %s\n", format,
				size, strerror(status));
			return 0;
		}
		return 1;
	}

	if (argc == 3 && strcmp(argv[1], "-r") == 0) {
		FILE* file = fopen(argv[2], "rb");
		if (file == NULL) {
			perror(argv[2]);
			return 1;
		}
		uint32 size;
		static uint8 input[kMaxInput];
		if (fread(&size, sizeof(size), 1, file) != 1 || size > kMaxInput
			|| fread(input, 1, size, file) != size) {
			fprintf(stderr, "bad input file\n");
			return 1;
		}
		fclose(file);
		printf("replaying %u bytes\n", size);
		parse_one(input, size);
		printf("replay: no crash\n");
		return 0;
	}

	long iterations = argc > 1 ? atol(argv[1]) : 100000;
	sSeedText = argc > 2 ? argv[2] : "1";
	sState = strtoul(sSeedText, NULL, 10);
	if (sState == 0)
		sState = 1;

	char path[64];
	snprintf(path, sizeof(path), "fuzzmsg-current-%s.bin", sSeedText);
	int fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0 || ftruncate(fd, kMaxInput + 4) != 0) {
		perror(path);
		return 1;
	}
	sCurrent = (uint8*)mmap(NULL, kMaxInput + 4, PROT_READ | PROT_WRITE,
		MAP_SHARED, fd, 0);
	if (sCurrent == MAP_FAILED) {
		perror("mmap");
		return 1;
	}

	resume_thread(spawn_thread(watchdog, "watchdog", B_NORMAL_PRIORITY,
		NULL));

	// show which libbe is under test
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		if (strstr(info.name, "libbe.so") != NULL)
			printf("libbe: %s\n", info.name);
	}

	uint8* buffer = (uint8*)malloc(kMaxInput);
	long parsed = 0;
	long formats[8] = {};
	bigtime_t start = system_time();
	for (sIteration = 0; sIteration < iterations; sIteration++) {
		int format;
		size_t size = make_input(buffer, &format);
		if (size == 0)
			continue;
		formats[format]++;
		sCurrentFormat = format;
		bool mutated = format == 7 || rnd() % 8 != 0;
		if (mutated && (format != 7 || rnd() % 2 == 0))
			size = mutate(buffer, size);
		record_input(buffer, size);
		long okBefore = sParsedOK[format];
		parse_one(buffer, size);
		if (!mutated) {
			// a valid message in this format: it must come back
			sUnmutated[format]++;
			if (sParsedOK[format] != okBefore)
				sUnmutatedOK[format]++;
			else if (sUnmutated[format] - sUnmutatedOK[format] <= 3) {
				save_input("valid-rejected");
				printf("VALID-REJECTED: iteration %ld, seed %s, format %d\n",
					sIteration, sSeedText, format);
			}
		}
		parsed++;
		sProgress = sIteration;
		if (sIteration % 50000 == 0) {
			printf("  %ld\n", sIteration);
			fflush(stdout);
		}
	}
	printf("fuzzmsg: %ld iterations (%ld inputs: haiku %ld, r5 %ld, "
		"r5-swapped %ld, dano %ld, dano-swapped %ld, kmessage %ld, random %ld) "
		"seed %s, %.1f s, no crash\n", iterations, parsed,
		formats[0] + formats[1], formats[2], formats[3], formats[4],
		formats[5], formats[6], formats[7], sSeedText,
		(system_time() - start) / 1000000.0);
	printf("  sends blocked: %ld, allocations over 64 MB refused: %ld\n",
		(long)sBlockedSends, (long)sRefusedAllocations);
	static const char* kFormatNames[] = {"haiku", "haiku", "r5",
		"r5-swapped", "dano", "dano-swapped", "kmessage", "random"};
	for (int i = 0; i < 8; i++) {
		printf("  format %d %-12s: %ld inputs, %ld parsed; unmutated %ld, "
			"%ld parsed\n", i, kFormatNames[i], formats[i], sParsedOK[i],
			sUnmutated[i], sUnmutatedOK[i]);
	}
	return 0;
}
