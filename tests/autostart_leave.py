"""Autostart: the game must not start if a player leaves just as the countdown expires.

Usage: python3 autostart_leave.py <path to pokerth_dedicated_server>

Starts its own server (HOME=/tmp/pth-autostart, port 7234 has to be free), takes
about 25 seconds. Exit code 0 if everything passed."""
import glob, os, signal, socket, struct, subprocess, sys, time

BINARY, HOME, OUT, PORT = sys.argv[1], '/tmp/pth-autostart', '/tmp/pth-autostart.out', 7234
os.makedirs(HOME, exist_ok=True)
T0 = time.time()

def varint(n):
    out = b''
    while True:
        b, n = n & 127, n >> 7
        out += bytes([b | (128 if n else 0)])
        if not n: return out
def enc(fields):
    out = b''
    for k, v in fields:
        if isinstance(v, int): out += varint(k << 3) + varint(v)
        else: out += varint(k << 3 | 2) + varint(len(v)) + v
    return out
def dec(buf):
    i, res = 0, {}
    def rd():
        nonlocal i
        r = s = 0
        while True:
            b = buf[i]; i += 1
            r |= (b & 127) << s; s += 7
            if b < 128: return r
    while i < len(buf):
        key = rd(); wt = key & 7
        if wt == 0: v = rd()
        elif wt == 2:
            n = rd(); v = buf[i:i+n]; i += n
        else: raise ValueError(wt)
        res[key >> 3] = v
    return res

INIT, INITACK, JOINEX, JOINNEW, JOINACK, JOINFAIL, REMOVED, LEAVE, START, STARTACK, GAMESTART, ERROR = 2, 6, 21, 22, 24, 25, 29, 31, 36, 37, 38, 73

class Client:
    def __init__(self, n):
        self.name, self.buf, self.got = 'Guest%d' % n, b'', []
        end = time.time() + 15
        while True:
            try: self.s = socket.create_connection(('127.0.0.1', PORT), 5); break
            except OSError:
                if time.time() > end: sys.exit('no connection to the server')
                time.sleep(.2)
        self.send(INIT, [(1, enc([(1, 5), (2, 1)])), (2, 0x02020200), (5, 0), (6, self.name.encode())])
        self.expect(INITACK)
    def send(self, t, fields):
        d = enc([(1, t), (t + 1, enc(fields))])
        self.s.sendall(struct.pack('>I', len(d)) + d)
    def pump(self, wait):
        """Read everything that arrives within wait seconds."""
        end = time.time() + wait
        while True:
            left = end - time.time()
            self.s.settimeout(max(left, .001))
            try: d = self.s.recv(65536)
            except (TimeoutError, BlockingIOError): d = None
            if d == b'': sys.exit(self.name + ': disconnected by the server, last messages %s' % self.got[-3:])
            if d: self.buf += d
            while len(self.buf) >= 4:
                n = struct.unpack('>I', self.buf[:4])[0]
                if len(self.buf) < 4 + n: break
                m = dec(self.buf[4:4+n]); self.buf = self.buf[4+n:]
                self.got.append((m[1], dec(m.get(m[1] + 1, b'')) if m[1] in (INITACK, JOINACK, JOINFAIL, REMOVED, START, ERROR) else {}))
            if left <= 0: return
    def expect(self, t, timeout=5):
        end = time.time() + timeout
        while time.time() < end:
            self.pump(.05)
            for m in self.got:
                if m[0] == t: self.got.remove(m); return m[1]
                if m[0] in (JOINFAIL, ERROR): sys.exit('%s: error from the server %s' % (self.name, m))
        sys.exit('%s: message %d did not arrive, received: %s' % (self.name, t, self.got))
    def saw(self, t):
        self.pump(.05)
        return any(m[0] == t for m in self.got)

def pid():
    for f in glob.glob(HOME + '/**/pokerth.pid', recursive=True, include_hidden=True):
        t = open(f).read().strip()
        if t: return int(t)

def alive(p):
    # In a container nobody reaps ended processes, zombies count as ended.
    try:
        return open('/proc/%d/stat' % p).read().rsplit(')', 1)[1].split()[0] != 'Z'
    except OSError:
        return False

subprocess.run([BINARY, '-l', '2'], env=dict(os.environ, HOME=HOME), stdout=open(OUT, 'w'), stderr=subprocess.STDOUT, timeout=30)
bad = 0
def check(ok, text):
    global bad
    bad += not ok
    print('%-6s %5.1fs %s' % ('OK' if ok else 'FAILED', time.time() - T0, text), flush=True)

try:
    a, b, c = Client(101), Client(102), Client(103)
    server = pid()
    info = enc([(1, b'autostart'), (2, 1), (3, 3), (4, 1), (5, 10), (7, 1), (9, 5), (10, 7), (11, 20), (12, 10), (13, 3000)])
    a.send(JOINNEW, [(1, info)])
    gid = a.expect(JOINACK)[1]
    b.send(JOINEX, [(1, gid)]); b.expect(JOINACK)
    def join(x): x.send(JOINEX, [(1, gid)]); x.expect(JOINACK); return time.time()

    t = join(c)
    time.sleep(3)
    c.send(LEAVE, [(1, gid)]); c.expect(REMOVED)
    time.sleep(max(0, t + 7.5 - time.time()))
    check(not a.saw(START) and not b.saw(START), 'player leaves during the countdown: no start')

    # Stop the server right before the countdown expires, so that the leave
    # request and the timer are both pending when it continues.
    t = join(c)
    time.sleep(max(0, t + 5 - time.time()))
    check(not a.saw(START), 'countdown still running')
    os.kill(server, signal.SIGSTOP)
    c.send(LEAVE, [(1, gid)])
    time.sleep(max(0, t + 7 - time.time()))
    os.kill(server, signal.SIGCONT)
    c.expect(REMOVED)
    time.sleep(1)
    started = a.saw(START) or b.saw(START)
    check(not started, 'player leaves just as the countdown expires: no start')

    if not started:
        t = join(c)
        for x in (a, b, c):
            x.expect(START, 8)
        check(5.5 < time.time() - t < 7.5, 'seat taken again: start after a full countdown')
        for x in (a, b, c): x.send(STARTACK, [(1, gid)])
        for x in (a, b, c): x.expect(GAMESTART)
        check(True, 'game runs with all three players')
finally:
    p = pid()
    if p:
        os.kill(p, signal.SIGCONT); os.kill(p, signal.SIGTERM)
        # Another test may need the same ports.
        end = time.time() + 20
        while alive(p) and time.time() < end:
            time.sleep(.2)
        if alive(p):
            os.kill(p, signal.SIGKILL); time.sleep(1)
    for f in [OUT] + glob.glob(HOME + '/**/server_messages.log*', recursive=True, include_hidden=True):
        for l in open(f, errors='replace'):
            if 'no longer full' in l: print('log:   ', l.strip())
sys.exit(1 if bad else 0)
