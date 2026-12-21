"""Does a damaged picture heal? Offline test of Toffee's encoder (issue #190).

  python toffee_refresh_probe.py <encoder.exe> --image <picture> [--scene menu|motion]
         [--frames 900] [--keyframe N] [--lose 60] [--exact] [--json <file>]

Feeds encoder.exe the way toffee-cli does (flag byte with the QP, I420 picture, the same
PictureSizeControl, QP 8, preset fast) and adds the headers the GamePad knows by heart, so that
ffmpeg can decode the stream. Then it decodes the stream twice: once whole, once with a single
Wi-Fi packet missing from picture --lose. Printed per run:

  psnr       brightness of the whole stream against the source: lowest, mean, and mean of the last
             60 pictures, the last one for the colours too. If the decoder reads the stream
             differently from the encoder, the pictures drift apart and the last number falls.
  bytes      mean, 95th percentile and maximum per picture, and the mean rate at 59.94 Hz.
  qp         mean and highest QP the size control asked for.
  damage     macroblocks that differ from the whole stream right after the loss.
  healed     pictures and seconds until no macroblock differs any more, or "never".

--exact compares every decoded picture with the encoder's own reconstruction instead, bit by bit,
brightness and colours apart.
It needs an encoder.exe that writes it: in drh_encoder.h, before x264_param_apply_profile, add
p.psz_dump_yuv = std::getenv("TOFFEE_DUMP_YUV"); and build it for this purpose only.

--keyframe N forces an IDR every N pictures, as the host would. --scene menu keeps the picture
still except for a small blinking cursor, motion swings it slowly, so that every block moves by
fractions of a pixel.

ffmpeg stands in for the GamePad here. With a whole stream both showed the same damage. With a lost
packet ffmpeg conceals the gap, while the GamePad holds its picture and asks for an IDR. Needs numpy and ffmpeg (from PATH).
"""

import argparse
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
from itertools import zip_longest
from pathlib import Path

import numpy as np

WIDTH, HEIGHT = 864, 480
LUMA = WIDTH * HEIGHT
I420 = LUMA * 3 // 2
MB_COLS, MB_ROWS = WIDTH // 16, HEIGHT // 16
FPS = 1e6 / 16683
PACKET = 1400  # MAX_VIDEO_PACKET_PAYLOAD
SHARPEST_QP, MAX_QP = 8, 44

# What the GamePad assumes instead of receiving it, from drc-sim-c, VideoHandlerWiiU.cpp L84-L97.
SPS_PPS = bytes.fromhex("0000000167640020ac2b406c1ef3680000000168ee060ce8")
IDR_SLICE, P_SLICE = 0x25B804FF, 0x21E003FF


class PictureSizeControl:
    """Port of PictureSizeControl in Toffee's src/stream/stream_state.h."""

    FRAME, SAVED, CALM = 11 * 1024, 8 * 1024, 4

    def __init__(self):
        self.qp, self.calm, self.credit = SHARPEST_QP, 0, self.SAVED

    def encoded(self, size, idr):
        self.credit = min(self.SAVED, self.credit + self.FRAME - size)
        if idr:
            self.credit = max(self.credit, 0)
        elif self.credit < 0:
            steps = math.ceil(6 * math.log2(1 + -self.credit / self.FRAME))
            self.calm, self.credit = 0, 0
            self.qp = min(MAX_QP, self.qp + max(1, steps))
        elif self.credit == self.SAVED:
            self.calm += 1
            if self.calm >= self.CALM:
                self.calm = 0
                self.qp = max(SHARPEST_QP, self.qp - 1)


def source(image, scene, frames):
    """Yields the I420 pictures: 854 x 480 centred on 864 x 480, as Toffee fits the game display."""
    fit = f"scale=854:480,pad={WIDTH}:{HEIGHT}:5:0,format=yuv420p"
    if scene == "motion":
        fit = "scale=1110:624,rotate=0.12*sin(n/80),crop=854:480," + fit
    count = frames if scene == "motion" else 1
    with subprocess.Popen(["ffmpeg", "-v", "error", "-loop", "1", "-framerate", "60", "-i", str(image),
                           "-frames:v", str(count), "-vf", fit, "-f", "rawvideo", "-"],
                          stdout=subprocess.PIPE) as process:
        for number in range(frames):
            if number < count:
                picture = process.stdout.read(I420)
                if len(picture) != I420:
                    raise ValueError(f"{image}: ffmpeg stopped at picture {number}")
            if scene == "menu":
                shown = np.frombuffer(picture, np.uint8).copy()
                if number // 30 % 2:
                    luma = shown[:LUMA].reshape(HEIGHT, WIDTH)
                    luma[HEIGHT - 80:HEIGHT - 56, WIDTH - 120:WIDTH - 96] = 235
                yield shown.tobytes()
            else:
                yield picture


def encode(encoder, image, scene, frames, keyframe):
    """Returns per picture (idr, chunks, record size, qp, encoded twice)."""
    env = dict(os.environ, TOFFEE_ENCODER_QP=str(SHARPEST_QP), TOFFEE_ENCODER_PRESET="fast")
    control, pictures, last_idr = PictureSizeControl(), [], 0
    with subprocess.Popen([str(encoder)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          env=env) as process:
        for number, picture in enumerate(source(image, scene, frames)):
            idr = number == 0 or (keyframe and number - last_idr >= keyframe)
            process.stdin.write(bytes([control.qp << 1 | int(idr)]))
            process.stdin.write(picture)
            process.stdin.flush()
            head = process.stdout.read(4)
            if len(head) < 4:
                raise RuntimeError(f"encoder stopped at picture {number}")
            record = process.stdout.read(struct.unpack("<I", head)[0])
            got_idr, count, at, chunks = bool(record[0]), struct.unpack_from("<I", record, 1)[0], 5, []
            for _ in range(count):
                size = struct.unpack_from("<I", record, at)[0]
                chunks.append(record[at + 4:at + 4 + size])
                at += 4 + size
            if count != 5 or at != len(record):
                raise RuntimeError(f"picture {number}: malformed record")
            # An IDR nobody asked for replaced a P picture that outgrew the record.
            twice = got_idr and not idr
            pictures.append((got_idr, chunks, len(record), control.qp, twice))
            control.encoded(65536 if twice else len(record), got_idr and idr)
            if got_idr:
                last_idr = number
        process.stdin.close()
    return pictures


def escape(data):
    """Emulation prevention, which x264's DRH mode leaves out."""
    out, zeros = bytearray(), 0
    for byte in data:
        if zeros >= 2 and byte <= 3:
            out.append(3)
            zeros = 0
        out.append(byte)
        zeros = zeros + 1 if byte == 0 else 0
    return bytes(out)


def annex_b(pictures, lose=None):
    """The stream as a decoder wants it, without the second packet of picture `lose`."""
    out, frame_num = bytearray(), 0
    for number, (idr, chunks, *_) in enumerate(pictures):
        if idr:
            frame_num = 0
            out += SPS_PPS
        packets = [c[i:i + PACKET] for c in chunks for i in range(0, len(c), PACKET)]
        if number == lose:
            del packets[min(1, len(packets) - 1)]
        slice_header = IDR_SLICE if idr else P_SLICE | (frame_num & 0xFF) << 13
        out += b"\0\0\0\1" + escape(struct.pack(">I", slice_header) + b"".join(packets))
        frame_num += 1
    return bytes(out)


class Decoder:
    """Yields every picture as flat I420: brightness, then the two colour planes."""

    def __init__(self, stream, folder, name):
        path = Path(folder) / f"{name}.h264"
        path.write_bytes(stream)
        self.process = subprocess.Popen(
            ["ffmpeg", "-v", "quiet", "-threads", "1", "-flags2", "+ignorecrop", "-f", "h264",
             "-i", str(path), "-fps_mode", "passthrough", "-pix_fmt", "yuv420p", "-f", "rawvideo", "-"],
            stdout=subprocess.PIPE)

    def __iter__(self):
        while len(raw := self.process.stdout.read(I420)) == I420:
            yield np.frombuffer(raw, np.uint8)
        self.process.wait()


def damaged_blocks(a, b):
    """Macroblocks that differ, as (in brightness, in colour). The two drift for different reasons."""
    difference = a != b
    luma = difference[:LUMA].reshape(MB_ROWS, 16, MB_COLS, 16).any(axis=(1, 3))
    chroma = difference[LUMA:].reshape(2, MB_ROWS, 8, MB_COLS, 8).any(axis=(0, 2, 4))
    return int(luma.sum()), int(chroma.sum())


def psnr(decoded, picture, part):
    error = np.mean((decoded[part].astype(np.int16) - picture[part]) ** 2.0)
    return 10 * math.log10(255 ** 2 / max(error, 1e-3))


def compare_exactly(args):
    """Is the decoded stream the picture the encoder predicts the next one from?"""
    with tempfile.TemporaryDirectory() as folder:
        dump = Path(folder) / "reconstructed.yuv"
        os.environ["TOFFEE_DUMP_YUV"] = str(dump)
        pictures = encode(args.encoder, args.image, args.scene, args.frames, args.keyframe)
        if not dump.exists():
            raise RuntimeError("this encoder.exe writes no reconstruction, see --help")
        wrong, first, blocks, repeated = [0, 0], [None, None], (0, 0), 0
        with dump.open("rb") as reconstructed:
            for number, decoded in enumerate(Decoder(annex_b(pictures), folder, "whole")):
                repeated += pictures[number][4]  # encoded twice, so dumped twice
                reconstructed.seek((number + repeated) * I420)
                own = np.frombuffer(reconstructed.read(I420), np.uint8)
                blocks = damaged_blocks(decoded, own)
                for part, count in enumerate(blocks):
                    if count:
                        wrong[part] += 1
                        first[part] = first[part] or {"picture": number, "qp": pictures[number][3], "blocks": count}
    return {"scene": args.scene, "pictures": args.frames,
            "luma_differing_pictures": wrong[0], "luma_first": first[0], "luma_blocks_at_the_end": blocks[0],
            "chroma_differing_pictures": wrong[1], "chroma_first": first[1], "chroma_blocks_at_the_end": blocks[1]}


def measure(args):
    pictures = encode(args.encoder, args.image, args.scene, args.frames, args.keyframe)
    brightness, colour, damage, missing = [], [], [], []
    with tempfile.TemporaryDirectory() as folder:
        whole = Decoder(annex_b(pictures), folder, "whole")
        lossy = Decoder(annex_b(pictures, args.lose), folder, "lossy")
        original = source(args.image, args.scene, args.frames)
        for number, (good, bad, picture) in enumerate(zip_longest(whole, lossy, original)):
            if good is None or bad is None or picture is None:
                missing.append(number)
                continue
            original_picture = np.frombuffer(picture, np.uint8)
            brightness.append(psnr(good, original_picture, slice(0, LUMA)))
            colour.append(psnr(good, original_picture, slice(LUMA, I420)))
            damage.append(max(damaged_blocks(good, bad)))
    if missing or len(damage) != args.frames:
        raise RuntimeError(f"{len(damage)} of {args.frames} pictures decoded in both streams")
    after = damage[args.lose:]
    broken = [i for i, blocks in enumerate(after) if blocks]
    healed = broken[-1] + 1 if broken else 0
    sizes = np.array([p[2] for p in pictures])
    steady = sizes[30:]
    return {
        "scene": args.scene, "keyframe": args.keyframe, "idrs": sum(p[0] for p in pictures),
        "psnr_min": round(min(brightness), 1), "psnr_mean": round(float(np.mean(brightness)), 1),
        "psnr_end": round(float(np.mean(brightness[-60:])), 1),
        "psnr_colour_end": round(float(np.mean(colour[-60:])), 1),
        "bytes_mean": int(steady.mean()), "bytes_p95": int(np.percentile(steady, 95)),
        "bytes_max": int(steady.max()), "mbit": round(steady.mean() * 8 * FPS / 1e6, 2),
        "qp_mean": round(float(np.mean([p[3] for p in pictures])), 1),
        "qp_max": max(p[3] for p in pictures),
        "damage": after[0], "damage_peak": max(after),
        "healed_pictures": healed if healed < len(after) else None,
        "healed_s": round(healed / FPS, 2) if healed < len(after) else None,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("encoder", type=Path)
    parser.add_argument("--image", type=Path, required=True)
    parser.add_argument("--scene", choices=["menu", "motion"], default="menu")
    parser.add_argument("--frames", type=int, default=900)
    parser.add_argument("--keyframe", type=int, default=0)
    parser.add_argument("--lose", type=int, default=60)
    parser.add_argument("--exact", action="store_true")
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()
    result = compare_exactly(args) if args.exact else measure(args)
    if args.json:
        args.json.write_text(json.dumps(result, indent=1))
    for key, value in result.items():
        print(f"{key:20} {'never' if value is None else value}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
