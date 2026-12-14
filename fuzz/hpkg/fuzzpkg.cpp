/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 *
 * fuzzpkg: fuzz the readers of package files (.hpkg) and repository files
 * (.hpkr) in libpackage. packagefs uses the same reader code in the kernel
 * when it mounts a package, and pkgman reads repository files downloaded
 * from the network.
 *
 * Seeds are real package and repository files given on the command line
 * (packages made with "package create -0" have an uncompressed heap, so a
 * changed byte changes the TOC or the attributes themselves). Each input is
 * a seed with bytes changed: anywhere, in the header fields, or in the
 * TOC and attributes at the end of the heap; the header's total size is
 * usually set to the input's size again, so the input gets past the first
 * check. A package input is read with BPackageReader from memory: all
 * entries, their attributes and the data of each (through the heap reader),
 * once with the high level and once with the low level content handler,
 * and with BPackageInfo::ReadFromPackageFile(). A repository input is read
 * with BRepositoryReader.
 *
 * Each input is written to fuzzpkg-current-<seed>.bin (a shared mapping:
 * uint32 size, then the input) before it is read. A watchdog thread stops a
 * run that makes no progress for 10 s ("HANG").
 *
 * Usage: fuzzpkg <iterations> <seed> <file>...   fuzz
 *        fuzzpkg -r <input>                       replay one input
 */

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#include <string>
#include <vector>

#include <ByteOrder.h>
#include <DataIO.h>
#include <OS.h>
#include <image.h>

#include <package/PackageInfo.h>
#include <package/hpkg/DataReader.h>
#include <package/hpkg/HPKGDefs.h>
#include <package/hpkg/NoErrorOutput.h>
#include <package/hpkg/PackageContentHandler.h>
#include <package/hpkg/PackageData.h>
#include <package/hpkg/PackageDataReader.h>
#include <package/hpkg/PackageEntry.h>
#include <package/hpkg/PackageEntryAttribute.h>
#include <package/hpkg/PackageAttributeValue.h>
#include <package/hpkg/PackageInfoAttributeValue.h>
#include <package/hpkg/PackageReader.h>
#include <package/hpkg/RepositoryContentHandler.h>
#include <package/hpkg/RepositoryReader.h>


using namespace BPackageKit;
using namespace BPackageKit::BHPKG;


static const size_t kMaxInput = 8 * 1024 * 1024;
static const size_t kMaxDataRead = 4 * 1024 * 1024;
	// at most this much data is read from one entry or attribute

static uint32 sState;
static long sIteration;
static volatile long sProgress;
static uint8* sCurrent;
static const char* sSeedText = "1";
static thread_id sMainThread;
static char sTempPath[64];
static long sParsed;
static long sEntries;
static long sDataBytes;


static uint32
rnd()
{
	// xorshift32, so runs are repeatable from the seed
	sState ^= sState << 13;
	sState ^= sState >> 17;
	sState ^= sState << 5;
	return sState;
}


// #pragma mark - reading


class DiscardOutput : public BDataIO {
public:
	virtual ssize_t Write(const void* buffer, size_t size)
	{
		sProgress++;
		sDataBytes += size;
		return size;
	}
};


static void
read_data(BAbstractBufferedDataReader* heapReader, BPackageData& data)
{
	if (heapReader == NULL)
		return;
	BPackageDataReaderFactory factory;
	BAbstractBufferedDataReader* reader;
	if (factory.CreatePackageDataReader(heapReader, data, reader) != B_OK)
		return;
	uint64 size = data.Size();
	if (size > kMaxDataRead)
		size = kMaxDataRead;
	static char buffer[65536];
	for (uint64 offset = 0; offset < size; offset += sizeof(buffer)) {
		sProgress++;
		size_t toRead = size - offset < sizeof(buffer)
			? size - offset : sizeof(buffer);
		if (reader->ReadData(offset, buffer, toRead) != B_OK)
			break;
	}
	// and once through ReadDataToOutput()
	DiscardOutput output;
	reader->ReadDataToOutput(0, size, &output);
	delete reader;
}


class ContentHandler : public BPackageContentHandler {
public:
	ContentHandler(BPackageReader& reader)
		:
		fReader(reader)
	{
	}

	virtual status_t HandleEntry(BPackageEntry* entry)
	{
		sProgress++;
		sEntries++;
		touch(entry->Name());
		touch(entry->SymlinkPath());
		read_data(fReader.HeapReader(), entry->Data());
		return B_OK;
	}

	virtual status_t HandleEntryAttribute(BPackageEntry* entry,
		BPackageEntryAttribute* attribute)
	{
		sProgress++;
		touch(attribute->Name());
		read_data(fReader.HeapReader(), attribute->Data());
		return B_OK;
	}

	virtual status_t HandleEntryDone(BPackageEntry* entry)
	{
		return B_OK;
	}

	virtual status_t HandlePackageAttribute(
		const BPackageInfoAttributeValue& value)
	{
		sProgress++;
		// the strings the attribute types carry
		switch (value.attributeID) {
			case B_PACKAGE_INFO_NAME:
			case B_PACKAGE_INFO_SUMMARY:
			case B_PACKAGE_INFO_DESCRIPTION:
			case B_PACKAGE_INFO_VENDOR:
			case B_PACKAGE_INFO_PACKAGER:
			case B_PACKAGE_INFO_BASE_PACKAGE:
			case B_PACKAGE_INFO_COPYRIGHTS:
			case B_PACKAGE_INFO_LICENSES:
			case B_PACKAGE_INFO_URLS:
			case B_PACKAGE_INFO_SOURCE_URLS:
			case B_PACKAGE_INFO_INSTALL_PATH:
			case B_PACKAGE_INFO_POST_INSTALL_SCRIPTS:
			case B_PACKAGE_INFO_PRE_UNINSTALL_SCRIPTS:
			case B_PACKAGE_INFO_REPLACES:
			case B_PACKAGE_INFO_CHECKSUM:
				touch(value.string);
				break;
			case B_PACKAGE_INFO_VERSION:
				touch(value.version.major);
				touch(value.version.minor);
				touch(value.version.micro);
				touch(value.version.preRelease);
				break;
			case B_PACKAGE_INFO_PROVIDES:
				touch(value.resolvable.name);
				touch(value.resolvable.version.major);
				touch(value.resolvable.compatibleVersion.major);
				break;
			case B_PACKAGE_INFO_REQUIRES:
			case B_PACKAGE_INFO_SUPPLEMENTS:
			case B_PACKAGE_INFO_CONFLICTS:
			case B_PACKAGE_INFO_FRESHENS:
				touch(value.resolvableExpression.name);
				touch(value.resolvableExpression.version.major);
				break;
			case B_PACKAGE_INFO_GLOBAL_WRITABLE_FILES:
				touch(value.globalWritableFileInfo.path);
				break;
			case B_PACKAGE_INFO_USER_SETTINGS_FILES:
				touch(value.userSettingsFileInfo.path);
				touch(value.userSettingsFileInfo.templatePath);
				break;
			case B_PACKAGE_INFO_USERS:
				touch(value.user.name);
				touch(value.user.realName);
				touch(value.user.home);
				touch(value.user.shell);
				for (size_t i = 0; i < value.user.groupCount; i++)
					touch(value.user.groups[i]);
				break;
			case B_PACKAGE_INFO_GROUPS:
				touch(value.string);
				break;
			default:
				break;
		}
		return B_OK;
	}

	virtual void HandleErrorOccurred()
	{
	}

	static void touch(const char* string)
	{
		if (string != NULL)
			sDataBytes += strlen(string) > 0 ? 1 : 0;
	}

private:
	BPackageReader& fReader;
};


class LowLevelHandler : public BLowLevelPackageContentHandler {
public:
	virtual status_t HandleSectionStart(BHPKGPackageSectionID sectionID,
		bool& _handleSection)
	{
		_handleSection = true;
		return B_OK;
	}

	virtual status_t HandleSectionEnd(BHPKGPackageSectionID sectionID)
	{
		return B_OK;
	}

	virtual status_t HandleAttribute(BHPKGAttributeID attributeID,
		const BPackageAttributeValue& value, void* parentToken,
		void*& _token)
	{
		sProgress++;
		AttributeNameForID(attributeID);
		if (value.type == B_HPKG_ATTRIBUTE_TYPE_STRING
			&& value.string != NULL) {
			sDataBytes += strlen(value.string) > 0 ? 1 : 0;
		}
		_token = (void*)(addr_t)(fDepth + 1);
		return B_OK;
	}

	virtual status_t HandleAttributeDone(BHPKGAttributeID attributeID,
		const BPackageAttributeValue& value, void* parentToken, void* token)
	{
		return B_OK;
	}

	virtual void HandleErrorOccurred()
	{
	}

private:
	int fDepth = 0;
};


class RepositoryHandler : public BRepositoryContentHandler {
public:
	virtual status_t HandleRepositoryInfo(const BRepositoryInfo& info)
	{
		sProgress++;
		return B_OK;
	}

	virtual status_t HandlePackage(const char* packageName)
	{
		sProgress++;
		sEntries++;
		ContentHandler::touch(packageName);
		return B_OK;
	}

	virtual status_t HandlePackageAttribute(
		const BPackageInfoAttributeValue& value)
	{
		sProgress++;
		if (value.attributeID == B_PACKAGE_INFO_NAME
			|| value.attributeID == B_PACKAGE_INFO_SUMMARY) {
			ContentHandler::touch(value.string);
		}
		return B_OK;
	}

	virtual status_t HandlePackageDone(const char* packageName)
	{
		return B_OK;
	}

	virtual void HandleErrorOccurred()
	{
	}
};


static bool
write_temp(const uint8* input, size_t size)
{
	int fd = open(sTempPath, O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0)
		return false;
	bool ok = write(fd, input, size) == (ssize_t)size;
	close(fd);
	return ok;
}


static void
read_one(const uint8* input, size_t size)
{
	if (size < 4)
		return;
	BNoErrorOutput errorOutput;
	if (memcmp(input, "hpkr", 4) == 0) {
		// BRepositoryReader only reads files
		if (!write_temp(input, size))
			return;
		BRepositoryReader reader(&errorOutput);
		if (reader.Init(sTempPath) == B_OK) {
			sParsed++;
			RepositoryHandler handler;
			reader.ParseContent(&handler);
		}
		return;
	}

	{
		BMemoryIO io(input, size);
		BPackageReader reader(&errorOutput);
		if (reader.Init(&io, false, 0) == B_OK) {
			sParsed++;
			ContentHandler handler(reader);
			reader.ParseContent(&handler);
		}
	}
	{
		BMemoryIO io(input, size);
		BPackageReader reader(&errorOutput);
		if (reader.Init(&io, false, 0) == B_OK) {
			LowLevelHandler handler;
			reader.ParseContent(&handler);
		}
	}
	if (write_temp(input, size)) {
		BPackageInfo info;
		if (info.ReadFromPackageFile(sTempPath) == B_OK)
			info.InitCheck();
	}
}


// #pragma mark - mutation


struct Seed {
	std::string name;
	std::vector<uint8> data;
};

static std::vector<Seed> sSeeds;


static uint64
interesting(int bytes)
{
	static const uint64 kValues[] = {
		0, 1, 2, 3, 4, 7, 8, 15, 16, 31, 32, 63, 64, 127, 128, 255, 256,
		0x7fff, 0x8000, 0xffff, 0x10000, 0x7fffffff, 0x80000000,
		0xfffffffe, 0xffffffff, 0x100000000ULL, 0x7fffffffffffffffULL,
		0x8000000000000000ULL, 0xffffffffffffffffULL
	};
	uint64 value = kValues[rnd() % (sizeof(kValues) / sizeof(kValues[0]))];
	if (rnd() % 4 == 0)
		value += (int32)(rnd() % 33) - 16;
	if (bytes < 8)
		value &= (1ULL << (bytes * 8)) - 1;
	return value;
}


static void
put_be(std::vector<uint8>& data, size_t offset, int bytes, uint64 value)
{
	for (int i = bytes - 1; i >= 0 && offset + i < data.size(); i--) {
		data[offset + i] = value & 0xff;
		value >>= 8;
	}
}


static uint64
get_be(const std::vector<uint8>& data, size_t offset, int bytes)
{
	uint64 value = 0;
	for (int i = 0; i < bytes && offset + i < data.size(); i++)
		value = (value << 8) | data[offset + i];
	return value;
}


// header field offsets and sizes
struct Field {
	uint8 offset;
	uint8 size;
};

static const Field kPackageFields[] = {
	{4, 2}, {6, 2}, {8, 8}, {16, 2}, {18, 2}, {20, 4}, {24, 8}, {32, 8},
	{40, 4}, {44, 4}, {48, 4}, {52, 4}, {56, 8}, {64, 8}, {72, 8}
};
static const Field kRepositoryFields[] = {
	{4, 2}, {6, 2}, {8, 8}, {16, 2}, {18, 2}, {20, 4}, {24, 8}, {32, 8},
	{40, 4}, {44, 4}, {48, 8}, {56, 8}, {64, 8}
};


static void
mutate(const Seed& seed, std::vector<uint8>& data)
{
	data = seed.data;
	bool repository = data.size() >= 4 && memcmp(&data[0], "hpkr", 4) == 0;
	size_t headerSize = repository ? 72 : 80;
	if (data.size() < headerSize)
		return;

	// the TOC and the attributes (or the packages) are the end of the heap
	uint64 tailLength = repository
		? get_be(data, 40, 4) + get_be(data, 48, 8)
		: get_be(data, 40, 4) + get_be(data, 56, 8);
	if (tailLength > data.size() - headerSize)
		tailLength = data.size() - headerSize;
	size_t tailStart = data.size() - tailLength;
	if (tailLength == 0) {
		tailStart = headerSize;
		tailLength = data.size() - headerSize;
	}

	int count = 1 + rnd() % (1 << (rnd() % 4));
	bool headerChanged = false;
	for (int i = 0; i < count; i++) {
		uint32 where = rnd() % 8;
		size_t offset;
		if (where == 0) {
			// a header field
			const Field* fields = repository ? kRepositoryFields
				: kPackageFields;
			size_t fieldCount = repository
				? sizeof(kRepositoryFields) / sizeof(Field)
				: sizeof(kPackageFields) / sizeof(Field);
			const Field& field = fields[rnd() % fieldCount];
			uint64 value = get_be(data, field.offset, field.size);
			switch (rnd() % 3) {
				case 0:
					value = interesting(field.size);
					break;
				case 1:
					value += (int32)(rnd() % 17) - 8;
					break;
				default:
					value ^= 1ULL << (rnd() % (field.size * 8));
					break;
			}
			put_be(data, field.offset, field.size, value);
			headerChanged = true;
			continue;
		} else if (where <= 5) {
			offset = tailStart + rnd() % tailLength;
		} else {
			offset = rnd() % data.size();
		}

		switch (rnd() % 6) {
			case 0:
				data[offset] ^= 1 << (rnd() % 8);
				break;
			case 1:
				data[offset] = rnd();
				break;
			case 2:
			{
				// a value of 1, 2, 4 or 8 bytes, big endian (the TOC
				// uses unsigned LEB128 too, so single bytes count most)
				int bytes = 1 << (rnd() % 4);
				put_be(data, offset, bytes, interesting(bytes));
				break;
			}
			case 3:
				// a byte with the high bit (LEB128 continuation)
				data[offset] |= 0x80;
				break;
			case 4:
			{
				// remove a few bytes
				size_t length = 1 + rnd() % 8;
				if (offset + length < data.size() && data.size() > length
						+ headerSize) {
					data.erase(data.begin() + offset,
						data.begin() + offset + length);
				}
				break;
			}
			default:
			{
				// insert a few bytes
				size_t length = 1 + rnd() % 8;
				if (data.size() + length <= kMaxInput) {
					data.insert(data.begin() + offset, length,
						(uint8)rnd());
				}
				break;
			}
		}
	}

	// usually the total size still matches, so the input gets past the
	// first check
	if (!headerChanged || rnd() % 4 != 0)
		put_be(data, 8, 8, data.size());
}


static bool
load_seed(const char* path)
{
	FILE* file = fopen(path, "rb");
	if (file == NULL)
		return false;
	Seed seed;
	seed.name = path;
	uint8 buffer[65536];
	size_t read;
	while ((read = fread(buffer, 1, sizeof(buffer), file)) > 0) {
		seed.data.insert(seed.data.end(), buffer, buffer + read);
		if (seed.data.size() > kMaxInput)
			break;
	}
	fclose(file);
	if (seed.data.size() < 80 || seed.data.size() > kMaxInput)
		return false;
	sSeeds.push_back(seed);
	return true;
}


// #pragma mark - crashes and hangs


static void
print_address(const char* what, addr_t address)
{
	char text[300];
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		addr_t start = (addr_t)info.text;
		if (address >= start && address < start + info.text_size) {
			int length = snprintf(text, sizeof(text), "  %s %#lx = %s + %#lx\n",
				what, (unsigned long)address, info.name,
				(unsigned long)(address - start));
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
		"at iteration %ld, seed %s; input in fuzzpkg-current-%s.bin\n",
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
	// an alternate stack, so stack overflows report too
	static char stack[65536];
	stack_t alternate;
	alternate.ss_sp = stack;
	alternate.ss_size = sizeof(stack);
	alternate.ss_flags = 0;
	sigaltstack(&alternate, NULL);

	struct sigaction action;
	memset(&action, 0, sizeof(action));
	action.sa_sigaction = crash_handler;
	action.sa_flags = SA_SIGINFO | SA_ONSTACK;
	sigaction(SIGSEGV, &action, NULL);
	sigaction(SIGBUS, &action, NULL);
	sigaction(SIGILL, &action, NULL);
	sigaction(SIGFPE, &action, NULL);
	sigaction(SIGABRT, &action, NULL);
	sigaction(SIGUSR1, &action, NULL);
		// from the watchdog: where the main thread hangs
}


static status_t
watchdog(void*)
{
	long last = -1;
	while (true) {
		snooze(10000000);
		if (sProgress == last) {
			printf("HANG: no progress for 10 s at iteration %ld, seed %s; "
				"input in fuzzpkg-current-%s.bin\n", sIteration, sSeedText,
				sSeedText);
			fflush(stdout);
			send_signal(sMainThread, SIGUSR1);
			snooze(2000000);
			_exit(3);
		}
		last = sProgress;
	}
	return B_OK;
}


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	install_crash_handler();
	sMainThread = find_thread(NULL);

	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		if (strstr(info.name, "libpackage") != NULL)
			printf("libpackage: %s\n", info.name);
	}

	if (argc == 3 && strcmp(argv[1], "-r") == 0) {
		snprintf(sTempPath, sizeof(sTempPath), "/tmp/fuzzpkg-replay-%ld",
			(long)getpid());
		FILE* file = fopen(argv[2], "rb");
		if (file == NULL)
			return 1;
		std::vector<uint8> buffer(kMaxInput + 4);
		size_t size = fread(&buffer[0], 1, buffer.size(), file);
		fclose(file);
		uint32 size32 = 0;
		if (size >= 4)
			memcpy(&size32, &buffer[0], 4);
		if (size < 4 || size32 > size - 4)
			size32 = size >= 4 ? size - 4 : 0;
		printf("replaying %u bytes\n", (unsigned)size32);
		read_one(&buffer[4], size32);
		unlink(sTempPath);
		printf("replay: no crash (%ld parsed, %ld entries)\n", sParsed,
			sEntries);
		return 0;
	}

	if (argc < 4) {
		fprintf(stderr, "usage: %s <iterations> <seed> <file>... | "
			"-r <input>\n", argv[0]);
		return 1;
	}
	for (int i = 3; i < argc; i++) {
		if (!load_seed(argv[i]))
			fprintf(stderr, "skipping %s\n", argv[i]);
	}
	if (sSeeds.empty())
		return 1;

	long iterations = atol(argv[1]);
	sSeedText = argv[2];
	sState = strtoul(argv[2], NULL, 0) * 2654435761u + 1;
	snprintf(sTempPath, sizeof(sTempPath), "/tmp/fuzzpkg-%s", sSeedText);

	char path[64];
	snprintf(path, sizeof(path), "fuzzpkg-current-%s.bin", sSeedText);
	FILE* file = fopen(path, "w+b");
	if (file == NULL || ftruncate(fileno(file), kMaxInput + 4) != 0)
		return 1;
	sCurrent = (uint8*)mmap(NULL, kMaxInput + 4, PROT_READ | PROT_WRITE,
		MAP_SHARED, fileno(file), 0);
	if (sCurrent == MAP_FAILED)
		return 1;

	if (getenv("FUZZPKG_NO_WATCHDOG") == NULL) {
		resume_thread(spawn_thread(watchdog, "watchdog", B_LOW_PRIORITY,
			NULL));
	}

	bigtime_t start = system_time();
	std::vector<uint8> data;
	for (sIteration = 0; sIteration < iterations; sIteration++) {
		sProgress++;
		const Seed& seed = sSeeds[rnd() % sSeeds.size()];
		if (rnd() % 32 == 0)
			data = seed.data;
		else
			mutate(seed, data);
		uint32 size32 = data.size();
		memcpy(sCurrent, &size32, 4);
		memcpy(sCurrent + 4, &data[0], data.size());
		read_one(sCurrent + 4, data.size());
	}
	unlink(sTempPath);
	printf("fuzzpkg: %ld iterations, seed %s, %zu seeds, %.1f s, %ld parsed, "
		"%ld entries, no crash\n", iterations, sSeedText, sSeeds.size(),
		(system_time() - start) / 1000000.0, sParsed, sEntries);
	return 0;
}
