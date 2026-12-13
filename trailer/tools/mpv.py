# mpv.py '<json command array>' ...   sends commands to IINA's mpv over the IPC socket
import socket,sys,json
s=socket.socket(socket.AF_UNIX); s.connect('/tmp/iina-trailer.sock'); s.settimeout(2)
f=s.makefile('r')
for i,c in enumerate(sys.argv[1:],1):
    s.sendall((json.dumps({"command":json.loads(c),"request_id":i})+"\n").encode())
    while True:
        r=json.loads(f.readline())
        if r.get("request_id")==i: print(r.get("error"),r.get("data")); break
