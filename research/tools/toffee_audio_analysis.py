"""Test signals and analysis for Toffee's audio path (issue #129).

  python toffee_audio_analysis.py signals <folder> [--rate 48000]
      Writes the test signals as 32-bit float stereo WAV files, each with a JSON file that
      lists its parts (frequency, level, time).

  python toffee_audio_analysis.py analyze <run-folder> <signal.json>
      Reads one run of toffee_audio_probe (reference.wav, toffee_gain*_capture.wav,
      toffee_gain*_decoded.wav) and prints, per stage, how far the signal is off:
        windows  reference (device mix, before conversion) -> Toffee's 24 kHz capture at gain 100 %
        boost    the same at another gain, against the ideal signal scaled by that gain
        adpcm    Toffee's capture -> after Toffee's ADPCM encoder and the firmware's decoder
        total    the ideal signal -> what the bridge sends to the GamePad
      The ideal 24 kHz signal is the reference, low-pass filtered (Kaiser window, flat to
      11 kHz, at least 120 dB down from 12 kHz) and decimated.

  python toffee_audio_analysis.py import <audio file> <folder> [--rate 48000]
      Converts any audio file (via ffmpeg) into a signal for the probe, with its JSON file.

  python toffee_audio_analysis.py recording <run-folder> [--gain 2]
      Compares a recording at the GamePad's headphone output (probe --record) with what Toffee
      sends and with the ideal signal: clock drift, time jumps, SINAD by band, energy above 12 kHz.

  python toffee_audio_analysis.py acoustic-tones <run-folder> <signal.json> [--gain 2]
      For tone signals recorded through the GamePad's speaker and a microphone: per tone the
      rest of the band, the harmonics and the line at 24 kHz - f, against the room before the
      signal. Needs no time alignment, as a linear path creates no new frequencies.

  python toffee_audio_analysis.py ways <signals-folder> <toffee_audio_probe.exe> <work-folder> [names]
      Runs each signal through the ways of issue #129 offline (PCM, ADPCM with Toffee's encoder
      and with look-ahead, mu-law, A-law, at 24 and 48 kHz) and prints the SNR by band.

  python toffee_audio_analysis.py adpcm-check <capture.wav> <decoded.wav>
      Runs a capture through the Python port of Toffee's ADPCM (as in issue #119) and reports
      whether it matches Toffee's own decoder output sample for sample.

Only numpy is needed (and ffmpeg for import).
"""

import json
import struct
import sys
from pathlib import Path

import numpy as np

TOFFEE_RATE = 24000
CHUNK_FRAMES = 960 // 4
BANDS = [(20, 500), (500, 2000), (2000, 5000), (5000, 8000), (8000, 11000), (11000, 12000)]


# --- WAV files ---------------------------------------------------------------------------

def read_wav(path):
    data = Path(path).read_bytes()
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError(f"{path}: not a WAV file")
    at, fmt, body = 12, None, None
    while at + 8 <= len(data):
        tag, size = data[at:at + 4], struct.unpack_from("<I", data, at + 4)[0]
        chunk = data[at + 8:at + 8 + size]
        if tag == b"fmt ":
            fmt = struct.unpack_from("<HHIIHH", chunk)
            if fmt[0] == 0xFFFE:
                fmt = (struct.unpack_from("<H", chunk, 24)[0],) + fmt[1:]
        elif tag == b"data":
            body = chunk
        at += 8 + size + (size & 1)
    tag, channels, rate, _, _, bits = fmt
    if tag == 3 and bits == 32:
        x = np.frombuffer(body, dtype="<f4").astype(np.float64)
    elif tag == 1 and bits == 16:
        x = np.frombuffer(body, dtype="<i2").astype(np.float64) / 32768.0
    else:
        raise ValueError(f"{path}: format {tag}/{bits} bit not supported")
    return rate, x[:len(x) // channels * channels].reshape(-1, channels)


def write_wav(path, rate, x, float32=True):
    if float32:
        body, tag, bits = x.astype("<f4").tobytes(), 3, 32
    else:
        body, tag, bits = np.clip(np.round(x * 32768), -32768, 32767).astype("<i2").tobytes(), 1, 16
    channels = x.shape[1]
    align = channels * bits // 8
    header = b"RIFF" + struct.pack("<I", 36 + len(body)) + b"WAVEfmt " + struct.pack(
        "<IHHIIHH", 16, tag, channels, rate, rate * align, align, bits) + b"data" + struct.pack("<I", len(body))
    Path(path).write_bytes(header + body)


# --- Test signals -------------------------------------------------------------------------

def db_to_amp(db):
    return 10 ** (db / 20)


def tone_parts(parts, rate, gap=0.25):
    """parts: list of (frequency, level dBFS, seconds). Returns signal and part list."""
    out, listed, t0 = [], [], 0.0
    for freq, level, seconds in parts:
        n = int(rate * seconds)
        t = np.arange(n) / rate
        ramp = np.minimum(1, np.minimum(t, seconds - t) / 0.01)  # 10 ms fades, no clicks
        out.append(db_to_amp(level) * ramp * np.sin(2 * np.pi * freq * t))
        listed.append({"freq": freq, "level": level, "start": t0, "seconds": seconds})
        out.append(np.zeros(int(rate * gap)))
        t0 += seconds + gap
    x = np.concatenate(out)
    return np.stack([x, x], axis=1), listed


def music_like(rate):
    """The synthetic 'music_like' of issue #119, generated at the given rate."""
    rng = np.random.default_rng(119)
    total = np.zeros((int(rate * 8), 2))
    notes = [262, 330, 392, 523, 494, 392, 330, 294, 262, 196, 247, 294, 349, 440, 392, 330]
    for n, f in enumerate(notes):
        start = int(n * 0.25 * rate)
        tt = np.arange(int(rate * 1.0)) / rate
        tone = sum(np.sin(2 * np.pi * f * h * tt) / h for h in range(1, 9) if f * h < 11500)
        tone *= np.exp(-tt * 5)
        gain = 1.0 if n < 8 else db_to_amp(-24)
        pan = 0.3 + 0.4 * (n % 2)
        end = min(start + len(tt), len(total))
        total[start:end, 0] += gain * (1 - pan) * tone[:end - start]
        total[start:end, 1] += gain * pan * tone[:end - start]
    for n in range(16):
        start = int((n * 0.5 + 0.125) * rate)
        burst = rng.standard_normal(int(rate * 0.05)) * np.exp(-np.arange(int(rate * 0.05)) / rate * 60)
        burst = np.diff(burst, prepend=0) * (1.0 if n < 8 else db_to_amp(-24))
        total[start:start + len(burst)] += 0.3 * burst[:, None]
    # Above 12 kHz the 24 kHz path carries nothing; keep it in, as real sound has it too.
    return total * db_to_amp(-6) / np.max(np.abs(total))


def make_signals(folder, rate):
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    signals = {}
    signals["sine_1k"] = tone_parts([(1000, -12, 5.0)], rate)
    signals["tones_1k_levels"] = tone_parts(
        [(1000, level, 1.0) for level in (-30, -24, -18, -12, -9, -6, -3, -1)], rate)
    signals["tones_hf"] = tone_parts(
        [(f, -12, 0.75) for f in (1000, 5000, 9000, 10000, 11000, 11500, 12500, 13000, 14000, 15000,
                                  16000, 18000, 20000, 22000)], rate)
    rng = np.random.default_rng(129)
    noise = rng.standard_normal((rate * 6, 2)) * db_to_amp(-20)
    signals["noise_white"] = (noise, [{"kind": "noise", "start": 0.0, "seconds": 6.0}])
    seconds, f0, f1 = 8.0, 50.0, 11000.0
    t = np.arange(int(rate * seconds)) / rate
    k = np.log(f1 / f0)
    sweep = db_to_amp(-12) * np.sin(2 * np.pi * f0 * seconds / k * (np.exp(t / seconds * k) - 1))
    signals["sweep_50-11k"] = (np.stack([sweep, sweep], axis=1), [{"kind": "sweep", "start": 0.0, "seconds": seconds}])
    signals["music_like"] = (music_like(rate), [{"kind": "music", "start": 0.0, "seconds": 8.0}])
    for name, (x, parts) in signals.items():
        write_wav(folder / f"{name}.wav", rate, x)
        (folder / f"{name}.json").write_text(json.dumps({"name": name, "rate": rate, "parts": parts}, indent=1))
        print(f"{name}.wav: {len(x) / rate:.1f} s, peak {20 * np.log10(np.max(np.abs(x))):.1f} dBFS")


def import_file(src, folder, rate):
    """Any audio file -> <name>.wav at the given rate via ffmpeg, plus its JSON file."""
    import subprocess
    src = Path(src)
    name = "music_" + "".join(c if c.isalnum() else "_" for c in src.stem)[:40]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(src), "-ac", "2", "-ar", str(rate),
                          "-f", "f32le", "-"], check=True, capture_output=True).stdout
    x = np.frombuffer(raw, dtype="<f4").astype(np.float64).reshape(-1, 2)
    write_wav(Path(folder) / f"{name}.wav", rate, x)
    (Path(folder) / f"{name}.json").write_text(json.dumps(
        {"name": name, "rate": rate, "parts": [{"kind": "music", "start": 0.0, "seconds": len(x) / rate}]}, indent=1))
    print(f"{name}.wav: {len(x) / rate:.1f} s, peak {20 * np.log10(np.max(np.abs(x))):.1f} dBFS")


# --- Signal processing --------------------------------------------------------------------

def kaiser_lowpass(taps, cutoff, rate, atten=130.0):
    beta = 0.1102 * (atten - 8.7)
    n = np.arange(taps) - (taps - 1) / 2
    h = np.sinc(2 * cutoff / rate * n) * np.kaiser(taps, beta)
    return h / np.sum(h)


def ideal_24k(reference, rate):
    """High-quality resampling to 24 kHz: flat to 11 kHz, >=120 dB down from 12 kHz."""
    if rate % TOFFEE_RATE:
        raise ValueError("reference rate must be a multiple of 24 kHz")
    factor = rate // TOFFEE_RATE
    # Transition 11.0 to 12.0 kHz; length from Kaiser's formula for 130 dB, rounded up.
    taps = int(np.ceil((130 - 7.95) / (14.36 * 1000 / rate))) | 1
    h = kaiser_lowpass(taps, 11500, rate)
    y = np.stack([np.convolve(reference[:, c], h, mode="same") for c in range(reference.shape[1])], axis=1)
    return y[::factor]


def onset(x, rate=TOFFEE_RATE, threshold_db=-45):
    """Start of the signal: first point where the RMS over 10 ms exceeds the threshold.

    A plain peak threshold is not enough: the device can deliver a single stray sample when
    playback starts (seen on CABLE Input, about -24 dBFS, 0.5 s before the signal)."""
    width = rate // 100
    power = np.convolve(np.mean(x ** 2, axis=1), np.ones(width) / width, mode="valid")
    hits = np.nonzero(power > db_to_amp(threshold_db) ** 2)[0]
    return int(hits[0]) + width // 2 if len(hits) else 0


def lag(a, b):
    """Delay d (in samples, fractional) such that b[n] ~ a[n - d]."""
    a, b = a.sum(axis=1), b.sum(axis=1)
    n = 1 << int(np.ceil(np.log2(len(a) + len(b))))
    c = np.fft.irfft(np.conj(np.fft.rfft(a, n)) * np.fft.rfft(b, n), n)
    i = int(np.argmax(c))
    y0, y1, y2 = c[i - 1], c[i], c[(i + 1) % n]
    frac = 0.5 * (y0 - y2) / (y0 - 2 * y1 + y2) if (y0 - 2 * y1 + y2) else 0.0
    d = i + frac
    return d - n if d > n / 2 else d


def shift(x, d):
    """x delayed by d samples (fractional), circular; callers keep silence at both ends."""
    n = len(x)
    f = np.fft.rfftfreq(n)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * np.exp(-2j * np.pi * f * d)[:, None], n, axis=0)


def welch(x, y, nper=4096):
    hop = nper // 2
    w = np.hanning(nper)
    sxx = syy = sxy = 0
    for s in range(0, len(x) - nper + 1, hop):
        X = np.fft.rfft(x[s:s + nper] * w[:, None], axis=0)
        Y = np.fft.rfft(y[s:s + nper] * w[:, None], axis=0)
        sxx = sxx + np.abs(X) ** 2
        syy = syy + np.abs(Y) ** 2
        sxy = sxy + np.conj(X) * Y
    return np.fft.rfftfreq(nper, 1 / TOFFEE_RATE), sxx, syy, sxy


def snr_db(signal_power, error_power):
    return 10 * np.log10(signal_power / error_power) if error_power > 0 else float("inf")


def compare(ideal, out):
    """Aligns out to ideal (delay and gain), returns overall and per-band figures.

    snr: signal to everything that differs, linear filtering included.
    sinad: signal to the part of out that is not a linear function of ideal (coherence),
           i.e. noise, distortion and aliasing; per band and overall.
    """
    # Both streams start and end at different times: align on the full length first, with
    # zero padding so the circular shift cannot wrap, then compare over the length of out.
    d = lag(ideal, out)
    padded = np.zeros((len(ideal) + len(out), ideal.shape[1]))
    padded[:len(ideal)] = ideal
    aligned = shift(padded, d)[:len(out)]
    gain = np.sum(aligned * out) / np.sum(aligned * aligned)
    ref = gain * aligned
    err = out - ref
    f, sxx, syy, sxy = welch(ref, out)
    coh = np.abs(sxy) ** 2 / np.maximum(sxx * syy, 1e-300)
    coherent = (coh * syy).sum(axis=1)
    incoherent = ((1 - coh) * syy).sum(axis=1)
    _, see, _, _ = welch(err, err)
    see = see.sum(axis=1)
    srr = sxx.sum(axis=1)
    bands = {}
    for lo, hi in BANDS:
        m = (f >= lo) & (f < hi)
        bands[f"{lo}-{hi}"] = {
            "level_db": 10 * np.log10(max(srr[m].sum(), 1e-300) / srr.sum()),
            "snr_db": snr_db(srr[m].sum(), see[m].sum()),
            "sinad_db": snr_db(coherent[m].sum(), incoherent[m].sum()),
        }
    m = f < 11000
    return {"delay": d, "gain": gain, "snr_db": snr_db(np.sum(ref ** 2), np.sum(err ** 2)),
            "sinad_db": snr_db(coherent[m].sum(), incoherent[m].sum()), "bands": bands}


def sine_fit(x, freq, rate):
    t = np.arange(len(x)) / rate
    basis = np.stack([np.cos(2 * np.pi * freq * t), np.sin(2 * np.pi * freq * t), np.ones_like(t)], axis=1)
    coef, *_ = np.linalg.lstsq(basis, x, rcond=None)
    return np.hypot(coef[0], coef[1]), x - basis @ coef


def peak(x, rate):
    w = np.blackman(len(x))
    spectrum = np.abs(np.fft.rfft(x * w)) / (np.sum(w) / 2)
    i = int(np.argmax(spectrum))
    return np.fft.rfftfreq(len(x), 1 / rate)[i], 20 * np.log10(max(spectrum[i], 1e-12))


def tone_table(stream, rate, parts, start):
    """Per part: level of the tone, THD+N, and the strongest other component."""
    rows = []
    for p in parts:
        a = start + int((p["start"] + 0.2 * p["seconds"]) * rate)
        b = start + int((p["start"] + 0.8 * p["seconds"]) * rate)
        x = stream[a:b].mean(axis=1)
        row = {"freq": p["freq"], "in_dbfs": p["level"]}
        if p["freq"] < rate / 2:
            amp, resid = sine_fit(x, p["freq"], rate)
            row["out_dbfs"] = 20 * np.log10(max(amp, 1e-12))
            row["thdn_db"] = 20 * np.log10(max(np.sqrt(np.mean(resid ** 2)) * np.sqrt(2) / max(amp, 1e-12), 1e-12))
            row["spur_hz"], row["spur_dbfs"] = peak(resid, rate)
        else:
            row["out_dbfs"] = None
            row["rms_dbfs"] = 20 * np.log10(max(np.sqrt(np.mean(x ** 2)) * np.sqrt(2), 1e-12))
            row["spur_hz"], row["spur_dbfs"] = peak(x, rate)
        rows.append(row)
    return rows


# --- Analysis -----------------------------------------------------------------------------

def load_run(folder):
    folder = Path(folder)
    meta = json.loads((folder / "probe.json").read_text())
    ref_rate, reference = read_wav(folder / "reference.wav")
    runs = {}
    for run in meta["runs"]:
        _, capture = read_wav(folder / f"{run['name']}_capture.wav")
        _, decoded = read_wav(folder / f"{run['name']}_decoded.wav")
        runs[run["gain"]] = (capture, decoded)
    return meta, ref_rate, reference[:, :2], runs


def fmt(v, width=6, digits=1):
    return f"{v:{width}.{digits}f}" if isinstance(v, (int, float)) and v is not None else " " * (width - 1) + "-"


def analyze(folder, signal_json):
    meta, ref_rate, reference, runs = load_run(folder)
    signal = json.loads(Path(signal_json).read_text())
    rate_in = signal["rate"]
    _, source = read_wav(Path(signal_json).with_suffix(".wav"))
    result = {"signal": signal["name"], "device": meta["device"], "toffee_commit": meta["toffee_commit"],
              "mix_rate": meta["mix_rate"]}
    # Is the device path unity? Compare the reference with the file that was played.
    if ref_rate == rate_in:
        result["reference_vs_file"] = compare(source, reference)
    ideal = ideal_24k(reference, ref_rate)
    print(f"Signal {signal['name']}, device {meta['device']}, mix {meta['mix_rate']} Hz, Toffee {meta['toffee_commit'][:7]}")
    if "reference_vs_file" in result:
        r = result["reference_vs_file"]
        print(f"  device mix vs played file: gain {20 * np.log10(r['gain']):+.2f} dB, SNR {r['snr_db']:.1f} dB")

    stages = {}
    for gain, (capture, decoded) in sorted(runs.items()):
        tag = f"{round(gain * 100)} %"
        stages[tag] = {
            "windows+boost": compare(ideal * gain, capture),
            "adpcm": adpcm_figures(capture, decoded),
            "total": compare(ideal * gain, decoded),
        }
    result["stages"] = stages

    tones = [p for p in signal["parts"] if "freq" in p]
    if tones:
        result["tones"] = {}
        ideal_start = onset(ideal)
        result["tones"]["ideal"] = tone_table(ideal, TOFFEE_RATE, tones, ideal_start)
        for gain, (capture, decoded) in sorted(runs.items()):
            tag = f"{round(gain * 100)} %"
            start = onset(capture)
            result["tones"][f"capture {tag}"] = tone_table(capture, TOFFEE_RATE, tones, start)
            result["tones"][f"decoded {tag}"] = tone_table(decoded, TOFFEE_RATE, tones, start)
        print_tones(result["tones"])
    print_stages(stages)
    out = Path(folder) / "analysis.json"
    out.write_text(json.dumps(result, indent=1, default=float))
    return result


def adpcm_figures(capture, decoded):
    """Capture and decoder output are sample-aligned: error is the plain difference."""
    n = min(len(capture), len(decoded))
    x, e = capture[:n], decoded[:n] - capture[:n]
    f, sxx, _, _ = welch(x, x)
    _, see, _, _ = welch(e, e)
    sxx, see = sxx.sum(axis=1), see.sum(axis=1)
    bands = {}
    for lo, hi in BANDS:
        m = (f >= lo) & (f < hi)
        bands[f"{lo}-{hi}"] = {"level_db": 10 * np.log10(max(sxx[m].sum(), 1e-300) / sxx.sum()),
                               "snr_db": snr_db(sxx[m].sum(), see[m].sum())}
    return {"snr_db": snr_db(np.sum(x ** 2), np.sum(e ** 2)),
            "max_error_dbfs": 20 * np.log10(max(np.max(np.abs(e)), 1 / 32768)),
            "error_dbfs_rms": 10 * np.log10(max(np.mean(e ** 2), 1e-300)), "bands": bands}


def print_stages(stages):
    print("\n  Stage figures (dB; SNR: all deviation, SINAD: noise+distortion+aliasing only)")
    for tag, s in stages.items():
        w, a, t = s["windows+boost"], s["adpcm"], s["total"]
        print(f"  gain {tag}: Windows+boost SNR {w['snr_db']:5.1f} SINAD {w['sinad_db']:5.1f} | "
              f"ADPCM SNR {a['snr_db']:5.1f} | total SNR {t['snr_db']:5.1f} SINAD {t['sinad_db']:5.1f}")
        print("     band (Hz)      level   Win+boost SINAD   ADPCM SNR   total SINAD")
        for band in w["bands"]:
            print(f"     {band:>11}  {w['bands'][band]['level_db']:6.1f}   {w['bands'][band]['sinad_db']:14.1f}  "
                  f"{a['bands'][band]['snr_db']:10.1f}  {t['bands'][band]['sinad_db']:12.1f}")


def print_tones(tones):
    names = list(tones)
    print("\n  Tones: output level dBFS / THD+N dB / strongest other component (Hz, dBFS)")
    print("    freq    in  " + "".join(f"| {n:^30} " for n in names))
    for i, row in enumerate(tones[names[0]]):
        line = f"  {row['freq']:6d} {row['in_dbfs']:5d}  "
        for n in names:
            r = tones[n][i]
            if r["out_dbfs"] is not None:
                line += f"| {fmt(r['out_dbfs'])} {fmt(r['thdn_db'])} {r['spur_hz']:7.0f} {fmt(r['spur_dbfs'])} "
            else:
                line += f"| rms {fmt(r['rms_dbfs'])}      {r['spur_hz']:7.0f} {fmt(r['spur_dbfs'])} "
        print(line)


# --- Python port of Toffee's ADPCM (issue #119) -------------------------------------------

STEPS = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80,
    88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598,
    658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
    3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289,
    16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
INDEX_CHANGE = [-1, -1, -1, -1, 2, 4, 6, 8]


def decode_nibble(state, nibble):
    step = STEPS[state[1]]
    diff = step >> 3
    if nibble & 4:
        diff += step
    if nibble & 2:
        diff += step >> 1
    if nibble & 1:
        diff += step >> 2
    predictor = state[0] + (-diff if nibble & 8 else diff)
    state[0] = max(-32768, min(32767, predictor))
    state[1] = max(0, min(88, state[1] + INDEX_CHANGE[nibble & 7]))
    return state[0]


def encode_sample(state, sample):
    step = STEPS[state[1]]
    diff = sample - state[0]
    nibble = 0
    if diff < 0:
        nibble, diff = 8, -diff
    if diff >= step:
        nibble |= 4
        diff -= step
    if diff >= step >> 1:
        nibble |= 2
        diff -= step >> 1
    if diff >= step >> 2:
        nibble |= 1
    decode_nibble(state, nibble)
    return nibble


def adpcm_roundtrip(pcm):
    encoder = [[0, 0], [0, 0]]
    chunks = len(pcm) // CHUNK_FRAMES
    out = np.zeros((chunks * CHUNK_FRAMES, 2), dtype=np.int64)
    for c in range(chunks):
        block = pcm[c * CHUNK_FRAMES:(c + 1) * CHUNK_FRAMES].tolist()
        decoder = [list(encoder[0]), list(encoder[1])]
        nibbles = [(encode_sample(encoder[0], l), encode_sample(encoder[1], r)) for l, r in block]
        for i, (nl, nr) in enumerate(nibbles):
            out[c * CHUNK_FRAMES + i] = (decode_nibble(decoder[0], nl), decode_nibble(decoder[1], nr))
    return out


def adpcm_check(capture_path, decoded_path):
    _, capture = read_wav(capture_path)
    _, decoded = read_wav(decoded_path)
    pcm = np.round(capture * 32768).astype(np.int64)
    port = adpcm_roundtrip(pcm)
    toffee = np.round(decoded * 32768).astype(np.int64)[:len(port)]
    same = np.array_equal(port, toffee)
    print(f"{len(port)} frames: Python port {'matches' if same else 'DIFFERS from'} Toffee's decoder output"
          + ("" if same else f" ({np.count_nonzero(port != toffee)} samples differ)"))
    return same


# --- Recording at the GamePad's headphone output ------------------------------------------

def resample_fft(x, n_out):
    """Band-limited resampling of a whole signal to n_out samples (periodic, so keep silence at the ends)."""
    n = len(x)
    X = np.fft.rfft(x, axis=0)
    m = n_out // 2 + 1
    Y = np.zeros((m,) + X.shape[1:], dtype=complex)
    k = min(m, X.shape[0])
    Y[:k] = X[:k]
    return np.fft.irfft(Y, n_out, axis=0) * (n_out / n)


def window_lags(a, b, rate, start_lag, window=1.0, search=0.02):
    """Local delay of b against a in windows of `window` s, searched +-`search` s around start_lag."""
    w, s = int(rate * window), int(rate * search)
    out = []
    for begin in range(0, len(a) - w, w // 2):
        seg_a = a[begin:begin + w]
        if np.sqrt(np.mean(seg_a ** 2)) < 1e-3:
            continue
        lo = begin + int(round(start_lag)) - s
        if lo < 0 or lo + w + 2 * s > len(b):
            continue
        seg_b = b[lo:lo + w + 2 * s]
        n = 1 << int(np.ceil(np.log2(len(seg_b) + w)))
        c = np.fft.irfft(np.conj(np.fft.rfft(seg_a, n)) * np.fft.rfft(seg_b, n), n)[:2 * s + 1]
        i = int(np.argmax(c))
        if 0 < i < 2 * s:
            y0, y1, y2 = c[i - 1], c[i], c[i + 1]
            frac = 0.5 * (y0 - y2) / (y0 - 2 * y1 + y2)
            out.append((begin + w / 2, lo - begin + i + frac, c[i] / np.sqrt(np.sum(seg_a ** 2) * np.sum(seg_b[i:i + w] ** 2))))
    return np.array(out)


def align_recording(pred, rec, rate):
    """pred and rec are mono at the same rate. Returns pred stretched and shifted onto rec, and the fit."""
    coarse = lag(pred[:, None], rec[:, None])
    lags = window_lags(pred, rec, rate, coarse)
    good = lags[lags[:, 2] > 0.5] if len(lags) else lags
    if len(good) < 3:
        raise ValueError("recording does not match the prediction (too few windows correlate)")
    # Robust line through the local delays: the clocks of PC, bridge and GamePad drift apart slowly.
    slope, offset = np.polyfit(good[:, 0], good[:, 1], 1)
    resid = good[:, 1] - (offset + slope * good[:, 0])
    keep = np.abs(resid) < max(3 * np.median(np.abs(resid)), 0.05)
    slope, offset = np.polyfit(good[keep, 0], good[keep, 1], 1)
    stretched = resample_fft(pred, int(round(len(pred) * (1 + slope))))
    padded = np.zeros(len(rec) + len(stretched))
    padded[:len(stretched)] = stretched
    shifted = shift(padded[:, None], offset)[:len(rec), 0]
    # Windows far off the line mean a jump in time: lost or repeated audio on the way.
    jumps = np.abs(good[:, 1] - (offset + slope * good[:, 0]))
    return shifted, {"drift_ppm": slope * 1e6, "offset_samples": offset, "windows": len(good),
                     "windows_off_by_more_than_2_samples": int(np.sum(jumps > 2)),
                     "max_window_deviation_samples": float(np.max(jumps[jumps <= 2])) if np.any(jumps <= 2) else 0.0}


def sinad_bands(ref, out, rate, bands, nper=8192):
    f, sxx, syy, sxy = welch_rate(ref[:, None], out[:, None], rate, nper)
    sxx, syy, sxy = sxx[:, 0], syy[:, 0], sxy[:, 0]
    coh = np.abs(sxy) ** 2 / np.maximum(sxx * syy, 1e-300)
    result = {}
    for lo, hi in bands:
        m = (f >= lo) & (f < hi)
        result[f"{lo}-{hi}"] = snr_db((coh * syy)[m].sum(), ((1 - coh) * syy)[m].sum())
    return result


REC_BANDS = [(100, 500), (500, 2000), (2000, 5000), (5000, 8000), (8000, 11000), (100, 11000)]


def analyze_recording(folder, gain=2.0):
    """Recording at the GamePad against the prediction (what Toffee sends) and the ideal signal."""
    folder = Path(folder)
    meta, ref_rate, reference, runs = load_run(folder)
    rec_rate, rec = read_wav(folder / "recording.wav")
    capture, decoded = runs[gain]
    ideal = ideal_24k(reference, ref_rate) * gain
    n_up = lambda x: resample_fft(x, int(round(len(x) * rec_rate / TOFFEE_RATE)))
    # Which channel of the prediction matches the (often mono) recording best?
    best = None
    for rc in range(rec.shape[1]):
        r = rec[:, rc]
        if np.sqrt(np.mean(r ** 2)) < 1e-5:
            continue
        for label, pc in (("left", decoded[:, 0]), ("right", decoded[:, 1]), ("mean", decoded.mean(axis=1))):
            up = n_up(pc)
            try:
                aligned, fit = align_recording(up, r, rec_rate)
            except ValueError:
                continue
            g = np.sum(aligned * r) / np.sum(aligned ** 2)
            snr = snr_db(np.sum((g * aligned) ** 2), np.sum((r - g * aligned) ** 2))
            if best is None or snr > best[0]:
                best = (snr, rc, label, aligned, fit, g)
    if best is None:
        raise ValueError("no channel of the recording matches the prediction")
    snr, rc, label, pred_al, fit, g = best
    r = rec[:, rc]
    channel = {"left": 0, "right": 1}.get(label)
    pick = (lambda x: x[:, channel]) if channel is not None else (lambda x: x.mean(axis=1))
    # The ideal signal goes through the same stretch and shift as the prediction.
    ideal_up = n_up(pick(ideal))
    stretched = resample_fft(ideal_up, int(round(len(ideal_up) * (1 + fit["drift_ppm"] / 1e6))))
    # Ideal and decoded come from different captures; align ideal onto the aligned prediction.
    d = lag(stretched[:, None], pred_al[:, None])
    padded = np.zeros(len(pred_al) + len(stretched))
    padded[:len(stretched)] = stretched
    ideal_al = shift(padded[:, None], d)[:len(pred_al), 0]
    active = np.abs(pred_al) > 0
    first, last = np.argmax(active), len(active) - np.argmax(active[::-1])
    sl = slice(first, last)
    quiet = r[: max(first - rec_rate // 10, 0)]
    result = {
        "recording_device": meta.get("recording_device"), "recording_rate": rec_rate, "recording_raw": meta.get("recording_raw"),
        "recording_channel": rc, "prediction_channel": label, "gain": gain, "fit": fit,
        "level_recording_dbfs": 20 * np.log10(np.sqrt(np.mean(r[sl] ** 2))),
        "noise_floor_dbfs": 20 * np.log10(np.sqrt(np.mean(quiet ** 2))) if len(quiet) > rec_rate // 10 else None,
        "sinad_recording_vs_prediction": sinad_bands(pred_al[sl], r[sl], rec_rate, REC_BANDS),
        "sinad_recording_vs_ideal": sinad_bands(ideal_al[sl], r[sl], rec_rate, REC_BANDS),
        "sinad_prediction_vs_ideal": sinad_bands(ideal_al[sl], pred_al[sl], rec_rate, REC_BANDS),
    }
    # Above 12 kHz the prediction is empty: anything there comes from the GamePad (images) or noise.
    f, srr, _, _ = welch_rate(r[sl, None], r[sl, None], rec_rate, 8192)
    srr = srr[:, 0]
    result["recording_above_12k_db"] = 10 * np.log10(srr[(f >= 12500) & (f < 20000)].sum() / srr[(f >= 100) & (f < 11000)].sum())
    print(f"Recording {result['recording_device']} ({rec_rate} Hz, raw {result['recording_raw']}), channel {rc} ~ prediction {label}")
    print(f"  level {result['level_recording_dbfs']:.1f} dBFS, noise floor before the signal "
          f"{fmt(result['noise_floor_dbfs'])} dBFS, clock drift {fit['drift_ppm']:.1f} ppm, "
          f"{fit['windows']} windows, {fit['windows_off_by_more_than_2_samples']} off by more than 2 samples, "
          f"the others within {fit['max_window_deviation_samples']:.2f}")
    print(f"  energy 12.5-20 kHz vs 0.1-11 kHz in the recording: {result['recording_above_12k_db']:.1f} dB")
    print("  SINAD by band (dB):      " + " ".join(f"{b:>10}" for b in result["sinad_recording_vs_prediction"]))
    for key, label_ in (("sinad_recording_vs_prediction", "recording vs prediction"),
                        ("sinad_recording_vs_ideal", "recording vs ideal"),
                        ("sinad_prediction_vs_ideal", "prediction vs ideal")):
        print(f"  {label_:24} " + " ".join(f"{v:10.1f}" for v in result[key].values()))
    (folder / "recording_analysis.json").write_text(json.dumps(result, indent=1, default=float))
    return result


def blackman_harris(n):
    k = 2 * np.pi * np.arange(n) / (n - 1)
    return 0.35875 - 0.48829 * np.cos(k) + 0.14128 * np.cos(2 * k) - 0.01168 * np.cos(3 * k)


def tone_spectrum_figures(x, rate, freq, band=(200, 11000), notch=80.0, line=20.0):
    """For one steady tone: power of the tone, of its harmonics inside the band, of the rest of
    the band (noise, ADPCM error, intermodulation), and of the line at 24 kHz - freq.

    Works without time alignment and without knowing the transfer function of speaker, room
    and microphone, because a linear system creates no new frequencies. Values are powers."""
    w = blackman_harris(len(x))
    p = np.abs(np.fft.rfft((x - np.mean(x)) * w)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / rate)
    near = lambda c, width: np.abs(f - c) <= width
    tone = p[near(freq, line)].sum()
    in_band = (f >= band[0]) & (f < band[1])
    harmonic_mask = np.zeros_like(in_band)
    for k in range(2, int(band[1] // freq) + 1):
        harmonic_mask |= near(k * freq, notch)
    rest_mask = in_band & ~near(freq, notch) & ~harmonic_mask
    image = TOFFEE_RATE - freq
    return {"tone": tone, "harmonics": p[in_band & harmonic_mask].sum(), "rest": p[rest_mask].sum(),
            "image": p[near(image, line)].sum() if image < rate / 2 else float("nan")}


def acoustic_tones(folder, signal_json, gain=2.0):
    """Tone signals played on the GamePad and recorded through the air (speaker, room, microphone).

    Per tone, relative to the tone itself:
      rest:      everything in 200 Hz - 11 kHz that is neither the tone nor a harmonic of it
      harmonics: harmonics of the tone inside that band (the small speaker makes these, too)
      image:     the line at 24 kHz - f, which a 24 kHz playback without a good
                 reconstruction filter leaves behind
    for the recording, for the room before the signal (floor), for what Toffee sends
    (prediction) and for the ideal 24 kHz signal."""
    folder = Path(folder)
    parts = json.loads(Path(signal_json).read_text())["parts"]
    meta, ref_rate, reference, runs = load_run(folder)
    rec_rate, rec = read_wav(folder / "recording.wav")
    _, decoded = runs[gain]
    ideal = ideal_24k(reference, ref_rate) * gain
    # The loudest microphone channel during the signal.
    channel = int(np.argmax(np.mean(rec[rec_rate:] ** 2, axis=0)))
    r = rec[:, channel:channel + 1]
    # Fan and room noise sit mostly below 4 kHz, so find the start on the first tone alone:
    # its narrow-band envelope (complex demodulation, 20 ms average) rising 20 dB above the
    # envelope in the silence before playback (0.2 to 0.7 s; playback starts after 1 s).
    t = np.arange(len(r)) / rec_rate
    env = np.abs(np.convolve(r[:, 0] * np.exp(-2j * np.pi * parts[0]["freq"] * t),
                             np.ones(rec_rate // 50) / (rec_rate // 50), mode="same"))
    quiet_env = np.median(env[int(0.2 * rec_rate):int(0.7 * rec_rate)])
    rec_start = int(np.argmax(env[int(0.7 * rec_rate):] > 10 * quiet_env)) + int(0.7 * rec_rate) - rec_rate // 100
    lead = r[int(0.2 * rec_rate):max(int(0.2 * rec_rate) + 1, rec_start - rec_rate // 10), 0]
    floor_db = 10 * np.log10(np.mean(lead ** 2))
    starts = {"recording": (rec_start, rec_rate, r[:, 0]),
              "prediction": (onset(decoded, TOFFEE_RATE), TOFFEE_RATE, decoded.mean(axis=1)),
              "ideal": (onset(ideal, TOFFEE_RATE), TOFFEE_RATE, ideal.mean(axis=1))}
    rel = lambda a, b: 10 * np.log10(a / b) if a > 0 and b > 0 else float("nan")
    rows = []
    for part in parts:
        freq = part.get("freq")
        if not freq or freq >= 11500:
            continue
        row = {"freq": freq, "in_dbfs": part["level"]}
        for name, (start, rate, x) in starts.items():
            a = start + int((part["start"] + 0.2 * part["seconds"]) * rate)
            b = start + int((part["start"] + 0.8 * part["seconds"]) * rate)
            fig = tone_spectrum_figures(x[a:b], rate, freq)
            # Tone amplitude in dBFS from the windowed line power (coherent gain of the window).
            row[name] = {"tone_dbfs": 10 * np.log10(fig["tone"] * 4 / np.sum(blackman_harris(b - a)) ** 2 / 2.7),
                         "rest_db": rel(fig["rest"], fig["tone"]), "harmonics_db": rel(fig["harmonics"], fig["tone"])}
            if name == "recording":
                row[name]["image_db"] = rel(fig["image"], fig["tone"])
                quiet = tone_spectrum_figures(lead[:b - a] if len(lead) >= b - a else
                                              np.pad(lead, (0, b - a - len(lead))), rate, freq)
                row["floor"] = {"rest_db": rel(quiet["rest"], fig["tone"]), "image_db": rel(quiet["image"], fig["tone"])}
        rows.append(row)
    print(f"Recording {meta.get('recording_device')} channel {channel}, room before the signal {floor_db:.1f} dBFS RMS")
    print(f"  {'tone':>13} {'level':>6} | rest of 0.2-11 kHz vs tone (dB): {'rec':>6} {'floor':>6} {'sent':>6} {'ideal':>6}"
          f" | harmonics: {'rec':>6} {'sent':>6} | image at 24k-f: {'rec':>6} {'floor':>6}")
    for row in rows:
        rc, fl, pr, idl = row["recording"], row["floor"], row["prediction"], row["ideal"]
        print(f"  {row['freq']:6.0f} Hz {row['in_dbfs']:+4.0f} {rc['tone_dbfs']:6.1f} | {'':33}{rc['rest_db']:6.1f} {fl['rest_db']:6.1f} "
              f"{pr['rest_db']:6.1f} {idl['rest_db']:6.1f} | {'':11}{rc['harmonics_db']:6.1f} {pr['harmonics_db']:6.1f} | "
              f"{'':16}{rc['image_db']:6.1f} {fl['image_db']:6.1f}")
    (folder / "acoustic_tones.json").write_text(json.dumps({"channel": channel, "floor_dbfs": floor_db, "tones": rows},
                                                           indent=1, default=float))
    return rows


# --- Ways: other formats and encoders, offline ---------------------------------------------

SEG_A_END = np.array([0x1F, 0x3F, 0x7F, 0xFF, 0x1FF, 0x3FF, 0x7FF, 0xFFF])
SEG_U_END = np.array([0x3F, 0x7F, 0xFF, 0x1FF, 0x3FF, 0x7FF, 0xFFF, 0x1FFF])


def alaw_roundtrip(s):
    """ITU-T G.711 A-law, after the reference code by Sun Microsystems (g711.c)."""
    v = s.astype(np.int64) >> 3
    negative = v < 0
    v = np.where(negative, -v - 1, v)
    mask = np.where(negative, 0x55, 0xD5)
    seg = np.searchsorted(SEG_A_END, v, side="left")
    mantissa = np.where(seg < 2, (v >> 1) & 0xF, (v >> np.maximum(seg, 1)) & 0xF)
    code = np.where(seg >= 8, 0x7F, (np.minimum(seg, 7) << 4) | mantissa) ^ mask
    a = code ^ 0x55
    t = (a & 0xF) << 4
    seg = (a & 0x70) >> 4
    t = np.where(seg == 0, t + 8, (t + 0x108) << np.maximum(seg - 1, 0))
    return np.where(a & 0x80, t, -t)


def ulaw_roundtrip(s):
    """ITU-T G.711 mu-law, after the reference code by Sun Microsystems (g711.c)."""
    bias = 0x84
    v = s.astype(np.int64) >> 2
    negative = v < 0
    v = np.minimum(np.where(negative, -v, v), 8159) + (bias >> 2)
    mask = np.where(negative, 0x7F, 0xFF)
    seg = np.searchsorted(SEG_U_END, v, side="left")
    code = np.where(seg >= 8, 0x7F, (np.minimum(seg, 7) << 4) | ((v >> (np.minimum(seg, 7) + 1)) & 0xF)) ^ mask
    u = ~code & 0xFF
    t = (((u & 0xF) << 3) + bias) << ((u & 0x70) >> 4)
    return np.where(u & 0x80, bias - t, t - bias)


def band_snr(x, e, rate, bands):
    nper = 4096 if rate <= 24000 else 8192
    f, sxx, _, _ = welch_rate(x, x, rate, nper)
    _, see, _, _ = welch_rate(e, e, rate, nper)
    sxx, see = sxx.sum(axis=1), see.sum(axis=1)
    return {f"{lo}-{hi}": snr_db(sxx[(f >= lo) & (f < hi)].sum(), see[(f >= lo) & (f < hi)].sum())
            for lo, hi in bands if hi <= rate / 2}


def welch_rate(x, y, rate, nper):
    hop = nper // 2
    w = np.hanning(nper)
    sxx = syy = sxy = 0
    for s in range(0, len(x) - nper + 1, hop):
        X = np.fft.rfft(x[s:s + nper] * w[:, None], axis=0)
        Y = np.fft.rfft(y[s:s + nper] * w[:, None], axis=0)
        sxx, syy, sxy = sxx + np.abs(X) ** 2, syy + np.abs(Y) ** 2, sxy + np.conj(X) * Y
    return np.fft.rfftfreq(nper, 1 / rate), sxx, syy, sxy


WAY_BANDS = [(20, 500), (500, 2000), (2000, 5000), (5000, 8000), (8000, 11000), (12000, 20000)]


def ways(signals_folder, probe, work, names):
    """Each way on each signal, offline: codec error only, against the signal at the way's rate."""
    import subprocess
    work = Path(work)
    work.mkdir(parents=True, exist_ok=True)
    results = {}
    for name in names:
        rate, x48 = read_wav(Path(signals_folder) / f"{name}.wav")
        x24 = ideal_24k(x48, rate)
        pcm = {24000: np.clip(np.round(x24 * 32768), -32768, 32767).astype(np.int64),
               48000: np.clip(np.round(x48 * 32768), -32768, 32767).astype(np.int64)}
        above = 10 * np.log10(max(np.sum(x48 ** 2) - np.sum(x24 ** 2) * 2, 1e-30) / np.sum(x48 ** 2))
        rows = {}

        def adpcm(r, encoder):
            src, dst = work / f"{name}_{r}.wav", work / f"{name}_{r}_{encoder}.wav"
            write_wav(src, r, pcm[r] / 32768, float32=False)
            subprocess.run([probe, "--adpcm", str(src), str(dst), "--encoder", encoder], check=True)
            return np.round(read_wav(dst)[1] * 32768).astype(np.int64)

        for r in (24000, 48000):
            k = r // 1000
            x = pcm[r]
            outs = {f"PCM {k} kHz 16 bit": x,
                    f"ADPCM {k} kHz, Toffee encoder": adpcm(r, "toffee"),
                    f"ADPCM {k} kHz, look-ahead (beam 16)": adpcm(r, "beam16"),
                    f"mu-law {k} kHz": ulaw_roundtrip(x),
                    f"A-law {k} kHz": alaw_roundtrip(x)}
            if r == 24000:
                outs[f"ADPCM {k} kHz, greedy nearest (beam 1)"] = adpcm(r, "beam1")
                outs[f"ADPCM {k} kHz, look-ahead (beam 64)"] = adpcm(r, "beam64")
            for label, y in outs.items():
                n = min(len(x), len(y))
                xs, e = x[:n].astype(np.float64), (y[:n] - x[:n]).astype(np.float64)
                if label.startswith("PCM"):
                    # 16-bit PCM is the reference itself; its error is the rounding to 16 bit.
                    xf = (x24 if r == 24000 else x48)[:n] * 32768
                    xs, e = xf, x[:n] - xf
                below = band_snr(xs, e, r, [(20, 11000)])["20-11000"]
                rows[label] = {"snr_db": snr_db(np.sum(xs ** 2), np.sum(e ** 2)), "snr_below_11k_db": below,
                               "bands": band_snr(xs, e, r, WAY_BANDS)}
        results[name] = {"energy_above_11k5_db": above, "ways": rows}
        print(f"\n{name}: energy above the 24 kHz path's band {above:.1f} dB of the whole")
        print(f"  {'way':40} {'SNR':>6} {'<11k':>6}  " + " ".join(f"{lo//1000}-{hi//1000}k".rjust(7) for lo, hi in WAY_BANDS))
        for label, row in rows.items():
            print(f"  {label:40} {row['snr_db']:6.1f} {row['snr_below_11k_db']:6.1f}  " +
                  " ".join(f"{row['bands'].get(f'{lo}-{hi}', float('nan')):7.1f}" for lo, hi in WAY_BANDS))
    (work / "ways.json").write_text(json.dumps(results, indent=1, default=float))
    return results


def main(argv):
    if len(argv) >= 4 and argv[0] == "ways":
        ways(argv[1], argv[2], argv[3], argv[4:] or ["sine_1k", "sweep_50-11k", "music_like", "noise_white"])
    elif len(argv) >= 2 and argv[0] == "signals":
        rate = int(argv[argv.index("--rate") + 1]) if "--rate" in argv else 48000
        make_signals(argv[1], rate)
    elif len(argv) >= 3 and argv[0] == "import":
        rate = int(argv[argv.index("--rate") + 1]) if "--rate" in argv else 48000
        import_file(argv[1], argv[2], rate)
    elif len(argv) == 3 and argv[0] == "analyze":
        analyze(argv[1], argv[2])
    elif len(argv) >= 2 and argv[0] == "recording":
        gain = float(argv[argv.index("--gain") + 1]) if "--gain" in argv else 2.0
        analyze_recording(argv[1], gain)
    elif len(argv) >= 3 and argv[0] == "acoustic-tones":
        gain = float(argv[argv.index("--gain") + 1]) if "--gain" in argv else 2.0
        acoustic_tones(argv[1], argv[2], gain)
    elif len(argv) == 3 and argv[0] == "adpcm-check":
        return 0 if adpcm_check(argv[1], argv[2]) else 1
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
