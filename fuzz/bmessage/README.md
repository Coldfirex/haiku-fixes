# Fuzzing BMessage::Unflatten() (TODO fuzz item 1)

User 2026-12-12: "yes" (start fuzzing BMessage::Unflatten). Owner nvmm-audit (a47bc2).

## Harness: fuzzmsg.cpp

- Inputs: a random valid BMessage (all common types, nested messages up to depth 3, specifiers, raw and
  unknown fixed-size types), written in one format and then mutated (bit flips, interesting bytes and
  int32s, truncation, appended garbage, chunk copies), or random bytes behind a valid magic.
  Formats: Haiku native (Flatten), R5 (MessageAdapter::Flatten), R5 swapped (magic only), DANO and DANO
  swapped (own writer, 32-bit sizes as BeOS wrote them), KMessage (ConvertToKMessage).
- Use of the result: GetInfo / FindData (every byte touched) / typed Find* per type, FindMessage
  recursion, GetCurrentSpecifier, copy + HasSameData, Flatten + Unflatten round trip (reported as
  ROUNDTRIP), ConvertToKMessage, AddInt32 / RemoveData / RemoveName on a copy (as handlers do).
- 1 in 8 inputs is left unmutated and must parse (VALID-REJECTED otherwise): checks the generator and
  catches over-strict validation.
- Nothing leaves the team: the executable defines write_port, write_port_etc, set_port_owner and
  _kern_transfer_area; while an input is parsed they only count (sBlocking), otherwise they call the real
  libroot functions (libbe needs them at startup). A self test at start (reply-required message aimed at
  a port of our own, MakeEmpty(), port must stay empty) refuses to run if this does not work.
  Why: BMessage sends B_NO_REPLY to the reply port named in the input when it is emptied or destroyed
  (also when _ValidateMessage() rejects it). See "Side effect of the first run" below.
- malloc() over 64 MB fails while an input is parsed (header sizes are allocated before the data is
  read; the guarded heap needs minutes for such requests). Counted as "allocations refused".
- Crash capture: the current input is kept in a shared mapping (fuzzmsg-current-<seed>.bin), so it
  survives a crash, a guarded heap stop or a kill; SIGSEGV/SIGBUS/SIGILL/SIGFPE/SIGABRT print the pc
  and the frame pointer chain as image + offset (for addr2line); a watchdog thread reports HANG after
  10 s without progress.
- Modes: `fuzzmsg <iterations> <seed>`, `fuzzmsg -r <file>` (replay), `fuzzmsg -w <format> <file>`
  (write the first unmutated input of a format). msgdump.cpp prints a message's field table.
- Build (x86_64): g++ -O1 -g -fno-omit-frame-pointer -Wno-multichar (gcc2 also needs
  -Wl,--export-dynamic, else the replaced port functions are not used and the self test refuses to run) -I<tree>/headers/private
  -I.../private/app -I.../private/kernel/util -I.../private/shared -I.../private/system
  -I.../private/kernel -o fuzzmsg fuzzmsg.cpp -lbe; run with LIBRARY_PATH=<dir with the libbe under
  test>:/boot/system/lib, guarded: LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g.

## Code under test

libbe.so built from main f3139561f5 (laptop ~/nvmm/tree), via LIBRARY_PATH; the fuzzer prints the libbe
path it loaded. Earlier hardening already in main: #892 (_ValidateMessage, by wainohito), #913/#914
(R5/DANO/KMessage bounds), #938 (KMessage).

## Findings

1. Overlapping fields accepted (memory safety). _ValidateMessage() checks each field's bounds, not that
   fields leave each other alone. RemoveName()/RemoveData()/AddData() on such a message shift the other
   fields' uint32 offsets past the data (wrap), next lookup reads ~4 GB away; writes go there too.
   Found seed 1 iteration 28042 (crash in strncmp from RemoveName). Input: found/crash-seed1-trim.bin
   (field 0 data_size 128 covers fields 1-3). Fix: branch bmessage-validate-field-layout (aad2e10a75).
2. Converted formats not validated (memory safety). R5/DANO/KMessage go through MessageAdapter +
   AddData(), so B_STRING_TYPE items without a terminating null were accepted; FindString() + strlen()
   read past the data. Same cause: every ROUNDTRIP report (format 2 R5, format 6 KMessage). Found
   guarded heap seed 2 iteration 3703 (strlen). Input: found/crash-guarded-seed2-trim.bin. Fix: branch
   bmessage-validate-converted (abe92c2310).
3. DANO format unreadable on 64 bit (compatibility). _UnflattenDanoMessage() reads the 32-bit message
   size and variable-array total size as ssize_t. 0 of ~3200 valid DANO messages parsed on x86_64
   before (1095 by accident with what codes that happen to fit), all after. Fix: branch
   dano-message-64bit (b5c278596d).
4. Noted, not fixed:
   - A received message that wants a reply makes the receiver send B_NO_REPLY with an infinite timeout
     when it is destroyed, emptied, or rejected by _ValidateMessage(). A sender that names a full port
     nobody reads (e.g. port 1, the AHCI driver's capacity-1 instance-check port) blocks the receiver's
     thread forever. Long-standing design (Haiku same). Candidate: bounded timeout for automatic
     B_NO_REPLY, or no automatic reply for messages that fail validation.
   - Header sizes are allocated before the data is read (native field_count / data_size, R5
     dataSize): a few bytes can make the receiver try a multi-GB malloc. Fails cleanly; memory spike only.
   - DANO swapped: item sizes, counts and end points inside sections are read without byte swapping,
     so swapped DANO messages mostly do not parse. Bounds are checked after the reads; not memory safety.

## gcc2: sends cannot be blocked

On x86_gcc2 the runtime loader resolves libbe's write_port_etc etc. in libroot even though the gcc2
executable exports its own (nm -D shows them; the self test fails). gcc2 runs are therefore done only
inside a VM 109 snapshot that is rolled back afterwards, with FUZZMSG_THROWAWAY_SYSTEM=1 to let the
fuzzer run without the protection. x86 (secondary) blocks them like x86_64.

## Side effect of the first run (fixed in the harness)

The first two runs (before the port functions were replaced) sent B_NO_REPLY replies to reply ports named
by mutated inputs: one 28-byte reply landed in port 1 ('ahci-inst-0-23-0', the AHCI driver's instance
check port, never read; it then blocked the second run, which is how this was noticed) and two in port 127
('a<app_server', input_server's app_server link port). Found with portscan.c (ports whose first message
comes from a team that no longer exists). The laptop was rebooted at 16:56 to clear them; portscan has
shown 0 since, after every run.
