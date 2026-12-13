// B5: BUrl::IDNAToAscii()/IDNAToUnicode() on hosts that UTS #46 (as the
// WHATWG URL standard uses it) treats differently or rejects.
#include <stdio.h>
#include <Url.h>

static void
toAscii(const char* what, const char* host)
{
	BUrl url("http://x/", true);
	url.SetHost(host);
	status_t status = url.IDNAToAscii();
	printf("ascii   %-34s %-6s %s\n", what, status == B_OK ? "B_OK" : "ERROR",
		status == B_OK ? url.Host().String() : "");
}


static void
toUnicode(const char* what, const char* host)
{
	BUrl url("http://x/", true);
	url.SetHost(host);
	status_t status = url.IDNAToUnicode();
	printf("unicode %-34s %-6s %s\n", what, status == B_OK ? "B_OK" : "ERROR",
		status == B_OK ? url.Host().String() : "");
}


int
main()
{
	// Must work, unchanged by the fix.
	toAscii("plain", "www.example.com");
	toAscii("räksmörgås (IDN)", "r\xc3\xa4ksm\xc3\xb6rg\xc3\xa5s.josefsson.org");
	toAscii("upper case", "WWW.Example.COM");
	toAscii("trailing dot", "example.com.");
	toAscii("--- in a label", "r3---sn-x.googlevideo.com");
	toAscii("leading hyphen", "-x.example.com");
	toAscii("64-char label",
		"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.com");
	// Transitional vs non-transitional.
	toAscii("fa\xc3\x9f.de (sharp s)", "fa\xc3\x9f.de");
	toAscii("\xce\xb2\xcf\x8c\xce\xbb\xce\xbf\xcf\x82 (final sigma)",
		"\xce\xb2\xcf\x8c\xce\xbb\xce\xbf\xcf\x82.com");
	// Invalid: must fail with the fix.
	toAscii("bad punycode xn--a", "xn--a.com");
	toAscii("ZWJ between letters", "a\xe2\x80\x8d" "b.com");
	toAscii("LTR+RTL in a label (bidi)", "a\xd7\x90.com");
	toAscii("U+FFFD (disallowed)", "a\xef\xbf\xbd" "b.com");
	// ToUnicode.
	toUnicode("xn--rksmrgs-5wao1o", "xn--rksmrgs-5wao1o.josefsson.org");
	toUnicode("xn--fa-hia (fa\xc3\x9f)", "xn--fa-hia.de");
	toUnicode("bad punycode xn--a", "xn--a.com");
	return 0;
}
