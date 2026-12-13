// Harness for the RDRAND/RDSEED helpers of src/system/kernel/util/Random.cpp.
// Usage: rdtest <mode>; modes: real, nofeat, zen5zero, zen5some, allones
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define IA32_FEATURE_EXT_RDRND 1
#define IA32_FEATURE_RDSEED 2
#define FEATURE_EXT 0
#define FEATURE_7_EBX 0
#define dprintf printf

static const char* sMode = "real";
static uint32 sFakeState = 12345;
static int sCalls = 0;

static bool
x86_check_feature(int feature, int)
{
	if (strcmp(sMode, "nofeat") == 0)
		return false;
	return true;
}

static bool real_rdrand32(uint32& value);
static bool real_rdseed32(uint32& value);

static uint32
fake_value()
{
	sFakeState = sFakeState * 1103515245 + 12345;
	return sFakeState ^ (sFakeState >> 16);
}

static bool
rdrand32(uint32& value)
{
	if (strcmp(sMode, "real") == 0)
		return real_rdrand32(value);
	value = strcmp(sMode, "allones") == 0 ? 0xffffffff : fake_value();
	return true;
}

static int sSeedZeros = 0;

static bool
rdseed32(uint32& value)
{
	if (strcmp(sMode, "real") == 0)
		return real_rdseed32(value);
	sCalls++;
	if (strcmp(sMode, "zen5zero") == 0
		|| (strcmp(sMode, "zen5some") == 0 && sCalls % 3 == 0)) {
		value = 0;
		sSeedZeros++;
		return true;
	}
	value = strcmp(sMode, "allones") == 0 ? 0xffffffff : fake_value();
	return true;
}

#include "hwblock.inc"

int
main(int argc, char** argv)
{
	if (argc > 1)
		sMode = argv[1];
	printf("mode %s: works %d, state %#lx\n", sMode,
		(int)hardware_random_works(), (unsigned long)hardware_random_state());

	int n = 1000000, ok = 0, zeros = 0, ones = 0;
	for (int i = 0; i < n; i++) {
		uint32 value;
		if (!hardware_random32(value, true))
			continue;
		ok++;
		if (value == 0)
			zeros++;
		if (value == 0xffffffff)
			ones++;
	}
	printf("seed reads: %d of %d ok, %d zero, %d all-ones, %d zero RDSEED "
		"results dropped or seen\n", ok, n, zeros, ones, sSeedZeros);
	return 0;
}
