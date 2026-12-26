"""PROTOTYPE for issue #19, throwaway: stands in for the bridge. A DSU server that behaves like Toffee v0.2.2:
one pad, about 180 messages a second, and a client is dropped 5 s after its last request (dsu_server.cpp)."""
import socket, struct, threading, time, zlib

BITS = dict(minus=0x1, l3=0x2, r3=0x4, plus=0x8, up=0x10, right=0x20, down=0x40, left=0x80,
            zl=0x100, zr=0x200, l=0x400, r=0x800, x=0x1000, a=0x2000, b=0x4000, y=0x8000)

class Bridge:
    def __init__(self, port, rate=180):
        self.buttons, self.home, self.stick = 0, 0, (128, 128)
        self.clients, self.gone, self.log = {}, [], []
        self.s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.s.bind(("127.0.0.1", port)); self.s.settimeout(0.2); self.rate = rate
        try: self.s.ioctl(0x9800000C, False)
        except Exception: pass
        for f in (self._receive, self._send): threading.Thread(target=f, daemon=True).start()

    @staticmethod
    def _frame(kind, body):
        d = bytearray(struct.pack("<4sHHII I", b"DSUS", 1001, len(body) + 4, 0, 1, kind) + body)
        d[8:12] = struct.pack("<I", zlib.crc32(bytes(d))); return bytes(d)

    @staticmethod
    def _slot(slot):
        on = slot == 0
        return struct.pack("<BBBB6sB", slot, 2 * on, 2 * on, 2 * on, b"TOFFEE" if on else bytes(6), 5 * on)

    def _receive(self):
        while True:
            try: d, who = self.s.recvfrom(200)
            except socket.timeout: continue
            except OSError: time.sleep(0.05); continue
            if len(d) < 20 or d[:4] != b"DSUC": continue
            kind = struct.unpack_from("<I", d, 16)[0]
            if kind == 0x100000: self.s.sendto(self._frame(kind, struct.pack("<H", 1001)), who)
            elif kind == 0x100001:
                for i in d[24:24 + min(4, struct.unpack_from("<i", d, 20)[0])]: self.s.sendto(self._frame(kind, self._slot(i) + b"\0"), who)
            elif kind == 0x100002:
                if who not in self.clients: self.log.append((time.time(), "client", who[1]))
                self.clients[who] = time.time()

    def _send(self):
        n = 0; due = time.perf_counter()
        while True:
            n += 1; b = self.buttons
            body = self._slot(0) + struct.pack("<BI", 1, n) + struct.pack("<BBBB", b & 255, b >> 8, self.home, 0) + bytes([*self.stick, 128, 128])
            body += bytes(24) + struct.pack("<Q", int(time.time() * 1e6)) + struct.pack("<6f", 0, -1, 0, 0, 0, 0)
            for who, seen in list(self.clients.items()):
                if time.time() - seen > 5:
                    del self.clients[who]; self.log.append((time.time(), "dropped", who[1])); continue
                try: self.s.sendto(self._frame(0x100002, body), who)
                except OSError: pass
            due += 1 / self.rate
            time.sleep(max(0, due - time.perf_counter()))

    def tap(self, name, held=0.12, after=0.3):
        if name == "home": self.home = 1
        else: self.buttons |= BITS[name]
        time.sleep(held)
        if name == "home": self.home = 0
        else: self.buttons &= ~BITS[name]
        time.sleep(after)
