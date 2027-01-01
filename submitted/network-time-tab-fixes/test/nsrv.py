# nsrv.py MODE [seconds]: time server on 127.0.0.1:123 for the tests. Answers 2027-06-01 00:00:00 UTC (+0.75 s for "half").
import socket,struct,sys,time
mode=sys.argv[1]; wait=float(sys.argv[2]) if len(sys.argv)>2 else 0
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind(("127.0.0.1",123)); s.settimeout(60)
def answer(d,sec=1811808000,fr=0,b=0x24,st=2,org=None,ref=b"TEST"):
	sec+=2208988800; t=struct.pack(">II",sec,fr)
	return bytes([b,st,6,0xEC])+b"\0"*8+ref+t+(d[40:48] if org is None else org)+t*2
n=0
while True:
	try: d,a=s.recvfrom(512)
	except socket.timeout: break
	n+=1; print("request",n,flush=True)
	if mode=="silent": continue
	time.sleep(wait)
	if mode=="good": s.sendto(answer(d),a)
	if mode=="half": s.sendto(answer(d,fr=0xC0000000),a)
	if mode=="short": s.sendto(answer(d)[:20],a)
	if mode not in ("good",): break
