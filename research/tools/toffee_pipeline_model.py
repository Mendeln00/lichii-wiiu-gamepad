"""Which stage of Toffee's picture path costs how much? Model from the game display to the board's slot.

  python toffee_pipeline_model.py [--seeds 10]

Rebuilds capture, conversion, encoder, USB and the board's slots of toffee v3.0.0-lichii.2 in steps
of 0.1 ms, each with its own free-running clock as in the original, and plays other rules:

  today N        the three clocks as they are, at most N pictures on their way (Toffee: 3)
  event N        a new picture goes through capture, conversion and encoder without waiting
  lock M         the same, and the PC starts each picture so that it arrives M ms before its slot
  grace G        the board waits G ms for a late picture before it repeats the last one
  120 Hz, enc    game display with 120 Hz; encoder needs 2.3 instead of 4.6 ms

Printed per rule, 10th percentile/median/90th percentile in ms: picture handed to the encoder until
the board reports it done, picture on the game display until the encoder gets it and until its slot;
then pictures and hold pictures. Game content runs at 60 or 30 fps.

Assumed, not measured: 700 KB/s over USB (the figure in Toffee's source), 6 KB pictures, 1 in 100
with 20 to 32 KB, and a stall of 5 to 30 ms every two seconds. It shows fewer hold pictures than the
logs and too short a queue for a still picture, so use it to compare rules only.
toffee_queue_latency.py measures the real delay and models the queue alone.
"""

import argparse
import random
import statistics
from concurrent.futures import ProcessPoolExecutor

PERIOD = 16.683  # ms, VIDEO_FRAME_PERIOD_US
STEP = 0.1
CONVERT = 1.3
READBACK = 1.5
WARM_UP = 5000


def run(seed, mode="today", limit=3, content=60, display=60.0, size=6000, usb=700.0, big=0.01,
        encoder=4.6, margin=2.5, grace=0.0, stalls=0.5, duration=60000, ppm=20, report=1.0, submit=1.0):
    rng = random.Random(seed)
    refresh = 1000 / display
    every = round(display / content)
    display_phase = rng.uniform(0, refresh)

    def newest(at):
        """Number of the refresh that brought the picture now on the game display."""
        number = int((at - display_phase) // refresh)
        return number - number % every

    slot_period = PERIOD * (1 + ppm * 1e-6)
    first_slot, slot = rng.uniform(0, PERIOD), 0
    capture_next, capture_state, capture_at = rng.uniform(0, PERIOD), "sleep", 0
    captured = shown = seen = None
    prepare_next, preparing, prepared = rng.uniform(0, PERIOD), None, None
    encode_next, encoding = rng.uniform(0, PERIOD), None
    host_free = tick_next = usb_free = 0
    completed, sequence = -1, 0
    board, reports = [], []
    submitted, sent, first_use = {}, {}, {}
    targets, next_target, behind = {}, None, 0
    holds = 0
    for index in range(int(duration / STEP)):
        now = index * STEP
        if rng.random() < stalls * STEP / 1000:
            host_free = max(host_free, now + rng.uniform(5, 30))

        slot_at = first_slot + slot * slot_period
        if now >= slot_at:
            if board and board[0][0] <= now:
                _, number, length = board.pop(0)
                sent[number] = slot_at
                packets = max(1, -(-length // 1400))
                # Up to 8 packets go out at once, more are spread over the slot.
                reports.append((now + (submit + 0.5 * packets if packets <= 8 else 12.5) + report, number))
                slot += 1
            elif now >= slot_at + grace:
                holds += 1
                slot += 1
        while reports and reports[0][0] <= now:
            completed = reports.pop(0)[1]
            if completed in targets:
                used = round((sent[completed] - first_slot) / slot_period)
                behind = max(behind, used - targets[completed])

        if mode == "today":
            if capture_state == "sleep" and now >= capture_next:
                capture_next, capture_state, capture_at = max(capture_next + PERIOD, now), "wait", now + 16
            if capture_state == "wait":
                picture = newest(now)
                if picture != seen:
                    seen = captured = picture
                    capture_state, capture_at = "copy", now + READBACK
                elif now >= capture_at:
                    capture_state = "sleep"
            if capture_state == "copy" and now >= capture_at:
                shown, capture_state = captured, "sleep"
            if preparing and now >= preparing[1]:
                prepared, preparing = preparing[0], None
        if encoding and now >= encoding[1]:
            number, end, length = encoding
            usb_free = max(end, usb_free) + length / usb
            board.append((usb_free, number, length))
            encoding = None

        if now < host_free:
            continue
        before = 0 if mode == "today" else READBACK + CONVERT
        if mode == "today":
            if now < tick_next:
                continue
            tick_next = now + 2
            if preparing is None and now >= prepare_next and shown is not None:
                preparing, prepare_next = (shown, now + CONVERT), max(prepare_next + PERIOD, now)
            due = now >= encode_next and prepared is not None
        elif mode == "event":
            due = now >= encode_next
        else:
            lead = before + encoder + size / usb + margin - grace
            if next_target is None:
                next_target = int((now + lead - first_slot) // slot_period) + 2
            due = now >= first_slot + next_target * slot_period - lead
        if not due or encoding is not None or sequence > completed + limit:
            continue

        picture = prepared if mode == "today" else newest(now)
        large = rng.random() < big
        length = rng.uniform(20000, 32000) if large else max(300, rng.gauss(size, size * 0.25))
        encoding = (sequence, now + before + encoder * (1.6 if large else 1), length)
        submitted[sequence] = now + before
        first_use.setdefault(picture, sequence)
        prepared = None
        if mode == "lock":
            targets[sequence] = next_target
            wanted = next_target + 1 + behind
            behind = 0
            next_target = max(wanted, int((now + lead - first_slot) // slot_period))
            for number in [number for number in targets if number <= completed]:
                del targets[number]
            # Pictures already on their way are late as well: do not count them twice.
            skipped = wanted - targets[sequence] - 1
            for number in targets:
                if skipped > 0 and number != sequence:
                    targets[number] += skipped
        else:
            encode_next = max(encode_next + PERIOD, now)
        sequence += 1

    def spread(values):
        values = sorted(values)
        return values[len(values) // 10], statistics.median(values), values[len(values) * 9 // 10]

    counted = [number for number in submitted if submitted[number] > WARM_UP and number in sent]
    fresh = [(number, display_phase + picture * refresh) for picture, number in first_use.items()
             if number in sent and submitted[number] > WARM_UP]
    return (*spread([sent[number] - submitted[number] + submit + 1.5 + report for number in counted]),
            *spread([submitted[number] - at for number, at in fresh]),
            *spread([sent[number] - at for number, at in fresh]),
            len(submitted) / duration * 1000, holds / duration * 60000)


RULES = [
    ("today 3", {}), ("today 2", {"limit": 2}), ("today 1", {"limit": 1}),
    ("today 3, still picture", {"size": 400, "big": 0}),
    ("event 3", {"mode": "event"}), ("event 2", {"mode": "event", "limit": 2}),
    ("lock 2.5", {"mode": "lock"}), ("lock 5", {"mode": "lock", "margin": 5}),
    ("lock 8", {"mode": "lock", "margin": 8}),
    ("lock 5, 120 Hz", {"mode": "lock", "margin": 5, "display": 120.0}),
    ("lock 5, grace 5", {"mode": "lock", "margin": 5, "grace": 5}),
    ("lock 5, enc 2.3", {"mode": "lock", "margin": 5, "encoder": 2.3}),
]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seeds", type=int, default=10)
    seeds = parser.parse_args().seeds
    print("fps  rule                     submit->done      display->submit    display->slot     fps  holds/min")
    with ProcessPoolExecutor(6) as pool:
        jobs = [(content, name, [pool.submit(run, seed, content=content, **rule) for seed in range(seeds)])
                for content in (60, 30) for name, rule in RULES]
        for content, name, runs in jobs:
            mean = [statistics.mean(column) for column in zip(*(job.result() for job in runs))]
            stages = "  ".join("/".join(f"{value:5.1f}" for value in mean[at:at + 3]) for at in (0, 3, 6))
            print(f"{content:3}  {name:23} {stages}  {mean[9]:5.1f} {mean[10]:6.0f}", flush=True)


if __name__ == "__main__":
    main()
