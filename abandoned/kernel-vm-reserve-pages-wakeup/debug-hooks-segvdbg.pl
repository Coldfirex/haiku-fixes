# segvdbg.pl: debug-only instrumentation (NOT for a PR). perl -0pi segvdbg.pl <files>
# In the replacement text \x5c is a backslash, so \x5cn puts a C "\n" escape into the source.
if ($ARGV =~ /vm\.cpp$/) {
  s{(\t\t\tThread\* thread = thread_get_current_thread\(\);\n)(\n#ifdef TRACE_FAULTS)}
   {$1\t\t\tdprintf("SEGV-DBG: user fault thread %" B_PRId32 " team %" B_PRId32 " (%s) addr %#lx ip %#lx write %d exec %d: %s\x5cn",\n\t\t\t\tthread->id, thread->team->id, thread->team->Name(), address, faultAddress, isWrite, isExecute, strerror(status));\n$2} or die "vm.cpp hook";
}
if ($ARGV =~ /signal\.cpp$/) {
  s{\n\t\tsetup_signal_frame\(thread, &handler, signal, oldBlockMask\);\n}
   {\n\t\tstatus_t frameStatus = setup_signal_frame(thread, &handler, signal, oldBlockMask);\n\t\tif (frameStatus != B_OK) {\n\t\t\tdprintf("SEGV-DBG: setup_signal_frame failed: signal %" B_PRIu32 " thread %" B_PRId32 " team %" B_PRId32 ": %s\x5cn",\n\t\t\t\tsignal->Number(), thread->id, team->id, strerror(frameStatus));\n\t\t}\n} or die "signal.cpp frame hook";
  s{(\t\t\t\t\t// This signal kills the team regardless which thread\n\t\t\t\t\t// received it.\n\t\t\t\t\tkillTeam = true;\n)}
   {\t\t\t\t\tif (signal->Number() != SIGKILL) {\n\t\t\t\t\t\tdprintf("SEGV-DBG: team %" B_PRId32 " (%s) killed by signal %" B_PRIu32 " in thread %" B_PRId32 ", code %" B_PRId32 ", sender %" B_PRId32 ", addr %p\x5cn",\n\t\t\t\t\t\t\tteam->id, team->Name(), signal->Number(), thread->id, signal->SignalCode(), signal->SendingProcess(), signal->Address());\n\t\t\t\t\t}\n$1} or die "signal.cpp kill hook";
}
if ($ARGV =~ /vm_page\.cpp$/) {
  s{\t\tthread_block\(\);\n\n\t\tASSERT\(waiter\.requested == waiter\.reserved\);\n}
   {\t\tstatus_t blockStatus = thread_block();\n\t\tif (waiter.requested != waiter.reserved) {\n\t\t\tdprintf("RESV-DBG: thread %" B_PRId32 " (%s) woke unsatisfied: status %#" B_PRIx32 " (%s), requested %" B_PRIu32 ", reserved %" B_PRIu32 ", dontTouch %" B_PRIu32 ", unsatisfied %" B_PRId32 ", unreserved %" B_PRId32 ", head %p self %p, unblocked from %p\x5cn",\n\t\t\t\twaiter.thread->id, waiter.thread->name, blockStatus, strerror(blockStatus), waiter.requested, waiter.reserved, waiter.dontTouch, sUnsatisfiedPageReservations, sUnreservedFreePages, sPageReservationWaiters.Head(), &waiter, waiter.thread->debug_unblocker);\n\t\t}\n\n\t\tASSERT(waiter.requested == waiter.reserved);\n} or die "vm_page.cpp hook";
}
if ($ARGV =~ /vm\.cpp$/) {
  s{(\t\t\t\tthread->id, thread->team->id, thread->team->Name\(\), address, faultAddress, isWrite, isExecute, strerror\(status\)\);\n)}
   {$1\t\t\tif (VMAddressSpace* dbgSpace = VMAddressSpace::GetCurrent()) {\n\t\t\t\tdbgSpace->ReadLock();\n\t\t\t\tVMArea* ipArea = dbgSpace->LookupArea(faultAddress);\n\t\t\t\tVMArea* adArea = dbgSpace->LookupArea(address);\n\t\t\t\tdprintf("SEGV-DBG:   ip in \x5c"%s\x5c" +%#lx (cache %p, temporary %d), addr in \x5c"%s\x5c" +%#lx\x5cn",\n\t\t\t\t\tipArea != NULL ? ipArea->name : "-", ipArea != NULL ? faultAddress - ipArea->Base() : 0,\n\t\t\t\t\tipArea != NULL ? ipArea->cache : NULL, ipArea != NULL && ipArea->cache != NULL ? (int)ipArea->cache->temporary : -1,\n\t\t\t\t\tadArea != NULL ? adArea->name : "-", adArea != NULL ? address - adArea->Base() : 0);\n\t\t\t\tdbgSpace->ReadUnlock();\n\t\t\t\tdbgSpace->Put();\n\t\t\t}\n} or die "vm.cpp area hook";
}
if ($ARGV =~ /thread_types\.h$/) {
  s{(\t\t// \(At the end, so that the other members keep their offsets\.\)\n)(\};)}
   {$1\tvoid*\t\t\tdebug_unblocker;\n\t\t// DEBUG ONLY (segvdbg.pl): return address of the last thread_unblock_locked() that woke this thread\n$2} or die "thread_types.h hook";
}
if ($ARGV =~ /thread\.h$/) {
  s{(\tif \(atomic_test_and_set\(&thread->wait\.status, status, 1\) != 1\)\n\t\treturn;\n)}
   {$1\tthread->debug_unblocker = __builtin_return_address(0);\n} or die "thread.h hook";
}
