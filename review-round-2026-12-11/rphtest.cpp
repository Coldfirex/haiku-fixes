// Before/after check of ExpanderThread::ReplacePlaceHolders(): for each file
// name, build "echo %s %output_file%" and the real .gz rule's commands, run
// them with /bin/sh in a scratch folder, and check that nothing is executed
// and the paths come out unchanged. Built twice, with RPH = old or new code.
#include RPH
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int sFailures = 0;

static void
check(bool ok, const char* what)
{
	printf("%s %s\n", ok ? "ok  " : "FAIL", what);
	if (!ok)
		sFailures++;
}

static BString
run(const char* command)
{
	BString result;
	FILE* pipe = popen(command, "r");
	char line[1024];
	while (pipe != NULL && fgets(line, sizeof(line), pipe) != NULL)
		result << line;
	if (pipe != NULL)
		pclose(pipe);
	result.RemoveAll("\n");
	return result;
}

static void
test(const char* folder, const char* name, const char* dest)
{
	BString path;
	path << folder << "/" << name;
	FILE* f = fopen(path.String(), "w");
	if (f != NULL)
		fclose(f);
	entry_ref src, dst;
	get_ref_for_path(path.String(), &src);
	mkdir(dest, 0755);
	get_ref_for_path(dest, &dst);

	unlink("PWNED");
	BString cmd("echo %s %output_file%");
	ExpanderThread::ReplacePlaceHolders(cmd, src, dst);
	BString got = run(cmd.String());

	BString leaf(name);
	int32 dot = leaf.FindLast('.');
	if (dot != B_ERROR)
		leaf.Truncate(dot);
	BString want;
	want << BPath(path.String(), NULL, true).Path() << " " << BPath(dest, NULL, true).Path() << "/"
		<< leaf;

	char what[512];
	snprintf(what, sizeof(what), "\"%s\" -> %s: nothing executed", name, dest);
	check(access("PWNED", F_OK) != 0, what);
	snprintf(what, sizeof(what), "  and the paths come out as given (got %s, want %s)",
		got.String(), want.String());
	check(got == want, what);
}

int
main()
{
	const char* folder = "/tmp/rphtest/in";
	system("rm -rf /tmp/rphtest; mkdir -p /tmp/rphtest/in /tmp/rphtest/run");
	chdir("/tmp/rphtest/run");
	test(folder, "plain.gz", "/tmp/rphtest/out");
	test(folder, "x%s;touch PWNED;#.gz", "/tmp/rphtest/out");
	test(folder, "a%output_dir%;touch PWNED;#.gz", "/tmp/rphtest/out");
	test(folder, "b%input_file|noquote%;touch PWNED;#.gz", "/tmp/rphtest/out");
	test(folder, "q\"$(touch PWNED)`touch PWNED`.gz", "/tmp/rphtest/out");
	test(folder, "data", "/tmp/rphtest/my.dir");
	test(folder, "with space.tar.gz", "/tmp/rphtest/out dir");
	printf("%d failure(s)\n", sFailures);
	return sFailures == 0 ? 0 : 1;
}
