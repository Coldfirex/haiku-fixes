#!/usr/bin/env python3
"""spserve.py <Speedometer dir> <result dir>: serves a local copy of Speedometer 3.1
on 127.0.0.1:8031. The tests are served unchanged; index.html gets one more
script that reports errors, progress and the final result every 5 s."""
import http.server, json, os, sys, time
ROOT, OUT = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
REPORT = b"""<script>
(function () {
	function send(kind, data) {
		var x = new XMLHttpRequest();
		x.open("POST", "/__report/" + kind, true);
		x.send(typeof data === "string" ? data : JSON.stringify(data));
	}
	window.addEventListener("error", function (e) { send("error", String(e.message) + " " + e.filename + ":" + e.lineno); }, true);
	window.addEventListener("unhandledrejection", function (e) { send("error", "rejection: " + e.reason); });
	send("start", { ua: navigator.userAgent, w: innerWidth, h: innerHeight });
	var done = false;
	setInterval(function () {
		if (done) return;
		var c = window.benchmarkClient, l = document.getElementById("info-label"), p = document.getElementById("info-progress");
		var m = c && c.metrics, s = m && m.Score;
		if (location.hash === "#summary" || location.hash === "#details") {
			done = true;
			send("result", { hash: location.hash, score: s ? { mean: s.mean, delta: s.delta, values: s.values } : null,
				metrics: m ? Object.values(m).filter(function (i) { return i.name.indexOf("Iteration-") !== 0; })
					.map(function (i) { return { name: i.name, unit: i.unit, mean: i.mean, values: i.values }; }) : null });
		} else
			send("progress", location.hash + " " + (l ? l.textContent : "") + " " + (p ? p.textContent : ""));
	}, 5000);
})();
</script>
"""
class H(http.server.SimpleHTTPRequestHandler):
	def __init__(self, *a, **k): super().__init__(*a, directory=ROOT, **k)
	def log_message(self, *a): pass
	def do_GET(self):
		if self.path.split("?")[0] not in ("/", "/index.html"): return super().do_GET()
		b = open(os.path.join(ROOT, "index.html"), "rb").read().replace(b"<head>", b"<head>" + REPORT, 1)
		self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8")
		self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
	def do_POST(self):
		d = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8", "replace")
		kind = self.path.rsplit("/", 1)[-1]
		with open(os.path.join(OUT, "log.txt"), "a") as f: f.write("%s %s %s\n" % (time.strftime("%H:%M:%S"), kind, d[:400]))
		if kind == "result":
			with open(os.path.join(OUT, "result.json"), "w") as f: f.write(d)
		self.send_response(204); self.end_headers()
http.server.ThreadingHTTPServer(("127.0.0.1", 8031), H).serve_forever()
