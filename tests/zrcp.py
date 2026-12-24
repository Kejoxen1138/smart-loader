import socket,time,sys
class Z:
    def __init__(s,port=10000):
        s.s=socket.create_connection(('127.0.0.1',port),timeout=10); s.s.settimeout(10); s.rd()
    def rd(s,t=1.0):
        s.s.settimeout(t); b=b''
        try:
            while True:
                d=s.s.recv(65536)
                if not d: break
                b+=d
                if b.rstrip().endswith(b'command>'): break
        except Exception: pass
        return b.decode('latin1')
    def cmd(s,c,t=3.0):
        s.s.sendall((c+'\n').encode()); return s.rd(t)
