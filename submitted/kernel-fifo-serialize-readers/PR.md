# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/fifo: really serialize readers

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 28 insertions(+), 9 deletions(-).
Branch: Coldfirex/Source `kernel-fifo-serialize-readers`. Part of the stress-ng batch.

### kernel/fifo: really serialize readers

fifo_read() queues a ReadRequest, and ReadDataFromBuffer() is meant to let only the first request in the queue read, because RingBuffer::Read() takes no lock and supports a single reader only. But a ReadRequest starts out notified, so for a request that is not first WaitForReadRequest() returned B_OK at once, and the reader went on to read alongside the first one.

Two concurrent RingBuffer::Read()s can corrupt the buffer: a reader that sampled fWriteHead before another reader consumed data and a writer added more sees fReadHead past its readEnd, takes that for a wrap-around, and moves fReadHead over bytes nobody has written. It also moved the read head by the requested length, not by the bytes it found readable. Readers then get data shifted from the record boundaries, though each write of at most PIPE_BUF bytes went in atomically.

stress-ng --pipeherd 4 --verify (many processes passing one 12- or 16-byte record around one pipe) fails its check 6 of 10 runs on a 2-CPU VM: "verification check failed, got 0x16f2d967, expected 0x16f2d95f", i.e. the check field holds counter bytes.

POSIX requires writes of up to PIPE_BUF bytes to be atomic (write(), "Write requests of {PIPE_BUF} bytes or less shall not be interleaved with data from other processes"); Linux (pipe->mutex) and the BSDs (PIPE_LOCK) serialize readers of a pipe.

Wait until the request is first: clear the notified flag and check again before waiting, so the notification sent to the new first request (NotifyReadDone(), NotifyBytesWritten()) is not missed. Check under fReadRequestsLock. And advance the read head by the bytes actually read. NotifyReadDone() now always notifies the next request, which becomes first: before, it did so only if data was left, and a reader that now waits for its turn would sleep through end-of-file when the last writer had closed.


## Revert plan

Revert 87f969a. It changes only `src/system/kernel/fs/fifo.cpp`, and no other change depends on it. Reverting brings back the interleaved reads seen with concurrent readers of one pipe (`stress-ng --pipeherd 4 --verify` failing about 6 of 10 runs), with no API or ABI effect.

## How this was tested

stress-ng `pipeherd` (32-bit, VM 109): stock 6/10 runs fail verification, patched 0/10; pipe, fifo, sigpipe, pipeherd x3 pass.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
