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


def find_edges(signal, times, slowdown):
    """Moments at which the signal crosses the middle between the level before and after, with sign."""
    step = float(np.median(np.diff(times)))
    wide = max(2, round(0.15 * slowdown / step))
    if len(signal) < 4 * wide:
        return []
    total = np.concatenate(([0.0], np.cumsum(signal, dtype=np.float64)))
    means = (total[wide:] - total[:-wide]) / wide
    change = np.zeros(len(signal))
    change[wide:len(signal) - wide + 1] = means[wide:] - means[:-wide]
    limit = 0.45 * np.percentile(np.abs(change), 98)
    edges, position = [], 0
    while position < len(change):
        if abs(change[position]) <= limit:
            position += 1
            continue
        end = position
        while end < len(change) and change[end] * change[position] > 0 and abs(change[end]) > limit:
            end += 1
        peak = position + int(np.argmax(np.abs(change[position:end])))
        position = end
        first, last = max(0, peak - wide), min(len(signal), peak + wide)
        quarter = max(1, wide // 3)
        low, high = np.median(signal[first:first + quarter]), np.median(signal[last - quarter:last])
        level = (low + high) / 2
        rising = high > low
        part = signal[first:last] > level if rising else signal[first:last] < level
        after = int(np.argmax(part))
        if not part.any() or after == 0:
            continue
        a, b = signal[first + after - 1], signal[first + after]
        share = 0.5 if a == b else (level - a) / (b - a)
        i = first + after
        edges.append((times[i - 1] + share * (times[i] - times[i - 1]), 1 if rising else -1))
    return edges


def fit_schedule(edges):
    """Video seconds per real second, from the intervals. Returns (scale, worst residual in ms)."""
    if len(edges) < 6:
        return None
    seen = np.diff([t for t, _ in edges])
    plan = np.array(SCHEDULE) / 1000
    best = None
    for start in range(len(plan)):
        wanted = plan[(start + np.arange(len(seen))) % len(plan)]
        scale = float(np.median(seen / wanted))
        rest = float(np.median(np.abs(seen / scale - wanted)))
        if best is None or rest < best[1]:
            best = (scale, rest)
    return best


def find_fields(pictures, times, slowdown):
    """The two largest areas that flash alike, each with its mean signal."""
    count, rows, columns = pictures.shape
    flat = pictures.reshape(count, -1)
    spread = np.percentile(flat, 95, axis=0) - np.percentile(flat, 5, axis=0)
    step = float(np.median(np.diff(times)))
    lags = int(MAX_LAG * slowdown / step) + 1
    unit = flat - flat.mean(axis=0)
    unit = unit / np.maximum(np.linalg.norm(unit, axis=0), 1e-6)
    size = 2 * count
    spectrum = np.fft.rfft(unit, size, axis=0)
    # The reference is the block that follows the schedule best among those that change the most.
    best = None
    for index in np.argsort(-spread)[:: max(1, rows * columns // 200)][:60]:
        fit = fit_schedule(find_edges(flat[:, index], times, slowdown))
        if fit and (best is None or fit[1] < best[1]):
            best = (index, fit[1])
    if best is None:
        return None
    correlation = np.fft.irfft(spectrum * np.conj(spectrum[:, best[0]])[:, None], size, axis=0)
    near = np.concatenate((correlation[-lags:], correlation[:lags]))
    alike = (near.max(axis=0) > 0.8) & (spread > 12)
    lag = (near.argmax(axis=0) - lags).reshape(rows, columns)
    alike = alike.reshape(rows, columns)
    seen, areas = np.zeros_like(alike), []
    for row, column in zip(*np.nonzero(alike)):
        if seen[row, column]:
            continue
        stack, area = [(row, column)], []
        seen[row, column] = True
        while stack:
            y, x = stack.pop()
            area.append((y, x))
            for v, u in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                # Fields that touch in the picture still differ in their delay.
                if 0 <= v < rows and 0 <= u < columns and alike[v, u] and not seen[v, u] \
                        and abs(lag[v, u] - lag[y, x]) * step <= 0.03 * slowdown:
                    seen[v, u] = True
                    stack.append((v, u))
        areas.append(area)
    areas = sorted((a for a in areas if len(a) >= 6), key=len, reverse=True)[:2]
    if len(areas) < 2:
        return None
    fields = []
    for area in areas:
        y, x = np.array(area).T
        fields.append((pictures[:, y, x].mean(axis=1), float(y.mean()) / rows, float(x.mean()) / columns, len(area)))
    return fields


def measure(path):
    pictures, times = read_video(path)
    best = None
    for slowdown in SLOWDOWNS:
        fields = find_fields(pictures, times, slowdown)
        if not fields:
            continue
        edges = [find_edges(f[0], times, slowdown) for f in fields]
        fits = [fit_schedule(e) for e in edges]
        if None in fits:
            continue
        rest = max(f[1] for f in fits)
        if best is None or rest < best[0]:
            best = (rest, slowdown, fields, edges, fits)
        if best[0] < 0.012:
            break
    if best is None or best[0] > 0.04:
        raise ValueError("the two flashing fields are not in the video, or too short (at least 10 s, phone still)")
    _, _, fields, edges, fits = best
    scale = float(np.mean([f[0] for f in fits]))
    pairs = []
    for t, sign in edges[0]:
        near = [u - t for u, other in edges[1] if other == sign and abs(u - t) < MAX_LAG * scale]
        if near:
            pairs.append((min(near, key=abs) / scale * 1000, sign))
    if len(pairs) < 6:
        raise ValueError("too few flashes in the video")
    delays = np.array([p[0] for p in pairs])
    signs = np.array([p[1] for p in pairs])
    first, second = fields
    if np.median(delays) < 0:
        delays, first, second = -delays, second, first
    middle = np.median(delays)
    good = np.abs(delays - middle) < 100
    return {
        "video": path, "pictures_per_s": round(1 / float(np.median(np.diff(times))) * scale, 1), "slowdown": round(scale, 2),
        "flashes": int(good.sum()), "outliers": int((~good).sum()),
        "median_ms": round(float(middle), 1), "mean_ms": round(float(delays[good].mean()), 1),
        "error_ms": round(float(delays[good].std(ddof=1) / np.sqrt(good.sum())), 1),
        "spread_ms": round(float(delays[good].std(ddof=1)), 1),
        "min_ms": round(float(delays[good].min()), 1), "max_ms": round(float(delays[good].max()), 1),
        "to_white_ms": round(float(delays[good & (signs > 0)].mean()), 1),
        "to_black_ms": round(float(delays[good & (signs < 0)].mean()), 1),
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
        print(f"    to white {r['to_white_ms']} ms, to black {r['to_black_ms']} ms, {r['pictures_per_s']} pictures/s, "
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
