"""PROTOTYPE for issue #19, throwaway: the watcher dies while the game is frozen. usage: crash_test.py <folder> <port> [-ForceSuspend]"""
import base64, os, shutil, struct, subprocess, sys, time, zlib
from bridge_sim import Bridge
here, out, port = os.path.dirname(os.path.abspath(__file__)), sys.argv[1], int(sys.argv[2])
name = f"standin{port}"; exe = os.path.join(out, name + ".exe"); shutil.copy(os.path.join(out, "standin19.exe"), exe)
d = bytearray(struct.pack("<4sHHIII", b"DSUC", 1001, 12, 0, 77, 0x100002) + bytes(8)); d[8:12] = struct.pack("<I", zlib.crc32(bytes(d)))
b = Bridge(port); log, plog = f"{out}/{name}.log", f"{out}/{name}-proto.log"
if os.path.exists(plog): os.remove(plog)
game = subprocess.Popen([exe, str(port), log, base64.b64encode(bytes(d)).decode(), "2700", "1500"])
proto = subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", f"{here}/Start-FreezePrototype.ps1", "-DsuServer", f"127.0.0.1:{port}", "-ProcessName", name, "-LogPath", plog, *sys.argv[3:]], stdout=subprocess.DEVNULL)
try:
    time.sleep(7); b.tap("home"); time.sleep(3)
    print(open(plog, encoding="utf-8").read().split("\n")[1][13:]); n = len(open(log).read()); proto.kill(); proto.wait(); killed = time.time(); time.sleep(2.5)
    new = open(log).read()[n:]
    print(name, "after the watcher died:", "game RUNS again:" if new else "game stays FROZEN", new.strip().split("\n")[:1])
finally: game.kill()
