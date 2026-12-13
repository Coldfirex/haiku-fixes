# BUrl: convert international host names as browsers do

`BUrl::IDNAToAscii()` and `IDNAToUnicode()` call ICU's UTS #46 converter with no options, and check only the `UErrorCode`:

- Transitional processing maps the "deviation" characters away: `faß.de` becomes `fass.de`, which is another domain, and the same happens to the final sigma `ς` and the zero-width joiners.
- UTS #46 reports invalid labels in `IDNAInfo`, not in the `UErrorCode`, so bad punycode, disallowed characters and labels that mix text directions are converted and accepted.
- If ICU can't create the converter, the code uses the NULL pointer anyway.

This change uses the settings of "domain to ASCII" in the WHATWG URL standard, which browsers follow: non-transitional processing, with CheckBidi and CheckJoiners. A conversion fails when `IDNAInfo` has an error. The hyphen and DNS-length errors are the exception, because the standard turns those checks off (CheckHyphens and VerifyDnsLength are false). So names like `r3---sn-x.googlevideo.com` and a trailing dot still convert. The converter is checked. A new `UrlTest::IDNAProcessingTest` covers these cases.


Nothing in the tree calls these functions except `UrlTest`, so this affects applications outside the tree. Haiku has the same code.

## Revert plan

One commit in src/kits/support/Url.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`idnatest`) converts a list of host names with `IDNAToAscii()` and `IDNAToUnicode()` and prints the status and the result. `Url.cpp` from main f3139561f5, with and without this change, was built into it with the IDNA code enabled, against the ICU that libbe uses: ICU 57 on x86_gcc2 (gcc 2.95.3, VM) and ICU 74 on x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same with ICU 57 (x86_gcc2) and ICU 74 (x86, x86_64):

| Host | main | with this change |
|---|---|---|
| `www.example.com`, `WWW.Example.COM` | `www.example.com` | same |
| `räksmörgås.josefsson.org` | `xn--rksmrgs-5wao1o.josefsson.org` | same |
| `example.com.` (trailing dot) | `example.com.` | same |
| `r3---sn-x.googlevideo.com` | unchanged | same |
| `-x.example.com` | unchanged | same |
| a 64-character label | unchanged | same |
| `faß.de` | `fass.de` | `xn--fa-hia.de` |
| `βόλος.com` (final sigma) | `xn--nxasmq6b.com` | `xn--nxasmm1c.com` |
| `xn--a.com` (bad punycode) | accepted, the result holds U+FFFD | error |
| `a` ZWJ `b.com` | accepted, `ab.com` | error |
| `a` + Hebrew alef `.com` (mixed directions) | accepted, `xn--a-0hc.com` | error |
| `a` U+FFFD `b.com` (disallowed) | accepted unchanged | error |
| `IDNAToUnicode()` of `xn--rksmrgs-5wao1o`, `xn--fa-hia.de` | `räksmörgås…`, `faß.de` | same |
| `IDNAToUnicode()` of `xn--a.com` | accepted, the result holds U+FFFD | error |


**After review**, retested with the in-tree UrlTest, with the IDNA code built in against ICU 74, on x86 (VM 109) and x86_64 (VM 108). The test suite can't be built with gcc 2.95, so x86_gcc2 was tested with `idnatest` only, as before. Same results on both:

- main `Url.cpp`: `IDNAProcessingTest` fails (`faß.de` gives `fass.de`).
- this commit: `IDNAProcessingTest` passes.
- `IDNTest` fails on both, at `http://www.w%33.org`. `IDNAToUnicode()` doesn't turn the "3" back into `%33`, so the test's two URLs differ. That case fails on main too and is not touched by this change.

Assisted-by: Claude Opus 5.5

