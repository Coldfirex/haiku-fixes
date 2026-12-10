# media: return the reader's error when the chunk cache is empty

At the end of a stream, `BMediaTrack::ReadChunk()` and the decoders sometimes get `B_NO_MEMORY` ("Out of memory") instead of `B_LAST_BUFFER_ERROR`.

When a stream's chunk cache is empty, `ChunkCache::NextChunk()` reads the next chunk directly. If the reader returns an error, `ReadNextChunk()` queues a chunk carrying that status but returns false. `NextChunk()` then returns NULL, and `MediaExtractor::GetNextChunk()` reports that as `B_NO_MEMORY`. The result depends on a race with the extractor thread. If the thread has already queued the end-of-stream chunk, the caller gets "Last buffer". If the cache is empty when the caller asks (short streams, or any read after the end), the caller gets "Out of memory".

`NextChunk()` now returns the chunk that `ReadNextChunk()` queued, whatever its status. It returns NULL only if no chunk could be allocated. Upstream Haiku has the same code.

This matters for decoders that drain at the end of a stream. They ask for chunks again after the end, so they hit the empty-cache path every time:
- The ffmpeg add-on's video path drains already.
- The audio path does with the follow-up decoder-drain PR.

## Revert plan

Revert this commit. Nothing depends on it except the decoder-drain PR, which would again see "Out of memory" at the end of some streams.

## How this was tested

Built libmedia for x86_64 and x86_gcc2. The test libmedia was loaded only by the test processes, via `LIBRARY_PATH`.

A test program read the chunks of a file to the end with `BMediaTrack::ReadChunk()`, then asked for three more. Each file was read 30 times, with the stock ffmpeg add-on:

| File | stock libmedia | with this PR |
|---|---|---|
| 0.15 s FLAC in Matroska (x86_gcc2) | 5 of 30 runs: "Out of memory" on reads after the end | 30 of 30: "Last buffer" |
| 0.15 s FLAC in Matroska (x86_64) | 1 of 30 | 30 of 30 "Last buffer" |
| 0.01 s FLAC in Matroska (x86_64) | 30 of 30 had at least one "Out of memory" | 30 of 30 "Last buffer" |
| 2 s FLAC, 10 s WAV, 20 s Matroska with video and audio | "Last buffer" | "Last buffer" |

With the decoder-drain change, 200 reads of short and normal FLAC, AAC and AC-3 files gave "Out of memory" 56 times (x86_gcc2) and 58 times (x86_64) with the stock libmedia. With this PR there were none.

The MediaConverter test suite (15 cases), run with this libmedia and the decoder-drain add-on, gave the same results as with the stock libmedia and add-on.

Assisted-by: Claude Opus 5.5
