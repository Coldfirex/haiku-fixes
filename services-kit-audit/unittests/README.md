# libnetservices2 unit tests (src/tests/kits/net/netservices2), 2026-12-12

First run of the add-on in this audit; built by hand with ../build-ut.sh (no
jam), run with ../run-ut.sh. VM 109 got python3.14_x86 for /bin/python3 (user
approved); VM 108 already had python3.

Trees:
- utmain: main f3139561f5 + B38 test build fix (#1276, needed to compile).
- utfix: utmain + the libnetservices2 fixes: 3aaa0b4fa4 cherry-pick, S12
  (redirect limit), B22 (result sem), B26 (field move), B27 (base64).

| run | x86 (VM 109) | x86_64 (VM 108) |
|---|---|---|
| utmain | 10/11, MalformedFramingTest fails (line 860) | same |
| utfix | 10/11, same failure (line 869) | same |
| utmain + testserver.py fix | 11/11 | 11/11 |
| utfix + testserver.py fix | 11/11 | 11/11 |

The failure is a test bug (B39): MalformedFramingTest asks for
/valid/chunked-with-content-length, but testserver.py only serves the raw
responses table for paths starting with /malformed/, so it got the generic
reply. libnetservices2 frames that response correctly: nstest chunkcl (same
bytes, own server) gets body "x" (x86_64). Fix: testserver.py dispatches
/valid/ too; commit 470f6a2eae pushed to #1276 (user decision),
PR title/body updated to "make the malformed framing test build and pass". The test and the
path came with af9f7c296b (RenkuOS only).

The libnetservices2 fixes change no unit-test result (none of them is covered
by an existing unit test; their own tests are in nstest).
