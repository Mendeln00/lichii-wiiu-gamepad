"""What would another pacing rule have done with the pictures of a traced stream? (issue #259)

  python toffee_pacing_replay.py [--since "2027-01-01 10:00"] [--until ...] [--dir <folder>]

Takes the size and encoding time of every picture from the traces of Use-ToffeeBuild.ps1 -Trace and sends
them through a model of Toffee's host, USB and the board's slots, under other rules:

  window N         the host starts a picture when fewer than N are on their way (Toffee: 3)
  lead N ms        it starts N ms before the next slot that no other picture will take, at most 3 on their way
  sizes as traced  what the traced Toffee sent
  v3.1.0           the sizes its PictureSizeControl would have asked for: 8 KB per picture on average
  limit N KB       a control that looks at the single picture: coarser at once above N KB, finer again in
                   single steps while the largest of the last 12 pictures stays well below

Unlike "model" in toffee_queue_latency.py and toffee_pipeline_model.py it makes up no picture sizes.
Measured on 2027-01-01 is only USB's 670 KB/s (8 KB in 12.3 ms). Assumed are the sending time of the board
(1 ms + 0.3 ms per KB), 1.2 ms for its report and 10 to 45 ms of delay in 0.4 of 100 pictures, chosen so
that window 3 repeats as many pictures as measured.

How far to trust it: with the traced sizes it is right about window 3 and gets window 2 to within a third
(v3.0.0: 360 repeated pictures per minute, measured 519; v3.1.0: 499 and 307, measured 417). Other sizes
are a guess, because a picture is only scaled by its quantizer. How much a rule helps depends on the game:
one with 30 new pictures per second sends larger ones than one with 60, as every other picture is empty.
"""

import argparse
import glob
import math
import os
import random
import sys
from concurrent.futures import ProcessPoolExecutor
from datetime import datetime

from toffee_pacing_stages import events, started
from toffee_queue_latency import PERIOD, percentile

USB = 670 * 1.024 - 52  # bytes per ms, without the sound
SHARPEST = 8
RULES = (("window", 3), ("window", 2), ("lead", 28), ("lead", 32))
AS_TRACED, AVERAGE = "as traced", "v3.1.0"
SIZES = (AS_TRACED, AVERAGE, 12, 10, 9, 8)  # a number is the limit per picture in KB


def load(path):
    """(bytes, encoding time in ms, IDR) and the quantizer of each picture, without the first five seconds."""
    rows = [row for name, row in events(path) if name == "encoded" and row["seq"] > 300]
    pictures = [(row["bytes"], row["pipe_us"] / 1000, row["idr"]) for row in rows]
    return pictures, [row["qp"] for row in rows] if rows and "qp" in rows[0] else traced_qps(pictures)


def traced_qps(pictures):
    """The quantizer of each picture for v3.0.0, which does not trace it: its size control, played again."""
    target, limit = 11 * 1024, 8 * 1024
    credit, qp, calm, result = limit, SHARPEST, 0, []
    for size, _, idr in pictures:
        result.append(qp)
        credit = min(limit, credit + target - size)
        if idr:
            credit = max(credit, 0)
        elif credit < 0:
            qp = min(40, qp + max(1, math.ceil(6 * math.log2(1 - credit / target))))
            credit = calm = 0
        elif credit == limit:
            calm += 1
            if calm >= 4:
                calm, qp = 0, max(SHARPEST, qp - 1)
    return result


class SizeControl:
    """PictureSizeControl of Toffee v3.1.0. It keeps the average, a single picture may be far larger."""

    def __init__(self, target=8 * 1024):
        self.target, self.limit = target, 2 * target
        self.credit, self.qp, self.calm = self.limit, SHARPEST, 0

    def encoded(self, size, idr, qp):
        self.credit = max(-self.limit, min(self.limit, self.credit + self.target - size))
        if idr:
            self.calm = 0
            self.qp = max(SHARPEST, qp - max(0, int(4 * math.log2(self.target / max(size, 1)))))
        elif self.credit < 0 and size > self.target:
            self.calm = 0
            self.qp = min(40, self.qp + max(1, math.ceil(6 * math.log2(1 - self.credit / self.target))))
        elif self.credit == self.limit and size <= self.target / 4:
            self.calm, self.qp = 0, max(SHARPEST, self.qp - max(1, int((self.qp - 16) / 6)))
        elif self.credit == self.limit and size <= self.target / 2:
            self.calm += 1
            if self.calm >= 4:
                self.calm, self.qp = 0, max(SHARPEST, self.qp - 1)


class PictureLimit:
    """Keeps every single picture below a limit, as far as the last ones tell."""

    def __init__(self, limit):
        self.limit, self.qp, self.last = limit, SHARPEST, []

    def encoded(self, size, idr, qp):
        if idr:
            return
        self.last = (self.last + [size])[-12:]
        if size > self.limit:
            self.qp = min(40, self.qp + max(1, math.ceil(6 * math.log2(size / (0.8 * self.limit)))))
            self.last = []
        elif len(self.last) == 12 and max(self.last) < 0.75 * self.limit:
            self.qp = max(SHARPEST, self.qp - 1)
            self.last = self.last[4:]


def play(job):
    """p50 and p90 from the encoder's start to the board's report in ms, holds per minute, fps, KB, QP, and
    how many of 100 pictures are above 10 KB."""
    pictures, qps, rule, value, sizing, seed = job
    rng = random.Random(seed)
    control = None if sizing == AS_TRACED else SizeControl() if sizing == AVERAGE else PictureLimit(sizing * 1024)
    slot = rng.random() * PERIOD
    now = encoder_free = usb_free = radio_free = next_frame = 0.0
    arriving, reports, delays, sizes, used = [], [], [], [], []
    holds = on_their_way = 0
    last_slot = None
    while len(sizes) < len(pictures):
        now += 2 + rng.random() * 0.2  # StreamController's timer
        while arriving and arriving[0][0] <= now or slot + 1 < now:
            if arriving and arriving[0][0] <= slot + 0.3:
                arrived, begun, size = arriving.pop(0)
                radio_free = max(slot, arrived, radio_free) + 1 + size / 1024 * 0.3
                delays.append(radio_free - begun)
                reports.append((radio_free + 1.2, slot))
            elif slot + 1 < now:
                holds += 1  # nothing there in time, the board repeats the last picture
            else:
                break
            slot += PERIOD
        while reports and reports[0][0] <= now:
            last_slot = reports.pop(0)[1]
            on_their_way -= 1
        if encoder_free > now or on_their_way >= (value if rule == "window" else 3):
            continue
        if rule == "window":
            if now < next_frame:
                continue
        elif last_slot is not None:
            aim = last_slot + (on_their_way + 1) * PERIOD
            while on_their_way == 0 and aim < now + value - PERIOD / 2:
                aim += PERIOD  # too late for that slot
            if now < aim - value:
                continue
        elif on_their_way:
            continue
        number = len(sizes)
        size, encoding, idr = pictures[number]
        qp = qps[number]
        if control:
            qp = control.qp
            if not idr:
                size = max(30, size * 2 ** ((qps[number] - qp) / 6))  # size roughly halves for every 6 QP
            control.encoded(size, idr, max(qp, 36) if idr else qp)
        if rng.random() < 0.004:
            encoding += rng.uniform(10, 45)
        encoder_free = now + encoding
        usb_free = max(usb_free, encoder_free) + 0.3 + size / USB
        arriving.append((usb_free, now, size))
        on_their_way += 1
        next_frame = max(next_frame + PERIOD, now) if next_frame else now + PERIOD
        sizes.append(size)
        used.append(qp)
    return (percentile(delays, 0.5), percentile(delays, 0.9), holds * 60000 / now, len(sizes) * 1000 / now,
            sum(sizes) / len(sizes) / 1024, percentile(used, 0.5),
            100 * sum(size > 10 * 1024 for size in sizes) / len(sizes))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dir", default=os.path.join(os.environ.get("LOCALAPPDATA", ""), "Toffee", "Toffee", "logs"))
    parser.add_argument("--since", type=datetime.fromisoformat, help="only streams of this local time or later")
    parser.add_argument("--until", type=datetime.fromisoformat, help="only streams that began before this local time")
    args = parser.parse_args()
    streams = []
    for path in sorted(glob.glob(os.path.join(args.dir, "pacing-host-*.log"))):
        begun = started(path)[0]
        if os.path.getsize(path) and (not args.since or begun >= args.since.astimezone()) \
                and (not args.until or begun < args.until.astimezone()):
            pictures, qps = load(path)
            if len(pictures) > 1000:
                streams.append((pictures, qps))
    if not streams:
        print(f"No traced stream in {args.dir}.")
        return 1
    cases = [(rule, value, sizing) for sizing in SIZES for rule, value in RULES]
    jobs = [(*stream, *case, seed) for case in cases for stream in streams for seed in range(2)]
    with ProcessPoolExecutor(6) as pool:
        results = list(pool.map(play, jobs, chunksize=2))
    print(f"{len(streams)} streams\n\nsubmit->done, ms              p50    p90  holds/min   fps   KB   QP  >10 KB")
    for index, (rule, value, sizing) in enumerate(cases):
        runs = results[index * 2 * len(streams):(index + 1) * 2 * len(streams)]
        p50, p90, holds, fps, size, qp, large = (sum(column) / len(runs) for column in zip(*runs))
        name = sizing if isinstance(sizing, str) else f"limit {sizing} KB"
        unit = " ms" if rule == "lead" else ""
        print(f"{name:14} {f'{rule} {value}{unit}':10} {p50:6.1f} {p90:6.1f} {holds:10.0f} {fps:5.1f} {size:4.1f} {qp:4.0f} {large:6.0f}%")
    return 0


if __name__ == "__main__":
    sys.exit(main())
