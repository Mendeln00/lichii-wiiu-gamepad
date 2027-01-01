"""Reads the latency of the GamePad from a phone video (issue #190).

Show-LatencyFlash.ps1 flashes a field on the main display and on the GamePad at the same moments.
This script finds both fields in the video, measures when each one changes, and prints how much
later the GamePad does. The field that is later is taken for the GamePad.

    python toffee_latency_video.py stage1.mp4 stageD.mp4

What it measures is GamePad minus monitor, so the monitor's own delay is missing from the number.
Between two builds, filmed on the same monitor, that cancels out.

Keep the phone still, in landscape, with both fields at the same height in the picture: a phone reads
its sensor line by line, so a field further down is filmed up to some 15 ms later. 60 pictures per
second are enough, the mean over many flashes is finer than one picture. Slow motion works too: the
schedule of the flashes tells how much the video was slowed down.

Needs numpy and ffmpeg (from PATH).
"""

import argparse
import json
import subprocess
import sys

import numpy as np

# The same list as in Show-LatencyFlash.ps1, in ms.
SCHEDULE = [600, 910, 480, 770, 1030, 540, 850, 690, 450, 980, 730, 570, 1050, 640, 890, 510,
            800, 460, 940, 660, 1010, 590, 750, 870, 490, 960, 620, 820, 530, 1000, 710, 780]
WIDTH = 320
BLOCK = 4
SLOWDOWNS = (1, 2, 4, 8, 16)
MAX_LAG = 0.42  # s, below the shortest interval
STEP = 1 / 60  # s, for the search


def read_video(path):
    """Grey pictures averaged over blocks, and the time of each picture in s."""
    probe = json.loads(subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
         "stream=width,height:stream_side_data=rotation:frame=pts_time", "-of", "json", path],
        capture_output=True, text=True, check=True).stdout)
    times = np.array([float(f["pts_time"]) for f in probe["frames"] if "pts_time" in f])
    stream = probe["streams"][0]
    w, h = stream["width"], stream["height"]
    if any(abs(int(s.get("rotation", 0))) % 180 == 90 for s in stream.get("side_data_list", [])):
        w, h = h, w
    height = max(BLOCK, round(WIDTH * h / w / BLOCK) * BLOCK)
    process = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-i", path, "-map", "0:v:0", "-vf", f"scale={WIDTH}:{height}:flags=area,format=gray",
         "-fps_mode", "passthrough", "-f", "rawvideo", "-"], stdout=subprocess.PIPE)
    pictures = []
    while len(raw := process.stdout.read(WIDTH * height)) == WIDTH * height:
        picture = np.frombuffer(raw, np.uint8).reshape(height // BLOCK, BLOCK, WIDTH // BLOCK, BLOCK)
        pictures.append(picture.mean(axis=(1, 3), dtype=np.float32))
    if process.wait() or not pictures:
        raise ValueError("ffmpeg cannot read the video")
    count = min(len(pictures), len(times))
    order = np.argsort(times[:count], kind="stable")
    return np.array(pictures[:count]), times[:count][order]


def plan_edges(until):
    """Moments of the changes in the plan up to a time in s, the first one turns white."""
    intervals = np.resize(np.array(SCHEDULE) / 1000, int(until / min(SCHEDULE) * 1000) + len(SCHEDULE))
    edges = np.cumsum(intervals)
    return edges[edges < until]


def find_fields(pictures, times):
    """The two areas that follow the plan, as (signal, row, column, blocks, place in the plan in s).

    Every block is compared with the plan at every place in it. That works with pictures the phone left
    out and while it adjusts the exposure. The monitor also lights up its surroundings, so the second
    field is the largest area that is later or earlier than the first.
    """
    count, rows, columns = pictures.shape
    cycle = sum(SCHEDULE) / 1000
    length, period = round((times[-1] - times[0]) / STEP) + 1, round(cycle / STEP)
    if length * STEP < 8:
        return None
    grid = times[0] + np.arange(length) * STEP
    nearest = np.clip(np.searchsorted(times, grid), 1, count - 1)
    nearest -= (grid - times[nearest - 1]) < (times[nearest] - grid)
    there = np.abs(times[nearest] - grid) < 2.5 * max(STEP, float(np.median(np.diff(times))))
    signal = pictures.reshape(count, -1)[nearest]
    signal = (signal - signal[there].mean(axis=0)) * there[:, None]
    plan = np.searchsorted(plan_edges(length * STEP + cycle + 1), np.arange(length + period) * STEP, side="right") % 2
    plan = plan * 2.0 - 1
    size = 2 ** int(np.ceil(np.log2(2 * length + period)))
    match = np.fft.irfft(np.fft.rfft(plan, size)[:, None] * np.conj(np.fft.rfft(signal, size, axis=0)), size, axis=0)[:period]
    alike = match / np.maximum(np.linalg.norm(signal, axis=0) * np.sqrt(there.sum()), 1e-6)
    place = alike.argmax(axis=0).reshape(rows, columns)
    flat = pictures.reshape(count, -1)
    spread = np.percentile(flat, 95, axis=0) - np.percentile(flat, 5, axis=0)
    good = ((alike.max(axis=0) > 0.75) & (spread > 12)).reshape(rows, columns)

    def apart(a, b):
        return abs((a - b + period / 2) % period - period / 2) * STEP

    seen, areas = np.zeros_like(good), []
    for row, column in zip(*np.nonzero(good)):
        if seen[row, column]:
            continue
        stack, area = [(row, column)], []
        seen[row, column] = True
        while stack:
            y, x = stack.pop()
            area.append((y, x))
            for v, u in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                # Fields that touch in the picture still differ in their delay.
                if 0 <= v < rows and 0 <= u < columns and good[v, u] and not seen[v, u] \
                        and apart(place[v, u], place[y, x]) <= 0.03:
                    seen[v, u] = True
                    stack.append((v, u))
        if len(area) >= 6:
            y, x = np.array(area).T
            areas.append((len(area), float(np.median(place[y, x])), y, x))
    areas.sort(key=lambda area: -area[0])
    others = [area for area in areas[1:] if 0.025 < apart(area[1], areas[0][1]) < MAX_LAG]
    if not others:
        return None
    return [(pictures[:, y, x].mean(axis=1), float(y.mean()) / rows, float(x.mean()) / columns, blocks, at * STEP)
            for blocks, at, y, x in (areas[0], others[0])]


def find_edges(signal, times, place):
    """Number in the plan -> (moment of the change, turns white). Without those the phone left out."""
    edges = {}
    step = float(np.median(np.diff(times)))
    plan = plan_edges(times[-1] - times[0] + place + 1)
    for number, planned in enumerate(plan):
        at = times[0] + planned - place
        white = number % 2 == 0
        before = signal[(times > at - 0.2) & (times < at - 0.06)]
        after = signal[(times > at + 0.06) & (times < at + 0.2)]
        near = np.nonzero((times > at - 0.12) & (times < at + 0.12))[0]
        if len(before) < 2 or len(after) < 2 or len(near) < 4:
            continue
        low, high = np.median(before), np.median(after)
        if (high > low) != white or abs(high - low) < 8:
            continue
        level, sign = (low + high) / 2, 1 if white else -1
        part = (signal[near] - level) * sign
        crossings = np.nonzero((part[:-1] < 0) & (part[1:] >= 0))[0]
        if len(crossings) != 1:
            continue
        i = near[crossings[0]]
        if times[i + 1] - times[i] > 1.5 * step:
            continue  # a picture is missing right here
        share = (level - signal[i]) / (signal[i + 1] - signal[i])
        edges[number] = (times[i] + share * (times[i + 1] - times[i]), white)
    return edges


def measure(path):
    pictures, seen_at = read_video(path)
    fields = None
    for slowdown in SLOWDOWNS:
        times = seen_at / slowdown
        fields = find_fields(pictures, times)
        if fields:
            break
    if not fields:
        raise ValueError("the two flashing fields are not in the video, or too short (at least 8 s, phone still)")
    cycle = len(SCHEDULE)
    edges = [find_edges(field[0], times, field[4]) for field in fields]
    # Both count from the start of the plan, one of them may already be in its next round.
    shift = cycle * round((fields[0][4] - fields[1][4]) / (sum(SCHEDULE) / 1000))
    delays, signs = [], []
    for number, (moment, white) in edges[0].items():
        if number - shift in edges[1]:
            delays.append((edges[1][number - shift][0] - moment) * 1000)
            signs.append(white)
    if len(delays) < 6:
        raise ValueError("too few flashes in the video")
    delays, signs = np.array(delays), np.array(signs)
    first, second = fields
    if np.median(delays) < 0:
        delays, first, second = -delays, second, first
    middle = np.median(delays)
    good = np.abs(delays - middle) < 100
    return {
        "video": path, "pictures_per_s": round(1 / float(np.median(np.diff(times))), 1), "slowdown": slowdown,
        "missing": int(round((times[-1] - times[0]) / float(np.median(np.diff(times))))) + 1 - len(times),
        "flashes": int(good.sum()), "outliers": int((~good).sum()),
        "median_ms": round(float(middle), 1), "mean_ms": round(float(delays[good].mean()), 1),
        "error_ms": round(float(delays[good].std(ddof=1) / np.sqrt(good.sum())), 1),
        "spread_ms": round(float(delays[good].std(ddof=1)), 1),
        "min_ms": round(float(delays[good].min()), 1), "max_ms": round(float(delays[good].max()), 1),
        "to_white_ms": round(float(delays[good & signs].mean()), 1),
        "to_black_ms": round(float(delays[good & ~signs].mean()), 1),
        "monitor_at": [round(first[2], 2), round(first[1], 2)], "gamepad_at": [round(second[2], 2), round(second[1], 2)],
    }


def main():
    parser = argparse.ArgumentParser(description="Latency of the GamePad against the monitor, from a phone video (issue #190).")
    parser.add_argument("video", nargs="+")
    parser.add_argument("--json", help="write the results to this file")
    args = parser.parse_args()
    results, failed = [], False
    for path in args.video:
        try:
            r = measure(path)
        except (ValueError, subprocess.CalledProcessError) as error:
            print(f"{path}: {error}")
            failed = True
            continue
        results.append(r)
        print(f"{path}: GamePad {r['mean_ms']} ms after the monitor (+/- {r['error_ms']}, median {r['median_ms']}, "
              f"{r['min_ms']} to {r['max_ms']}, {r['flashes']} flashes, {r['outliers']} left out)")
        print(f"    to white {r['to_white_ms']} ms, to black {r['to_black_ms']} ms, {r['pictures_per_s']} pictures/s, {r['missing']} missing, "
              f"slowed down x{r['slowdown']}, monitor at {r['monitor_at']}, GamePad at {r['gamepad_at']}")
        if abs(r["monitor_at"][1] - r["gamepad_at"][1]) > 0.2:
            print("    The fields are not at the same height in the picture, that can shift the result by some ms.")
    for r in results[1:]:
        print(f"{r['video']} against {results[0]['video']}: {r['mean_ms'] - results[0]['mean_ms']:+.1f} ms "
              f"(+/- {np.hypot(r['error_ms'], results[0]['error_ms']):.1f})")
    if args.json:
        with open(args.json, "w", encoding="utf-8") as file:
            json.dump(results, file, indent=2)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
