#!/usr/bin/env python3
# Copyright 2026, Alan Shearer, sakison@gmail.com.
# SPDX-License-Identifier: MIT
"""Fuzz the BFS file system code through bfs_shell (userland, ASan + UBSan).

Each iteration takes a seed image, changes a few bytes in its metadata
blocks, mounts it with "bfs_shell" and runs a fixed script of reads
(ls, cat, listattr, query, info, checkfs -c) and writes (mkdir, cp, touch,
ln, mv, rm, mkindex, sync), then unmounts. A crash, a sanitizer report, a
BFS panic (fssh_panic) or a hang is kept with the image and the log.

  bfsfuzz.py <bfs_shell> <iterations> <seed> <out dir> <image>...
  bfsfuzz.py -r <bfs_shell> <image>        replay one image
"""

import hashlib
import os
import random
import re
import shutil
import subprocess
import sys
import time

BLOCK = 1024		# seed images use 1 KiB blocks: more metadata per byte
TIMEOUT = 30

SCRIPT = """info
ls /myfs
ls /myfs/dir
ls /myfs/big
ls /myfs/deep/a/b/c/d
listattr -l /myfs/attrs
listattr -l /myfs/dir/f1
cat /myfs/small
cat /myfs/medium
cat /myfs/dir/f7
cat /myfs/link
query name==*7*
query size>1000
query last_modified>0
checkfs -c
mkdir /myfs/new
cp :/home/ashearer/bfsfuzz/hostfile /myfs/new/h
touch /myfs/big/zz_new
ln -s /myfs/small /myfs/new/sl
mv /myfs/dir/f3 /myfs/new/f3
rm /myfs/dir/f4
rm -r /myfs/deep
mkindex -t int32 fuzzidx
sync
ls /myfs/big
quit
"""

INTERESTING32 = [0, 1, 2, 0x7f, 0x80, 0xff, 0x100, 0x400, 0x7fff, 0x8000,
	0xffff, 0x10000, 0x7fffffff, 0x80000000, 0xfffffffe, 0xffffffff]
INTERESTING64 = [0, 1, 0x7fffffffffffffff, 0x8000000000000000,
	0xffffffffffffffff, 0x100000000, 0xffffffff]


def metadata_blocks(image):
	"""Blocks that are not all zero: the seed files hold zeros, so these
	are mostly superblock, bitmap, inodes, B+trees, attributes, log."""
	blocks = []
	for i in range(len(image) // BLOCK):
		if image[i * BLOCK:(i + 1) * BLOCK].count(0) != BLOCK:
			blocks.append(i)
	return blocks


def mutate(rng, image, blocks):
	data = bytearray(image)
	for _ in range(rng.choice([1, 1, 2, 2, 3, 4, 8, 16])):
		b = rng.choice(blocks)
		# the superblock (bytes 512-1023 of block 0) and the root inode
		# get extra weight
		if rng.random() < 0.1:
			off = 512 + rng.randrange(512)
		else:
			off = b * BLOCK + rng.randrange(BLOCK)
		kind = rng.random()
		if kind < 0.35:
			data[off] ^= 1 << rng.randrange(8)
		elif kind < 0.55:
			data[off] = rng.randrange(256)
		elif kind < 0.8:
			off &= ~3
			v = rng.choice(INTERESTING32)
			if rng.random() < 0.3:
				v = (int.from_bytes(data[off:off + 4], "little")
					+ rng.choice([-1, 1, -8, 8, 64, -64, 1024])) & 0xffffffff
			data[off:off + 4] = v.to_bytes(4, "little")
		else:
			off &= ~7
			v = rng.choice(INTERESTING64)
			if rng.random() < 0.4:
				v = (int.from_bytes(data[off:off + 8], "little")
					+ rng.choice([-1, 1, BLOCK, -BLOCK, 1 << 16])) \
					& 0xffffffffffffffff
			data[off:off + 8] = v.to_bytes(8, "little")
	return bytes(data)


def classify(rc, log):
	if rc is None:
		return "HANG"
	m = re.search(r"ERROR: AddressSanitizer: ([\w-]+)", log)
	if m:
		kind = "ASAN-" + m.group(1)
	elif "runtime error:" in log:
		kind = "UBSAN"
	elif rc < 0 or rc >= 128:
		kind = "SIGNAL%d" % (-rc if rc < 0 else rc - 128)
	else:
		return None
	if "fssh_panic" in log:
		kind = "PANIC"
	# the first stack frame in the file system code, not in the block cache
	# or the panic path: where the bad value was used
	frame = "?"
	first = None
	# an ASan report: its own stack, not an earlier UBSan one
	stack = log
	if "ERROR: AddressSanitizer" in log:
		stack = log[log.find("ERROR: AddressSanitizer"):]
	for line in stack.splitlines():
		fm = re.match(r"\s*#\d+ 0x[0-9a-f]+ in (\S+).*? (\S+):\d+", line)
		if not fm:
			continue
		func, path = fm.group(1), fm.group(2)
		if re.match(r"(__|fssh_|abort|raise|kernel_debugger)", func):
			continue
		if first is None:
			first = func
		if ("file_systems/" in path and "CachedBlock.h" not in path
				and "block_cache" not in path):
			frame = func
			break
	if frame == "?" and first:
		frame = first
	if kind == "UBSAN":
		um = re.search(r"(\S+\.(?:cpp|h)):(\d+):\d+: runtime error: (.*)",
			log)
		if um:
			frame = "%s:%s %s" % (os.path.basename(um.group(1)),
				um.group(2), re.sub(r"-?\d+", "N", um.group(3))[:60])
	if kind == "PANIC":
		msg = ""
		for line in log.splitlines():
			line = re.sub(r"\.\./src.*", "", line)
			if re.search(r"invalid|panic|ASSERT|not |failed", line) \
					and "Sanitizer" not in line \
					and not re.match(r"\s*#\d", line):
				msg = re.sub(r"fssh:/> ", "", line)
				break
		msg = re.sub(r"-?(0x)?[0-9a-f]*\d[0-9a-f]*", "N", msg)
		msg = re.sub(r"\.\./src.*", "", msg)[:70]
		frame = "%s [%s]" % (frame, msg.strip())
	return kind + " " + frame


def run(shell, image_path):
	env = dict(os.environ)
	env["ASAN_OPTIONS"] = ("detect_leaks=0:abort_on_error=0:"
		"allocator_may_return_null=1:handle_segv=1:symbolize=1")
	env["UBSAN_OPTIONS"] = "print_stacktrace=1:halt_on_error=0"
	try:
		p = subprocess.run([shell, image_path], input=SCRIPT.encode(),
			stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
			timeout=TIMEOUT, env=env)
		return p.returncode, p.stderr.decode("latin-1")[-20000:]
	except subprocess.TimeoutExpired as e:
		return None, (e.stderr or b"").decode("latin-1")[-5000:]


def main():
	if sys.argv[1] == "-r":
		shell, path = sys.argv[2], sys.argv[3]
		tmp = "/tmp/bfsreplay-%d.img" % os.getpid()
		shutil.copy(path, tmp)
		rc, log = run(shell, tmp)
		os.unlink(tmp)
		print(log[-6000:])
		print("replay: %s (rc %s)" % (classify(rc, log) or "no crash", rc))
		return
	shell, iterations, seed, out = sys.argv[1], int(sys.argv[2]), \
		int(sys.argv[3]), sys.argv[4]
	seeds = []
	for path in sys.argv[5:]:
		data = open(path, "rb").read()
		seeds.append((os.path.basename(path), data, metadata_blocks(data)))
	os.makedirs(out, exist_ok=True)
	rng = random.Random(seed)
	work = "/tmp/bfsfuzz-%d.img" % seed
	found = {}
	start = time.time()
	for i in range(iterations):
		name, data, blocks = rng.choice(seeds)
		image = mutate(rng, data, blocks)
		with open(work, "wb") as f:
			f.write(image)
		rc, log = run(shell, work)
		kind = classify(rc, log)
		if kind:
			key = kind[:160]
			found[key] = found.get(key, 0) + 1
			if found[key] <= 2:
				tag = hashlib.sha1(image).hexdigest()[:10]
				base = os.path.join(out, "s%d-i%d-%s" % (seed, i, tag))
				open(base + ".img", "wb").write(image)
				open(base + ".log", "w").write(
					"%s\nseed image %s, seed %d, iteration %d\n\n%s"
					% (kind, name, seed, i, log))
			if found[key] == 1:
				print("%s iteration %d: %s" % (time.strftime("%H:%M:%S"),
					i, kind), flush=True)
		if (i + 1) % 500 == 0:
			print("%s %d iterations, %.0f s, %d kinds" % (
				time.strftime("%H:%M:%S"), i + 1, time.time() - start,
				len(found)), flush=True)
	os.path.exists(work) and os.unlink(work)
	print("bfsfuzz: %d iterations, seed %d, %.0f s, %d kinds: %s" % (
		iterations, seed, time.time() - start, len(found),
		"; ".join("%s x%d" % kv for kv in sorted(found.items()))))


if __name__ == "__main__":
	main()
