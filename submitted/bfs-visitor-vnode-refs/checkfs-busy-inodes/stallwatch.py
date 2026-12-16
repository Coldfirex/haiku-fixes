import os, pty, select, subprocess, sys, time
# runs "checkfs -c /boot" on a pty; prints STALL <thread id> when it shows no progress for 4 s
for n in range(int(sys.argv[1])):
	pid, fd = pty.fork()
	if pid == 0: os.execvp("checkfs", ["checkfs", "-c", "/boot"])
	print("pass", n + 1, "checkfs", pid, time.strftime("%T"), flush=True); told = False; buf = b""
	while True:
		r = select.select([fd], [], [], 4)[0]
		if not r:
			if buf and not told: print("STALL", pid, "after", buf[-40:], flush=True); told = True
			continue
		try: d = os.read(fd, 4096)
		except OSError: break
		if not d: break
		buf += d; told = False
	os.waitpid(pid, 0)
	for l in buf.decode("latin1").replace("\r", "\n").split("\n"):
		if "could not" in l or "nodes checked" in l or "be freed" in l: print("  ", l.strip(), flush=True)
