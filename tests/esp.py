"""A pretend ESP8266 with its Wi-Fi on, for the emulator: serve(files) -> the serial port's name. SPDX-License-Identifier: MIT
(.http goes wrong when Content-Length is the last header.)"""
import os, pty, re, threading, time, tty
log = []
def serve(files):                                       # {(host, path): bytes}
    m, s = pty.openpty(); tty.setraw(m); tty.setraw(s)
    def out(b):
        while b: b = b[os.write(m, b[:512]):]
    def run():
        buf = b''; host = ''
        while True:
            buf += os.read(m, 512)
            while b'\r\n' in buf:
                l, buf = buf.split(b'\r\n', 1); l = l.decode('latin-1').strip(); log.append(l); c = re.search(r'AT.*', l); c = c[0] if c else ''
                if c.startswith('AT+CIPSTART'): host = c.split('"')[3]; out(b'CONNECT\r\n\r\nOK\r\n' if any(h == host for h, _ in files) else b'DNS Fail\r\n\r\nERROR\r\n')
                elif c.startswith('AT+CIPSEND'):
                    n = int(c.split('=')[1].split(',')[-1]); out(b'\r\nOK\r\n> ')
                    while len(buf) < n: buf += os.read(m, 512)
                    q, buf = buf[:n].decode('latin-1'), buf[n:]; log.append(q); path = q.split(' ')[1]; d = files.get((host, path)); out(b'\r\nRecv %d bytes\r\n\r\nSEND OK\r\n' % n)
                    a = (b'HTTP/1.1 200 OK\r\nContent-Type: application/zip\r\nContent-Length: %d\r\nConnection: close\r\n\r\n' % len(d) + d) if d is not None else b'HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n'
                    for i in range(0, len(a), 1460): out(b'\r\n+IPD,%d:' % len(a[i:i + 1460]) + a[i:i + 1460])
                    out(b'CLOSED\r\n')
                elif c.startswith('AT+RST'): out(b'\r\nOK\r\nready\r\nWIFI CONNECTED\r\nWIFI GOT IP\r\n')
                elif c.startswith('AT'): out(b'\r\nOK\r\n')
    threading.Thread(target=run, daemon=True).start(); return os.ttyname(s)
