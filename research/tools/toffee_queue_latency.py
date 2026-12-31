"""How long does a picture wait between Toffee's encoder and the radio?

  python toffee_queue_latency.py logs [--dir <folder>] [--seconds 180]
  python toffee_queue_latency.py model [--minutes 10] [--seeds 6]

logs   Measures it from Toffee's session logs (%LOCALAPPDATA%\\Toffee\\Toffee\\logs), read only.
       Toffee logs only the highest value per second, not the usual one. Once a second, though, the
       host logs how many pictures it encoded and the board how many it sent. "BEGIN accepted" on
       the host and "PC_STREAM_READY" on the board are the same moment on both clocks, a few
       milliseconds apart, so the time between encoding and sending picture n can be read off.
       The two clocks drift, hence only the first --seconds of each stream count.

       submit->radio  picture handed to the encoder until the board gave it to its Wi-Fi stack
       ACK max        encoder output until the same moment, highest value of each second

model  Rebuilds the pacing of toffee v3.0.0-lichii.2 and plays it with other rules:

       limit N        the host sends as soon as fewer than N pictures are on their way (Toffee: 3)
       slot N ms      the host works out the board's next free slot from FRAME_DONE and hands the
                      picture to the encoder N ms before it

       What it assumes, because no log says so: 0.9 MB/s over USB, normally spread encoder times and
       picture sizes, a 3.5 times larger picture in 1 of 100, and stalls of 10 to 45 ms in 0.3 or
       1.5 of 100 pictures. Good for comparing rules, not for predicting a value to the millisecond.
"""

import argparse
import glob
import os
import random
import re
from collections import deque
from concurrent.futures import ProcessPoolExecutor
from datetime import datetime

PERIOD = 16.683  # ms, VIDEO_FRAME_PERIOD_US

STAMP = r"^[A-Z]?(\d{4}-\S+Z) HOST "  # logs before v0.2 put a letter in front of the date
HOST = re.compile(STAMP + r"([\d.]+) fps . ([\d.]+) Mbit/s . (\d+) frames . ACK max ([\d.]+) ms")
BEGIN = re.compile(STAMP + r"BEGIN accepted")
READY = re.compile(r"^I \((\d+)\).*PC_STREAM_READY")
SENT = re.compile(r"^I \((\d+)\).*PC_VIDEO_STATS:sent=(\d+) skipped=(\d+) failed=(\d+)")


def milliseconds(stamp):
    return datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp() * 1000


def percentile(values, share):
    return sorted(values)[int(share * (len(values) - 1))]


def read_streams(path):
    """Per stream: host lines (time, pictures, fps, Mbit/s, ACK max) and board lines (time, pictures)."""
    streams, ready, current = [], None, None
    with open(path, encoding="utf-8", errors="replace") as log:
        for line in log:
            if match := READY.match(line):
                ready = int(match[1])
            elif match := BEGIN.match(line):
                current = None
                if ready is not None:
                    current = {"begin": milliseconds(match[1]), "ready": ready, "host": [], "board": []}
                    streams.append(current)
                ready = None
            elif current is None:
                continue
            elif match := HOST.match(line):
                current["host"].append((milliseconds(match[1]) - current["begin"], int(match[4]),
                                        float(match[2]), float(match[3]), float(match[5])))
            elif match := SENT.match(line):
                current["board"].append((int(match[1]) - current["ready"],
                                         int(match[2]) + int(match[3]) + int(match[4])))
    return streams


def submit_to_radio(stream, limit_ms):
    """(delay in ms, Mbit/s) once a second. Between two host lines the pictures are evenly spread."""
    result, host, at = [], stream["host"], 0
    for sent_at, picture in stream["board"]:
        if sent_at > limit_ms:
            break
        while at + 1 < len(host) and host[at + 1][1] + 1 < picture:
            at += 1
        if at + 1 >= len(host):
            break
        first, last = host[at], host[at + 1]
        # The host line is written while picture number "pictures + 1" goes to the encoder.
        if last[1] == first[1] or not first[1] + 1 <= picture <= last[1] + 1 or last[2] < 50:
            continue
        share = (picture - first[1] - 1) / (last[1] - first[1])
        result.append((sent_at - first[0] - (last[0] - first[0]) * share, last[3]))
    return result


def logs(args):
    folder = args.dir or os.path.join(os.environ["LOCALAPPDATA"], "Toffee", "Toffee", "logs")
    files = [f for f in glob.glob(os.path.join(folder, "session-*.log")) if os.path.getsize(f) > 60000]
    with ProcessPoolExecutor(6) as pool:
        streams = [stream for part in pool.map(read_streams, files) for stream in part]
    delays = [pair for stream in streams for pair in submit_to_radio(stream, args.seconds * 1000)]
    acks = [row[4] for stream in streams for row in stream["host"] if row[2] > 50 and row[3] > 0.5]
    print(f"{len(files)} logs, {len(streams)} streams, first {args.seconds} s of each\n")
    print("submit->radio, ms        samples    p10    p50    p90")
    for name, low, high in (("still, < 0.1 Mbit/s", 0, 0.1), ("0.1 to 0.5", 0.1, 0.5),
                            ("0.5 to 2", 0.5, 2), ("> 2 Mbit/s", 2, 1e9), ("playing, > 0.5", 0.5, 1e9)):
        values = [delay for delay, rate in delays if low <= rate < high]
        if values:
            print(f"{name:22} {len(values):9} " +
                  " ".join(f"{percentile(values, share):6.1f}" for share in (0.1, 0.5, 0.9)))
    if acks:
        print(f"\nACK max while playing  {len(acks):9} " +
              " ".join(f"{percentile(acks, share):6.1f}" for share in (0.1, 0.5, 0.9)))


def play(job):
    """One run. Returns p10, p50, p90 of submit->radio in ms, hold pictures per minute and fps."""
    rule, value, stall_share, size_kb, seed, duration = job
    rng = random.Random(seed)
    drift = 1 + rng.uniform(-40, 40) * 1e-6  # the board's crystal against the PC's
    in_flight_limit = value if rule == "limit" else 3
    usb_free = encoder_free = sender_free = deadline = next_frame = tick = 0.0
    slot = None  # when the board sent the last picture it reported done
    arriving, reports = deque(), deque()
    delays, holds, sent, in_flight = [], 0, 0, 0
    while tick < duration:
        tick += 2.0  # StreamController's timer
        now = tick + rng.random() * 0.3
        while arriving and arriving[0][0] <= now:
            arrived, submitted = arriving[0]
            # An empty queue at a slot costs that slot: the board repeats the last picture.
            while deadline < arrived and deadline <= max(arrived, sender_free) - 0.001:
                holds += 1
                sender_free = max(sender_free, deadline) + 0.5
                deadline += PERIOD * drift
            start = max(arrived, sender_free)
            if start - deadline > PERIOD:
                deadline = start
            sending = max(start, deadline)
            if sending > now:
                break
            arriving.popleft()
            deadline += PERIOD * drift
            sender_free = sending + 1.5
            delays.append(sender_free - submitted)
            reports.append((sender_free + 1.0, sending))
        while reports and reports[0][0] <= now:
            slot = reports.popleft()[1]
            in_flight -= 1
        if encoder_free > now or in_flight >= in_flight_limit:
            continue
        if rule == "limit":
            if now < next_frame:
                continue
            next_frame = max(next_frame + PERIOD, now) if next_frame else now + PERIOD
        elif slot is None:
            if in_flight:
                continue
        else:
            target = slot + (in_flight + 1) * PERIOD
            while in_flight == 0 and target - now < value - 2.0:
                target += PERIOD  # too late for that slot, aim for the next one
            if target - now > value:
                continue
        encode = max(2.0, rng.gauss(4.6, 1.2))
        if rng.random() < stall_share:
            encode += rng.uniform(10, 45)
        size = max(0.2, rng.gauss(size_kb, size_kb / 4))
        if rng.random() < 0.01:
            size *= 3.5
        encoder_free = now + encode
        usb_free = max(usb_free, encoder_free) + 0.5 + size / 0.9
        arriving.append((usb_free, now))
        in_flight += 1
        sent += 1
    delays = delays[1200:]
    return (*(percentile(delays, share) for share in (0.1, 0.5, 0.9)),
            holds / (duration / 60000), sent / (duration / 1000))


def model(args):
    rules = [("limit", 3), ("limit", 2), ("limit", 1), ("slot", 17), ("slot", 20), ("slot", 23)]
    cases = [(rule, value, stalls, size) for rule, value in rules for stalls in (0.003, 0.015)
             for size in (0.2, 6.0)]
    jobs = [(*case, seed, args.minutes * 60000.0) for case in cases for seed in range(args.seeds)]
    with ProcessPoolExecutor(6) as pool:
        results = list(pool.map(play, jobs))
    print("submit->radio, ms\nrule       stalls  picture     p10    p50    p90   holds/min    fps")
    for index, (rule, value, stalls, size) in enumerate(cases):
        runs = results[index * args.seeds:(index + 1) * args.seeds]
        p10, p50, p90, holds, fps = (sum(column) / len(runs) for column in zip(*runs))
        unit = "" if rule == "limit" else " ms"
        print(f"{f'{rule} {value}{unit}':10} {stalls:6.1%} {size:5} KB {p10:7.1f} {p50:6.1f} {p90:6.1f} "
              f"{holds:11.1f} {fps:6.1f}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(required=True)
    command = commands.add_parser("logs")
    command.add_argument("--dir")
    command.add_argument("--seconds", type=float, default=180)
    command.set_defaults(run=logs)
    command = commands.add_parser("model")
    command.add_argument("--minutes", type=float, default=10)
    command.add_argument("--seeds", type=int, default=6)
    command.set_defaults(run=model)
    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
