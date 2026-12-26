"""PROTOTYPE for issue #19, throwaway: what happened around each pause. usage: analyse.py <out folder>"""
import sys, datetime as D
sys.stdout.reconfigure(encoding="utf-8")
o = sys.argv[1]; day = D.date.today()
rows = lambda n: [l.strip().split(",") for l in open(f"{o}/{n}.csv") if l.count(",") >= 2 and l.endswith("\n")]
fps = [(float(a), int(b), float(c)) for a, b, c in rows("fps")]; au = [(float(r[0]), int(r[1]), int(r[2]), int(r[3])) for r in rows("audio")]
pad = [(float(a), int(b), int(c, 16)) for a, b, c in rows("pad")]
def stamp(l): return D.datetime.combine(day, D.time.fromisoformat(l[:12])).timestamp()
ls = open(f"{o}/proto.log", encoding="utf-8").read().split("\n")
P = [(stamp(l), l) for l in ls if "PAUSE" in l]; W = [(stamp(l), l) for l in ls if "WEITER" in l]
def rate(a, b):
    x = [f for f in fps if a <= f[0] <= b]; return (x[-1][1] - x[0][1]) / (x[-1][0] - x[0][0]) if len(x) > 1 and x[-1][0] > x[0][0] else float("nan")
def loud(a, b): return [x[3] for x in au if a <= x[0] <= b]
for (p, pl), (w, wl) in zip(P, W):
    first = next((f for f in fps if f[0] > w - 0.05), None); base = [f for f in fps if f[0] < p]
    moving = next((f[0] for f in fps if f[0] > w - 0.05 and first and f[1] > base[-1][1] + 2), None)
    q = loud(p + 0.4, w - 0.2)
    print(f"\n{wl[13:]}")
    print(f"  fps before {rate(p - 3, p):.1f} | in the pause {rate(p + 0.3, w - 0.3):.1f} | first answer {first and first[0] - w:.2f} s, picture moves {moving and moving - w:.2f} s after | 0-1 s {rate(w, w + 1):.1f}, 1-3 s {rate(w + 1, w + 3):.1f}, 3-6 s {rate(w + 3, w + 6):.1f}")
    print(f"  sound peak before {max(loud(p - 3, p), default=None)} | pause: loudest {max(q, default=None)}, loud blocks {sum(x > 0 for x in q)} of {len(q)}, last sound {max((x[0] - p for x in au if p <= x[0] < w - 0.1 and x[3] > 0), default=0):.2f} s after freezing | back after {next((x[0] - w for x in au if x[0] > w and x[3] > 0), float('nan')):.2f} s, peak after {max(loud(w, w + 4), default=None)}")
    print("  buttons the game saw from 1 s before the end of the pause:", [(round(t - w, 3), hex(b)) for t, n, b in pad if w - 1 <= t <= w + 3] or "none")
