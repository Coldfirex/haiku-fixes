# libnetservices: fix the end of Gopher menu pages

`BGopherRequest` wrote the footer of a menu page (`</div></body></html>`) only when there was a listener, and it then wrote to `fOutput` even if that was NULL. So with no listener the page was never closed, and with a listener but no output the request crashed. This change checks `fOutput` instead, as the code that writes the header and the items already does.

A movie item closed its `<video>` element with `</audio>`. The video element therefore stayed open, and every item after it became fallback content, which a browser does not show. This change closes it with `</video>`.

Haiku has the same code.

## Revert plan

Two lines in src/kits/network/libnetservices/GopherRequest.cpp: `git revert` the commit. Nothing depends on it.

## How this was tested

A test program (`sktest gopherfooter`) runs a local Gopher server whose menu has a movie item followed by another item. It requests the menu twice: once with no listener, checking how the page ends, and once with a listener and no output. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds. With no listener, main closed the movie item with `</audio>` and the page never got its closing `</div></body></html>`. With a listener and no output, the program did not finish (killed by its 60 s timeout). With this change the item closes with `</video>`, the page ends with `</html>`, and the listener-without-output request completes without error.


Assisted-by: Claude Opus 5.5
