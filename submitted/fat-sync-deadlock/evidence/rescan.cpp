// rescan.cpp <raw device> [make|remove]: print the disk's block size, size and
// partitions. "make": write an Intel partition map with one 8 GiB FAT32 (LBA)
// partition at 1 MiB through the disk device API, so that the kernel knows the
// partition at once. "remove": uninitialize the disk again (no partition map).
#include <DiskDevice.h>
#include <DiskDeviceRoster.h>
#include <DiskDeviceTypes.h>
#include <Partition.h>
#include <Path.h>
#include <stdio.h>
#include <string.h>

static void
list(BDiskDevice& device)
{
	printf("block size %u, size %lld, system %s\n", (unsigned)device.BlockSize(),
		(long long)device.Size(),
		device.ContentType() != NULL ? device.ContentType() : "-");
	for (int32 i = 0; i < device.CountChildren(); i++) {
		BPartition* child = device.ChildAt(i);
		BPath path;
		child->GetPath(&path);
		printf("partition %d: offset %lld size %lld type %s path %s\n", (int)i,
			(long long)child->Offset(), (long long)child->Size(),
			child->Type() != NULL ? child->Type() : "-", path.Path());
	}
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s <raw device> [make|remove]\n", argv[0]);
		return 1;
	}
	BDiskDeviceRoster roster;
	BDiskDevice device;
	status_t status = roster.GetDeviceForPath(argv[1], &device);
	if (status != B_OK) {
		fprintf(stderr, "GetDeviceForPath: %s\n", strerror(status));
		return 1;
	}
	if (argc == 2) {
		list(device);
		return 0;
	}
	status = device.PrepareModifications();
	if (status != B_OK) {
		fprintf(stderr, "PrepareModifications: %s\n", strerror(status));
		return 1;
	}
	if (strcmp(argv[2], "make") == 0) {
		if (device.ContentType() == NULL
			|| strcmp(device.ContentType(), kPartitionTypeIntel) != 0) {
			// The map must exist in the kernel before a child can be created
			// in it: commit the initialization on its own first.
			status = device.Initialize(kPartitionTypeIntel, NULL, NULL);
			if (status == B_OK)
				status = device.CommitModifications();
			printf("initialize: %s\n", strerror(status));
			if (status != B_OK) {
				device.CancelModifications();
				return 1;
			}
			device.Update();
			status = device.PrepareModifications();
			if (status != B_OK) {
				fprintf(stderr, "PrepareModifications: %s\n", strerror(status));
				return 1;
			}
		}
		BPartition* child = NULL;
		status = device.CreateChild(1048576, 8589934592LL,
			"FAT 32-bit, LBA-mapped", "", "", &child);
		if (status != B_OK)
			fprintf(stderr, "CreateChild: %s\n", strerror(status));
	} else
		status = device.Uninitialize();
	if (status != B_OK) {
		device.CancelModifications();
		return 1;
	}
	status = device.CommitModifications();
	printf("commit: %s\n", strerror(status));
	device.Update();
	list(device);
	return status == B_OK ? 0 : 1;
}
