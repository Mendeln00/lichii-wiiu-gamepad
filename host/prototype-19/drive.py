"""PROTOTYPE for issue #19, throwaway: plays an isolated eden-cli against the simulated bridge and measures a pause.
usage: drive.py <run folder> <game> <out folder>   then append lines to <out>/cmd.txt:
  tap a [n] | home | hold <buttons> <s> | sleep <s> | shot <name> | screen <name> | find | mark <text> | fast on|off | quit
Ends at once when the real watcher starts a game (GamePad switched on) or another Lichii runs."""
import json, os, socket, struct, subprocess, sys, threading, time, base64
from bridge_sim import Bridge, BITS
import ctypes; ctypes.windll.user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
RUN, GAME, OUT = sys.argv[1:4]; PORT, DBG = 26790, 26793
HERE = os.path.dirname(os.path.abspath(__file__)); EXE = f"{RUN}/eden-cli-p19.exe"
os.makedirs(OUT, exist_ok=True); t0 = time.time()
logf = open(f"{OUT}/drive.log", "w", encoding="utf-8")
def say(*x):
    print(f"[{time.time() - t0:7.2f}]", *x, file=logf, flush=True)

class Debug:
    def __init__(self): self.c = None; self.n = 0; self.lock = threading.Lock()
    def __call__(self, method, timeout=8, **params):
        with self.lock:
            try:
                if not self.c: self.c = socket.create_connection(("127.0.0.1", DBG), 1); self.f = self.c.makefile("rb")
                self.c.settimeout(timeout); self.n += 1
                self.c.sendall((json.dumps(dict(id=self.n, method=method, params=params)) + "\n").encode())
                while True:
                    r = json.loads(self.f.readline())
                    if r.get("id") == self.n: return r.get("result") or r
            except (OSError, ValueError) as e: self.c = None; return {"error": repr(e)}

bridge = Bridge(PORT); status, mem = Debug(), Debug()
env = {k: v for k, v in os.environ.items() if not k.startswith("EDEN_")}
env.update(EDEN_NX2_DEBUG_SERVER=f"127.0.0.1:{DBG}", SDL_WINDOW_ACTIVATE_WHEN_SHOWN="0", SDL_WINDOW_ACTIVATE_WHEN_RAISED="0")
stop_audio = f"{OUT}/audio.stop"
for f in (stop_audio, f"{OUT}/proto.log"):
    if os.path.exists(f): os.remove(f)
ps = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File"]
audio = subprocess.Popen([*ps, f"{HERE}/capture_audio.ps1", "-Device", "Lautsprecher (FxSound Audio Enhancer)", "-Csv", f"{OUT}/audio.csv", "-StopFile", stop_audio], stdout=subprocess.DEVNULL, stderr=logf)
proto = subprocess.Popen([*ps, f"{HERE}/Start-FreezePrototype.ps1", "-DsuServer", f"127.0.0.1:{PORT}", "-ProcessName", "eden-cli-p19", "-LogPath", f"{OUT}/proto.log", "-ExitWithGame", *sys.argv[4:]], stdout=subprocess.DEVNULL, stderr=logf)
game = subprocess.Popen([EXE, "--display", "1", "--config", f"{RUN}/p19.ini", "-f", "-g", GAME], env=env, cwd=RUN, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
say("eden-cli pid", game.pid)

def guard():
    wl = os.path.expandvars(r"%LOCALAPPDATA%\LichiiGamepad\watcher.log"); size = os.path.getsize(wl)
    while game.poll() is None:
        time.sleep(0.25)
        new = open(wl, "rb").read()[size:].decode("utf-8", "replace")
        if "GamePad ready" in new or "GamePad bereit" in new:
            say("GUARD: the real GamePad is on, giving way"); game.kill(); os._exit(3)
threading.Thread(target=guard, daemon=True).start()

presents = open(f"{OUT}/fps.csv", "w")
def poll_status():
    while game.poll() is None:
        a = time.time(); r = status("status", fps_window_ms=0)
        if "presents" in r: presents.write(f"{time.time():.3f},{r['presents']},{time.time() - a:.3f}\n"); presents.flush()
        time.sleep(0.05)
threading.Thread(target=poll_status, daemon=True).start()

lifo = {"base": None}; samples = open(f"{OUT}/pad.csv", "w")
def poll_pad():
    last = 0; prev = 0
    while game.poll() is None:
        if not lifo["base"]: time.sleep(0.2); continue
        r = mem("read_memory", address=hex(lifo["base"]), size=17 * 0x30)
        h = r.get("hex") or r.get("data")
        if not h: time.sleep(0.01); continue
        raw = bytes.fromhex(h.replace(" ", ""))
        es = sorted(struct.unpack_from("<qqQ", raw, i * 0x30) for i in range(17))
        for _, n, b in es:
            if n > last:
                last = n
                if b != prev: samples.write(f"{time.time():.4f},{n},{b:x}\n"); samples.flush(); prev = b
def find():
    bridge.buttons = sum(BITS[k] for k in ("zl", "zr", "minus", "l3", "r3")); time.sleep(0.6)
    pattern = struct.pack("<Q", 0x100 | 0x200 | 0x800 | 0x10 | 0x20).hex()
    hits = []
    r = mem("search_memory", timeout=30, pattern=pattern, regions="all", budget_ms=10000, max_hits=256)
    hits = [int(h, 16) for h in r.get("hits", r.get("addresses", []))]
    bridge.buttons = 0; hs = set(hits)
    runs = [h for h in hits if h - 0x30 not in hs and all(h + i * 0x30 in hs for i in range(16))]
    say("find:", len(hits), "hits, complete", r.get("complete"), "runs", [hex(x) for x in runs], str(r)[:200] if not hits else "")
    if runs: lifo["base"] = runs[0] - 0x10
    time.sleep(0.5)
threading.Thread(target=poll_pad, daemon=True).start()

def shot(name):
    r = status("screenshot", height=360)
    p = r.get("png") or r.get("data") or r.get("png_base64")
    if p: open(f"{OUT}/{name}.png", "wb").write(base64.b64decode(p))
    say("shot", name, "ok" if p else str(r)[:200])
def screen(name):
    from PIL import ImageGrab
    im = ImageGrab.grab(bbox=(2560, 1440, 3840, 2160), all_screens=True); im.thumbnail((640, 360)); im.save(f"{OUT}/{name}-screen.png"); say("screen", name)

cmds = f"{OUT}/cmd.txt"; done = 0
if not os.path.exists(cmds): open(cmds, "w").close()
try:
    while game.poll() is None:
        lines = open(cmds, encoding="utf-8").read().split("\n")[:-1]
        if done >= len(lines): time.sleep(0.05); continue
        c = lines[done].split(); done += 1; say(">", *c)
        if c[0] == "quit": break
        elif c[0] == "tap": [bridge.tap(c[1], after=0.35) for _ in range(int(c[2]) if len(c) > 2 else 1)]
        elif c[0] == "home": bridge.tap("home", held=0.12, after=0.05)
        elif c[0] == "hold": bridge.buttons = sum(BITS[k] for k in c[1].split("+")); time.sleep(float(c[2])); bridge.buttons = 0
        elif c[0] == "stick": bridge.stick = (int(c[1]), int(c[2])); time.sleep(float(c[3])); bridge.stick = (128, 128)
        elif c[0] == "sleep": time.sleep(float(c[1]))
        elif c[0] == "shot": shot(c[1])
        elif c[0] == "screen": screen(c[1])
        elif c[0] == "find": find()
        elif c[0] == "killproto": proto.kill(); say("prototype killed, frozen game should run again")
        elif c[0] == "fast": say(status("speed_limit", on=c[1] != "on"))
        elif c[0] == "ready":
            while "presents" not in status("status", fps_window_ms=0) and game.poll() is None: time.sleep(0.3)
        say("done", *c)
finally:
    say("game exit code before quit:", game.poll())
    if game.poll() is None:
        subprocess.run(["taskkill", "/PID", str(game.pid)], capture_output=True)
        try: game.wait(20)
        except subprocess.TimeoutExpired: game.kill(); say("had to kill it")
    open(stop_audio, "w").close(); say("exit", game.returncode); proto.wait(15)
