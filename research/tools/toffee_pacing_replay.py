"""What would another pacing rule have done with the pictures of a traced stream? (issue #259)

  python toffee_pacing_replay.py [--since "2027-01-01 10:00"] [--dir <folder>]

Takes the size and encoding time of every picture from the traces of Use-ToffeeBuild.ps1 -Trace and sends
them through a model of Toffee's host, USB and the board's slots, under other rules:

  window N         the host starts a picture when fewer than N are on their way (Toffee: 3)
  lead N ms        it starts N ms before the next slot that no other picture will take, at most 3 on their way
  sizes as traced  Toffee v3.0.0 steers towards 11 KB per picture
  v3.1.0, N KB     the sizes v3.1.0's PictureSizeControl would have asked for; its own target is 8 KB

Unlike "model" in toffee_queue_latency.py and toffee_pipeline_model.py it makes up no picture sizes.
Measured on 2027-01-01 is only USB's 670 KB/s (8 KB in 12.3 ms). Assumed are the sending time of the board
(1 ms + 0.3 ms per KB), 1.2 ms for its report and 10 to 45 ms of delay in 0.4 of 100 pictures, chosen so
that window 3 repeats as many pictures as measured. For window 2 it is too kind: it expects some 360 repeated
pictures per minute and 54 fps, measured were 519 and 51.3.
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
RULES = (("window", 3), ("window", 2), ("lead", 24), ("lead", 28), ("lead", 32))


def load(path):
    """(bytes, encoding time in ms, IDR) of each picture, without the first five seconds."""
    return [(row["bytes"], row["pipe_us"] / 1000, row["idr"]) for name, row in events(path)
            if name == "encoded" and row["seq"] > 300]


def traced_qps(pictures):
    """The quantizer of each picture, which v3.0.0 does not trace: its size control, played again."""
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
    """PictureSizeControl of Toffee v3.1.0."""

    def __init__(self, target):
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


def play(job):
    """p50 and p90 from the encoder's start to the board's report in ms, holds per minute, fps, KB, QP."""
    pictures, qps, rule, value, target, seed = job
    rng = random.Random(seed)
    control = SizeControl(target) if target else None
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
            sum(sizes) / len(sizes) / 1024, percentile(used, 0.5))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dir", default=os.path.join(os.environ.get("LOCALAPPDATA", ""), "Toffee", "Toffee", "logs"))
    parser.add_argument("--since", type=datetime.fromisoformat, help="only streams of this local time or later")
    args = parser.parse_args()
    streams = [pictures for path in sorted(glob.glob(os.path.join(args.dir, "pacing-host-*.log")))
               if os.path.getsize(path) and (not args.since or started(path)[0] >= args.since.astimezone())
               and len(pictures := load(path)) > 1000]
    if not streams:
        print(f"No traced stream in {args.dir}.")
        return 1
    streams = [(pictures, traced_qps(pictures)) for pictures in streams]
    cases = [(rule, value, target) for target in (0, 8 * 1024, 6 * 1024) for rule, value in RULES]
    jobs = [(*stream, *case, seed) for case in cases for stream in streams for seed in range(2)]
    with ProcessPoolExecutor(6) as pool:
        results = list(pool.map(play, jobs, chunksize=2))
    print(f"{len(streams)} streams\n\nsubmit->done, ms               p50    p90  holds/min   fps   KB   QP")
    for index, (rule, value, target) in enumerate(cases):
        runs = results[index * 2 * len(streams):(index + 1) * 2 * len(streams)]
        p50, p90, holds, fps, size, qp = (sum(column) / len(runs) for column in zip(*runs))
        sizes = f"v3.1.0, {target // 1024} KB" if target else "sizes as traced"
        unit = " ms" if rule == "lead" else ""
        print(f"{sizes:16} {f'{rule} {value}{unit}':10} {p50:6.1f} {p90:6.1f} {holds:10.0f} {fps:5.1f} {size:4.1f} {qp:4.0f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
