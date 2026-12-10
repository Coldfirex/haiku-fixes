# ftpfake.py <mode> [port]: a fake FTP server for ccupload (one connection).
#   multiline-close: "220-" first line of a multi-line greeting, then close
#   short-close:     "22" (shorter than a reply code), then close
#   multiline-ok:    a normal multi-line greeting, then as drop-after-stor
#   drop-after-stor: log in, CWD, PASV, then close the control connection
#                    when STOR arrives, without any reply
import socket, sys
mode = sys.argv[1]
port = int(sys.argv[2]) if len(sys.argv) > 2 else 21
srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("127.0.0.1", port)); srv.listen(1)
c, _ = srv.accept(); f = c.makefile("rb")
def send(s): c.sendall((s + "\r\n").encode())
if mode == "multiline-close":
    send("220-Welcome"); c.close(); sys.exit(0)
if mode == "short-close":
    send("22"); c.close(); sys.exit(0)
if mode == "multiline-ok":
    send("220-Welcome"); send("second line"); send("220 ready")
else:
    send("220 ready")
data = None
while True:
    line = f.readline().decode().strip()
    if not line: break
    cmd = line.split(" ")[0].upper()
    print("got:", "PASS ***" if cmd == "PASS" else line, flush=True)
    if cmd == "USER": send("331 password")
    elif cmd == "PASS": send("230 logged in")
    elif cmd == "CWD": send("250 ok")
    elif cmd == "TYPE": send("200 ok")
    elif cmd == "PASV":
        data = socket.socket(); data.bind(("127.0.0.1", 0)); data.listen(1)
        p = data.getsockname()[1]
        send("227 Entering Passive Mode (127,0,0,1,%d,%d)" % (p >> 8, p & 255))
    elif cmd == "STOR":
        c.close(); print("closed the control connection at STOR", flush=True); break
    else: send("500 ?")
