// idxfix [--rebuild] <directory on the BFS volume>
// Runs BFS's check. With --rebuild, only BFS_FIX_BPLUSTREES is set: damaged
// B+trees are repaired and damaged indices rebuilt; the block bitmap, names and
// directory entries are not touched, unlike with checkfs.
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <SupportDefs.h>
#include <StorageDefs.h>
#include "bfs_control.h"

int main(int argc, char** argv)
{
	bool rebuild = argc == 3 && !strcmp(argv[1], "--rebuild");
	if (argc != 2 && !rebuild) { fprintf(stderr, "usage: idxfix [--rebuild] <directory>\n"); return 1; }
	int fd = open(argv[argc - 1], O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }
	// two rounds: look first; rebuild only if nothing but indices is damaged
	for (int round = 0; round < (rebuild ? 2 : 1); round++) {
		check_control r; memset(&r, 0, sizeof(r)); r.magic = BFS_IOCTL_CHECK_MAGIC; r.flags = round == 0 ? 0 : BFS_FIX_BPLUSTREES;
		if (ioctl(fd, BFS_IOCTL_START_CHECKING, &r, sizeof(r)) != 0) { perror("start checking"); return 1; }
		unsigned long long nodes = 0, rebuilt = 0; int indices = 0, other = 0;
		while (ioctl(fd, BFS_IOCTL_CHECK_NEXT_NODE, &r, sizeof(r)) == 0) {
			if (r.pass == BFS_CHECK_PASS_INDEX) { rebuilt++; continue; }
			nodes++;
			if (r.errors == 0) continue;
			bool index = r.errors == BFS_INVALID_BPLUSTREE && (r.mode & S_INDEX_DIR) != 0;
			if (index) indices++; else other++;
			printf("%s \"%s\" (inode %lld): errors 0x%x\n", index ? "index" : "OTHER DAMAGE", r.name, (long long)r.inode, (unsigned)r.errors);
		}
		int checkErrno = errno;
		if (ioctl(fd, BFS_IOCTL_STOP_CHECKING, &r, sizeof(r)) != 0) { perror("stop checking"); return 1; }
		printf("%s: %llu nodes, damaged indices %d, other damage %d, blocks missing %llu, set twice %llu, could be freed %llu; nodes put in indices %llu; end: %s, status %s\n",
			round == 0 ? "look" : "rebuild", nodes, indices, other, (unsigned long long)r.stats.missing, (unsigned long long)r.stats.already_set,
			(unsigned long long)r.stats.freed, rebuilt, strerror(checkErrno), strerror(r.status));
		if (round == 0 && rebuild && (other != 0 || r.stats.missing != 0 || r.stats.already_set != 0 || checkErrno != B_ENTRY_NOT_FOUND)) { printf("more than indices is damaged, or the check did not finish: nothing changed\n"); return 2; }
		if (round == 0 && rebuild && indices == 0) { printf("no damaged index: nothing changed\n"); return 0; }
	}
	close(fd); return 0;
}
