"""Test page server: each request to /slow waits 8 s before answering, any
other path answers at once. Every request is logged with a counter, so a
reload shows up as a new line."""
import http.server, sys, time

count = 0

class Handler(http.server.BaseHTTPRequestHandler):
	def do_GET(self):
		global count
		count += 1
		n = count
		print(f"request {n} {self.path} {time.strftime('%H:%M:%S')}", flush=True)
		if self.path.startswith("/slow"):
			time.sleep(8)
		body = (f"<html><head><title>reload test</title></head><body>"
			f"<h1>request {n}</h1><p>{self.path}</p></body></html>").encode()
		self.send_response(200)
		self.send_header("Content-Type", "text/html")
		self.send_header("Content-Length", str(len(body)))
		self.send_header("Cache-Control", "no-store")
		self.end_headers()
		self.wfile.write(body)

	def log_message(self, *args):
		pass

http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
