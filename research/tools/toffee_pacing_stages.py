"""Where does a picture spend its time inside Toffee? One row per stage, one column per stream (issue #259).

  python toffee_pacing_stages.py [--since "2027-01-01 10:00"] [--dir <folder>] [--skip 5]

Reads what toffee-cli writes with TOFFEE_PACING_PROFILE set, which Use-ToffeeBuild.ps1 -Trace does. Read only. All times are from the PC's own clock, so nothing has to be
matched against the board's clock.

  copy             picture of the game display fetched from the graphics card into memory
  wait: convert    until the thread that converts the colors starts
  convert          scaling and colors
  wait: encoder     until the encoder may take the picture
  encode           encoder, with its pipes
  wait: USB        behind the picture or sound before it
  USB              until the board has the whole picture
  wait: board      until the board reports it sent: its slot, some 3 ms of sending, and the way back
  submit->done     from the encoder's start until then, the sum of the last four
  screen->done     from the fetched picture until then

The stages before the encoder count only pictures with new content. "window" is the highest number of
pictures on their way at once, so it tells which build ran: 3 in Toffee, 2 in the test build.
"submit->radio" comes from toffee_queue_latency.py, to compare with streams that were not traced.
"""

import argparse
import glob
import os
import re
import sys
from datetime import datetime, timezone

from toffee_queue_latency import percentile, read_streams, submit_to_radio

STAGES = ("copy", "wait: convert", "convert", "wait: encoder", "encode", "wait: USB", "USB", "wait: board",
          "submit->done", "screen->done")
NAME = re.compile(r"-(\d{8}-\d{6}-\d{3})(?:-(\d+))?\.log$")
COUNTERS = {"holds": re.compile(r"PC_TX_PRESSURE:.*\bhold_frames=(\d+)"),
            "recovery": re.compile(r"HOST .*?(\d+) recovery requests"),
            "underruns": re.compile(r"PC_AUDIO_STATS:.*\bunderruns=(\d+)")}


def started(path):
    """Start of the log and process id, from the file name."""
    match = NAME.search(path)
    return datetime.strptime(match[1], "%Y%m%d-%H%M%S-%f").replace(tzinfo=timezone.utc), match[2]


def events(path):
    with open(path, encoding="utf-8", errors="replace") as log:
        for line in log:
            if not line.endswith("\n"):
                break  # cut off, toffee-cli still writes
            fields = dict(part.split("=", 1) for part in line.split())
            yield fields.pop("event"), {key: int(value) for key, value in fields.items()}


def read_stream(path, folder, skip):
    """The stages of one stream in ms, or None without one."""
    submits, encoded, written, done, prepared, last_done = {}, {}, {}, {}, {}, -1
    window = 0
    for name, row in events(path):
        if name == "submit":
            submits[row["seq"]] = row
            window = max(window, row["seq"] - last_done)
        elif name == "encoded":
            encoded[row["seq"]] = row
        elif name == "write":
            written[row["seq"]] = row
        elif name == "ack":
            done[row["seq"]] = row
            last_done = max(last_done, row["seq"])
        elif name == "prepare":
            prepared[row["prepare_id"]] = row
    if len(done) < 2:
        return None
    start, pid = started(path)
    first, last = (pick(row["at_us"] for row in submits.values()) for pick in (min, max))
    times = {stage: [] for stage in STAGES}

    for capture in glob.glob(os.path.join(folder, f"pacing-capture-*-{pid}.log")):
        for name, row in events(capture):
            if name == "capture" and first + skip * 1e6 <= row["at_us"] <= last:
                times["copy"].append(row["at_us"] - row["acquired_us"])

    sessions = [s for s in glob.glob(os.path.join(folder, "session-*.log"))
                if abs((started(s)[0] - start).total_seconds()) < 5]
    session = min(sessions, key=lambda s: abs(started(s)[0] - start), default=None)
    counters = dict.fromkeys(COUNTERS)
    if session:
        with open(session, encoding="utf-8", errors="replace") as log:
            for line in log:
                for name, pattern in COUNTERS.items():
                    if match := pattern.search(line):
                        counters[name] = int(match[1])

    serial = None
    for seq, submit in sorted(submits.items()):
        fresh, serial = submit["serial"] != serial, submit["serial"]
        if seq not in encoded or seq not in done or submit["at_us"] < first + skip * 1e6:
            continue
        # total_us starts when the encoder is done, and ends when the report arrives, not when it is handled.
        total = encoded[seq]["pipe_us"] + done[seq]["total_us"]
        times["encode"].append(encoded[seq]["pipe_us"])
        times["submit->done"].append(total)
        if seq in written:
            queue, write = written[seq]["queue_us"], written[seq]["write_us"]
            times["wait: USB"].append(queue)
            times["USB"].append(write)
            times["wait: board"].append(done[seq]["total_us"] - queue - write)
        conversion = prepared.get(submit["prepare_id"])
        if fresh and conversion and submit["published_us"] > 0:
            times["wait: convert"].append(conversion["worker_start_us"] - submit["published_us"])
            times["convert"].append(conversion["worker_done_us"] - conversion["worker_start_us"])
            times["wait: encoder"].append(submit["at_us"] - conversion["worker_done_us"])
            times["screen->done"].append(submit["at_us"] - submit["published_us"] + total)

    seconds = (last - first) / 1e6
    radio = [delay for stream in (read_streams(session) if session else [])
             for delay, _ in submit_to_radio(stream, 180_000)]
    return {"start": start.astimezone(), "window": window, "seconds": seconds,
            "fps": (len(submits) - 1) / seconds if seconds else 0, "counters": counters,
            "radio": percentile(radio, 0.5) if radio else None,
            "kb": sum(row["bytes"] for row in encoded.values()) / len(encoded) / 1024,
            "times": {stage: [value / 1000 for value in values] for stage, values in times.items()}}


def cell(value, digits=1):
    return "-" if value is None else f"{value:.{digits}f}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dir", default=os.path.join(os.environ.get("LOCALAPPDATA", ""), "Toffee", "Toffee", "logs"))
    parser.add_argument("--since", type=datetime.fromisoformat, help="only streams of this local time or later")
    parser.add_argument("--skip", type=float, default=5, help="seconds to leave out at the start of a stream")
    args = parser.parse_args()
    paths = [path for path in sorted(glob.glob(os.path.join(args.dir, "pacing-host-*.log")))
             if os.path.getsize(path) and (not args.since or started(path)[0] >= args.since.astimezone())]
    streams = [stream for path in paths if (stream := read_stream(path, args.dir, args.skip))]
    if not streams:
        print(f"No traced stream in {args.dir}. Was the watcher started with Use-ToffeeBuild.ps1 -Trace?")
        return 1

    def row(name, cells):
        print(f"{name:15}" + "".join(f"{text:>17}" for text in cells))

    row("stream", [stream["start"].strftime("%d.%m. %H:%M:%S") for stream in streams])
    row("window", [str(stream["window"]) for stream in streams])
    row("seconds", [cell(stream["seconds"], 0) for stream in streams])
    print("\nms, median / 90 of 100 are below")
    for stage in STAGES:
        row(stage, [f"{percentile(values, 0.5):.1f} / {percentile(values, 0.9):.1f}" if (values := stream["times"][stage])
                    else "-" for stream in streams])
    row("submit->radio", [cell(stream["radio"]) for stream in streams])
    print()
    row("fps", [cell(stream["fps"]) for stream in streams])
    row("KB/picture", [cell(stream["kb"]) for stream in streams])
    row("holds/min", [cell(None if stream["counters"]["holds"] is None else
                           stream["counters"]["holds"] * 60 / stream["seconds"]) for stream in streams])
    row("recovery req.", [cell(stream["counters"]["recovery"], 0) for stream in streams])
    row("sound gaps", [cell(stream["counters"]["underruns"], 0) for stream in streams])

    print("\nmean of the streams' medians, ms")
    means = {}
    for window in sorted({stream["window"] for stream in streams}, reverse=True):
        for stage in ("submit->done", "screen->done"):
            medians = [percentile(stream["times"][stage], 0.5) for stream in streams
                       if stream["window"] == window and stream["times"][stage]]
            if medians:
                means[window, stage] = sum(medians) / len(medians)
                against = means.get((3, stage))
                change = "" if window == 3 or against is None else f"  {means[window, stage] - against:+.1f} against 3"
                print(f"window {window}  {stage}  {means[window, stage]:6.1f}  from {len(medians)} streams{change}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
