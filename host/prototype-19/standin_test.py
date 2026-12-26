"""PROTOTYPE for issue #19, throwaway: the whole chain without Lichii. usage: standin_test.py <folder> <pause seconds>"""
import base64, os, struct, subprocess, sys, time, zlib
from bridge_sim import Bridge
here, out, pause = os.path.dirname(os.path.abspath(__file__)), sys.argv[1], float(sys.argv[2])
extra = sys.argv[3:]
exe = os.path.join(out, "standin19.exe")
if not os.path.exists(exe):
    subprocess.run(["powershell", "-NoProfile", "-Command", f"Add-Type -Path '{here}/StandIn.cs' -OutputAssembly '{exe}' -OutputType WindowsApplication -ReferencedAssemblies System.Windows.Forms,System.Drawing"], check=True)
d = bytearray(struct.pack("<4sHHIII", b"DSUC", 1001, 12, 0, 77, 0x100002) + bytes(8)); d[8:12] = struct.pack("<I", zlib.crc32(bytes(d)))
b = Bridge(26791)
log, plog = os.path.join(out, "standin.log"), os.path.join(out, "proto.log")
if os.path.exists(plog): os.remove(plog)
game = subprocess.Popen([exe, "26791", log, base64.b64encode(bytes(d)).decode(), "2700", "1500"])
proto = subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", f"{here}/Start-FreezePrototype.ps1", "-DsuServer", "127.0.0.1:26791", "-ProcessName", "standin19", "-LogPath", plog, "-ExitWithGame", *extra], stdout=subprocess.DEVNULL)
try:
    time.sleep(6)
    b.tap("home"); time.sleep(0.6)
    for _ in range(3): b.tap("a")
    time.sleep(max(0, pause - 2)); b.tap("home"); time.sleep(3)
finally:
    game.kill(); proto.wait(10)
sys.stdout.reconfigure(encoding="utf-8"); print(open(plog, encoding="utf-8").read()); print(open(log).read()); print([(round(t % 1000, 2), *r) for t, *r in b.log])
