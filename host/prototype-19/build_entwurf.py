"""PROTOTYPE for issue 19: fill auswahl-entwurf.html with the games of this PC.

Reads the game profiles and the cover images that Lichii keeps in its game list
cache. Both are only read. The result holds game names and covers, so write it to
local/ and never commit it.

    python build_entwurf.py <output.html>
"""
import base64
import json
import os
import re
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
here = Path(__file__).parent
profiles = json.loads(
    Path(os.environ["LOCALAPPDATA"], "LichiiGamepad", "game-profiles.json").read_text(encoding="utf-8-sig")
)["profiles"]
cache = Path(os.environ["APPDATA"], "lichii", "cache")
scan = (cache / "game_list" / "scan.v1").read_bytes()
launched = json.loads((cache / "launched.json").read_text(encoding="utf-8"))

# Each entry of the cache names the file first (UTF-16 BE) and holds the cover after it.
# The name is in the file more than once: the entry is the match right before a cover.
starts = [m.start() for m in re.finditer(b"\xff\xd8\xff", scan)]
games = []
for profile in profiles:
    path = re.escape(("/" + profile["name"]).encode("utf-16-be"))
    pairs = [(m.start(), s) for m in re.finditer(path, scan) for s in starts if 0 < s - m.start() < 700]
    start = pairs[0][1] if pairs else None
    image, last = None, 0
    if start is not None:
        size = int.from_bytes(scan[start - 4:start], "big")
        jpeg = scan[start:start + size]
        if jpeg.endswith(b"\xff\xd9"):
            image = "data:image/jpeg;base64," + base64.b64encode(jpeg).decode()
        # The title ID in the file name can be wrong, the one in the cache is not.
        last = max((v["timestamp"] for k, v in launched.items() if bytes.fromhex(k) in scan[start - 900:start]), default=0)
    name = re.sub(r"\s*\[.*$", "", profile["name"])
    games.append({"name": name, "last": last, **({"img": image} if image else {})})

games.sort(key=lambda g: (-g["last"], g["name"].lower()))
page = (here / "auswahl-entwurf.html").read_text(encoding="utf-8")
marker = "/*DATA*/null"
assert page.count(marker) == 1
data = json.dumps(games, ensure_ascii=False).replace("</", "<\\/")
Path(sys.argv[1]).write_text(page.replace(marker, data), encoding="utf-8")
print(len(games), "Spiele,", sum("img" in g for g in games), "mit Bild,", sum(g["last"] > 0 for g in games), "schon gespielt")
