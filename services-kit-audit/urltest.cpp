/*
 * B1 test: BUrl::UrlEncode()/UrlDecode() built from a given Url.cpp and the
 * matching tree Url.h (the installed libbe may have another BUrl layout).
 * Build: see build-url.sh.
 */

#include <ctype.h>
#include <stdio.h>
#include <string.h>

#include <String.h>
#include <Url.h>


static void
hexdump(const char* label, const BString& s)
{
	printf("%s (%" B_PRId32 " bytes): ", label, s.Length());
	for (int32 i = 0; i < s.Length(); i++) {
		unsigned char c = s.ByteAt(i);
		if (c >= 0x20 && c < 0x7f && c != '\\')
			putchar(c);
		else
			printf("\\x%02x", c);
	}
	putchar('\n');
}


int
main()
{
	BString in("a\xc3\xa9\n");
	hexdump("UrlEncode(\"a\\xc3\\xa9\\n\")", BUrl::UrlEncode(in, true, false));
	printf("expected: a%%C3%%A9%%0A\n");
	hexdump("UrlEncode(\"a b/c\", non-strict)", BUrl::UrlEncode("a b/c", false,
		false));
	printf("expected: a+b%%2Fc\n");
	hexdump("UrlEncode(\"a b/c\", directory)", BUrl::UrlEncode("a b/c", true,
		true));
	printf("expected: a%%20b/c\n");

	BString all;
	for (int c = 1; c < 256; c++)
		all << (char)c;
	BString encoded = BUrl::UrlEncode(all, true, false);
	int bad = 0;
	for (int32 i = 0; i < encoded.Length(); i++) {
		char c = encoded[i];
		if (c == '%') {
			if (i + 2 >= encoded.Length() || !isxdigit(encoded[i + 1])
				|| !isxdigit(encoded[i + 2]) || islower(encoded[i + 1])
				|| islower(encoded[i + 2]))
				bad++;
			i += 2;
		} else if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
				|| (c >= '0' && c <= '9') || strchr("-._~", c) != NULL))
			bad++;
	}
	BString decoded = BUrl::UrlDecode(encoded, true);
	printf("bytes 1-255: encoded length %" B_PRId32 " (expected 633), %d bad "
		"sequences, decodes back: %s\n", encoded.Length(), bad,
		decoded == all ? "yes" : "no");
	return 0;
}
