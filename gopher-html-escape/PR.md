# libnetservices: escape gopher menus fully when turning them into HTML

`BGopherRequest` turns a gopher menu into an HTML page. A gopher server can inject markup or script into that page:

- `_HTMLEscapeString()` escapes `&`, `<` and `>` but not quotes. A host or selector containing `"` ends the `href="..."` attribute and can add attributes of its own.
- The links of telnet, tn3270 and CSO items are built after the escaping step. The `URL:` selector of an HTML item replaces the escaped link. So these go into the page exactly as sent, `"><script>` included.
- A `URL:` selector can link to `javascript:` or `data:`.
- The default title, "Index of <request URL>", is not escaped.

This change escapes `"` and `'` too, escapes the links that are built later, and escapes the URL in the title. A `URL:` selector is followed only to common schemes (http, https, ftp, gopher, mailto, news, nntp, telnet, irc, ircs, ssh, gemini). Other schemes link to the gopher selector, as items without `URL:` already do.

No program in the tree renders this output. WebPositive's HaikuWebKit uses curl, not `BGopherRequest`. So this matters for applications outside the tree. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/GopherRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest gopherhtml`) runs a small gopher server on 127.0.0.1 in the same team. It serves a menu with:
- a `"` in a selector;
- markup in a telnet item's host;
- `URL:javascript:...`;
- markup in an http `URL:`;
- a plain https `URL:`.

The program requests a path containing `%3Cb%3E` (a raw `<` is refused by `BUrl`, so the title escaping is not exercised by this test) and prints the title and link lines of the HTML. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results on x86_gcc2 and x86 (the same on both). With main:
- the quote in the selector ended the `href`, and an `onmouseover="alert(1)"` attribute followed;
- the telnet item and the http `URL:` item put `<img src=x onerror=...>` into the page as markup;
- `URL:javascript:alert(3)` became the link target.

With this change, the quotes and markup are escaped inside the `href` (`&quot;`, `&lt;`, `&gt;`), the `javascript:` item links to its gopher selector, and the plain https item is unchanged. RESULT_X64


Assisted-by: Claude Opus 5.5
