/*
 * S10, B4, B2: BUrl authority, port and scheme parsing, built from a given
 * Url.cpp and the tree Url.h (see build-url.sh, T=urltest2).
 */

#include <stdio.h>

#include <String.h>
#include <Url.h>


static void
show(const char* string)
{
	BUrl url(string, false);
	printf("%-34s user '%s' password '%s' host '%s' hasHost %d hasPort %d"
		" port %d valid %d -> %s\n", string, url.UserName().String(),
		url.Password().String(), url.Host().String(), url.HasHost(),
		url.HasPort(), url.Port(), url.IsValid(), url.UrlString().String());
}


int
main()
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	// S10: user information and '@'
	const char* authority[] = {
		"http://a@b.example@c.example/",
		"http://u:p@ss@h.example/",
		"http://user@h.example/",
		"http://u:p@h.example:81/",
		"http://u:p:x@h.example/",
		"http://:p@h.example/",
		"wierd://tea:tree@/x",
		"http://h.example/a@b",
		NULL
	};
	for (int i = 0; authority[i] != NULL; i++)
		show(authority[i]);

	// B4: ports
	const char* ports[] = {
		"http://h.example:/",
		"anything://host:aaa",
		"http://h.example:0/",
		"http://h.example:80abc/",
		"http://h.example:65535/",
		"http://h.example:65536/",
		"http://h.example:65616/",
		"http://h.example:99999999999/",
		NULL
	};
	for (int i = 0; ports[i] != NULL; i++)
		show(ports[i]);
	BUrl set("http://h.example/", false);
	set.SetPort(70000);
	printf("SetPort(70000): port %d valid %d\n", set.Port(), set.IsValid());
	set.SetPort(8080);
	printf("SetPort(8080): port %d valid %d\n", set.Port(), set.IsValid());

	// B2: scheme length
	for (int len = 100; len <= 300; len += 50) {
		BString s;
		for (int i = 0; i < len; i++)
			s << 'a';
		s << "://example.com/";
		BUrl url(s.String(), false);
		printf("scheme length %d: HasProtocol %d, IsValid %d\n", len,
			url.HasProtocol(), url.IsValid());
	}
	return 0;
}
