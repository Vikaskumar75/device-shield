"""Assemble the device_shield demo video.

Usage: python3 build.py FOOTAGE_DIR OUT_DIR
FOOTAGE_DIR holds narration/n01..n11.wav and the clips named in SCENES.
Writes OUT_DIR/device_shield-demo.mp4 (1080p30, -14 LUFS) and .srt.
"""
import json, subprocess, sys, wave
from pathlib import Path
from urllib.parse import quote
from render import render, still

HERE = Path(__file__).parent
SC = HERE / "scenes"
FOOT = Path(sys.argv[1]).expanduser()
OUT = Path(sys.argv[2]).expanduser()
WORK = OUT / "work"
LEAD, TAIL, FPS = 0.4, 0.8, 30

# ---- What is on screen. Check the footage notes (REPORT.md) before trusting the callouts. ----
SCENES = [
    dict(id="s01", html="s01-open.html", n="n01"),
    dict(id="s02", html="s02-intro.html", n="n02", min=9.0),
    dict(id="s03", html="s03-code.html", n="n03", min=8.6),
    dict(id="s04", html="s04-evidence.html", n="n04", min=7.0),
    dict(id="s05", clip="android-1-checks.mp4", start=0, end=None, n="n05",
         eyebrow="Android · emulator", title="Every check,<br><span class='grad-text'>with its evidence.</span>",
         callouts=[dict(at=.10, text="Each check reports a status", sub="Detected, clear, not applicable or failed"),
                   dict(at=.40, text="The emulator is flagged", sub="Signal chips show what fired and how strongly", warn=1),
                   dict(at=.70, text="Developer options stay out of check()", sub="Most developers' phones have it on")]),
    dict(id="s06", clip="android-2-protection.mp4", start=0, end=None, n="n06",
         eyebrow="Capture protection · Android", title="Screenshots<br><span class='grad-text'>come out blank.</span>",
         callouts=[dict(at=.10, text="Screenshots are detected", sub="A “Screenshot taken” event on Android 14+"),
                   dict(at=.40, text="FLAG_SECURE switched on", sub="Screenshots and recordings turn black"),
                   dict(at=.70, text="Recents thumbnail hidden", sub="Nothing leaks into the app switcher")]),
    dict(id="s07", clip="ios-1-checks.mov", start=0, end=None, n="n07",
         eyebrow="iOS · Simulator", title="Same Dart code.<br><span class='grad-text'>Native Swift.</span>",
         callouts=[dict(at=.10, text="The Simulator is flagged", sub="simulator_target · strong", warn=1),
                   dict(at=.40, text="Root: not applicable", sub="Never a misleading “clear”"),
                   dict(at=.70, text="Jailbreak checks run natively", sub="Paths, sandbox escapes, injected libraries")]),
    dict(id="s08", clip="android-3-events.mp4", start=0, end=None, n="n08",
         eyebrow="New in 0.2.0", title="One stream of<br><span class='grad-text'>security events.</span>",
         callouts=[dict(at=.10, text="DeviceShield.events", sub="Checks, protection changes and screenshots"),
                   dict(at=.40, text="Timestamped and typed", sub="Forward them to your backend or analytics"),
                   dict(at=.70, text="Sensitive clipboard copies", sub="Cleared automatically after a delay")]),
    dict(id="s09", html="s09-next.html", n="n09"),
    dict(id="s10", html="s10-honest.html", n="n10"),
    dict(id="s11", html="s11-outro.html", n="n11", tail=3.0),
]

# Captions as they should read (the narration text is spelled for the voice).
CAPTIONS = {
    "n01": "Your Flutter app has no idea where it's running. A rooted phone. An emulator. A debugger attached to the process. A spoofed GPS location.",
    "n02": "device_shield is an open-source Flutter plugin that tells you, on Android and iOS, from one Dart API.",
    "n03": "Install it with one command. Then a single call, DeviceShield.check(), runs every detection at once.",
    "n04": "Every result is more than a yes or no. It lists the signals that fired, and how strong each one is, so the evidence is always there to audit.",
    "n05": "Here it is on an Android emulator. Each check shows its status, and the exact signals behind it. The emulator is flagged straight away.",
    "n06": "Turn on screenshot protection, and screenshots, screen recordings, and the recent apps preview all come out blank.",
    "n07": "On iOS, the same Dart code runs natively in Swift. The Simulator is flagged, and root reports not applicable, instead of a misleading clear.",
    "n08": "Every check, protection change, and screenshot also arrives on a single events stream, ready to forward to your backend.",
    "n09": "Version 0.2.0 goes further. Runtime hook detection for Frida and Xposed. Play Integrity and App Attest. Developer options and overlay protection. Sensitive clipboard copies, secure storage, and biometrics.",
    "n10": "And it's honest about its limits. A check that can't run says so. A check that fails, fails loudly. For hard decisions, pair it with server-side attestation.",
    "n11": "device_shield. Find it on pub.dev, read the docs, and star it on GitHub.",
}

def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"FAILED: {' '.join(map(str, cmd))}\n{r.stderr[-2000:]}")
    return r.stdout

def wav_len(p):
    with wave.open(str(p)) as w:
        return w.getnframes() / w.getframerate()

def probe(p):
    out = run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
               "stream=width,height:format=duration", "-of", "json", str(p)])
    j = json.loads(out)
    return j["streams"][0]["width"], j["streams"][0]["height"], float(j["format"]["duration"])

def phone_scene(s, dur, out):
    clip = FOOT / s["clip"]
    cw, ch, clen = probe(clip)
    h = 940; w = round(h * cw / ch / 2) * 2
    rect = dict(x=1920 - 230 - w, y=(1080 - h) // 2, w=w, h=h)
    cfg = dict(rect=rect, eyebrow=s["eyebrow"], title=s["title"], callouts=s["callouts"])
    q = "cfg=" + quote(json.dumps(cfg))
    bg, bez = WORK / f"{s['id']}-bg.mp4", WORK / f"{s['id']}-bezel.png"
    render(SC / "phone.html", dur, str(bg), q + "&mode=bg", FPS)
    still(SC / "phone.html", str(bez), q + "&mode=bezel", transparent=True)
    start = s.get("start") or 0
    end = s.get("end") or clen
    seg = end - start
    speed = min(2.0, max(1.0, seg / (dur - 0.6)))  # speed up long clips a little, never slow them down
    vf = (f"[1:v]trim=start={start}:end={end},setpts=(PTS-STARTPTS)/{speed:.4f},fps={FPS},"
          f"scale={w}:{h}:flags=lanczos,tpad=stop_mode=clone:stop_duration={dur},trim=0:{dur},setpts=PTS-STARTPTS[c];"
          f"[0:v][c]overlay={rect['x']}:{rect['y']}[a];[a][2:v]overlay=0:0,"
          f"fade=t=in:st=0:d=0.5,fade=t=out:st={dur - 0.5}:d=0.5,format=yuv420p[v]")
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(bg), "-i", str(clip), "-loop", "1", "-i", str(bez),
         "-filter_complex", vf, "-map", "[v]", "-t", f"{dur}", "-r", str(FPS),
         "-c:v", "libx264", "-crf", "14", "-preset", "medium", str(out)])

def srt_time(t):
    ms = int(round(t * 1000)); h, ms = divmod(ms, 3600000); m, ms = divmod(ms, 60000); s, ms = divmod(ms, 1000)
    return f"{h:02}:{m:02}:{s:02},{ms:03}"

def wrap(text, width=46):
    words, lines, cur = text.split(), [], ""
    for wd in words:
        if len(cur) + len(wd) + 1 > width and cur:
            lines.append(cur); cur = wd
        else:
            cur = (cur + " " + wd).strip()
    lines.append(cur)
    return lines

def main():
    WORK.mkdir(parents=True, exist_ok=True)
    t, parts, cues = 0.0, [], []
    for s in SCENES:
        nl = wav_len(FOOT / "narration" / f"{s['n']}.wav")
        dur = round(max(s.get("min", 0), LEAD + nl + s.get("tail", TAIL)), 2)
        out = WORK / f"{s['id']}.mp4"
        print(f"{s['id']}: {dur:.2f}s (narration {nl:.2f}s)", flush=True)
        if "clip" in s:
            phone_scene(s, dur, out)
        else:
            render(SC / s["html"], dur, str(out), "", FPS)
        parts.append(out)
        cues.append((s["n"], t + LEAD, t + LEAD + nl))
        t += dur
    total = t
    # Video: concatenate the scenes.
    (WORK / "list.txt").write_text("".join(f"file '{p}'\n" for p in parts))
    run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(WORK / "list.txt"),
         "-c", "copy", str(WORK / "video.mp4")])
    # Narration: each line placed at its cue.
    ins, flt = [], []
    for i, (n, start, _) in enumerate(cues):
        ins += ["-i", str(FOOT / "narration" / f"{n}.wav")]
        d = int(start * 1000)
        flt.append(f"[{i}:a]aformat=sample_rates=48000:channel_layouts=stereo,adelay={d}|{d}[a{i}]")
    flt.append("".join(f"[a{i}]" for i in range(len(cues))) + f"amix=inputs={len(cues)}:normalize=0,apad,atrim=0:{total}[v]")
    run(["ffmpeg", "-y", "-loglevel", "error", *ins, "-filter_complex", ";".join(flt), "-map", "[v]",
         str(WORK / "voice.wav")])
    # Music bed, ducked under the voice.
    run([sys.executable, str(HERE / "music.py"), str(total), str(WORK / "pad_raw.wav")])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(WORK / "voice.wav"), "-i", str(WORK / "pad_raw.wav"),
         "-filter_complex",
         "[1:a]lowpass=f=2200,aecho=0.8:0.7:120|240:0.25|0.15,volume=-27dB[m];"
         "[0:a]asplit[vk][vo];[m][vk]sidechaincompress=threshold=0.02:ratio=6:attack=20:release=600[md];"
         "[vo][md]amix=inputs=2:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11[o]",
         "-map", "[o]", "-ar", "48000", str(WORK / "mix.wav")])
    final = OUT / "device_shield-demo.mp4"
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(WORK / "video.mp4"), "-i", str(WORK / "mix.wav"),
         "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-profile:v", "high", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-shortest", str(final)])
    # Captions for YouTube.
    srt, k = [], 1
    for n, a, b in cues:
        lines = wrap(CAPTIONS[n])
        chunks = [lines[i:i + 2] for i in range(0, len(lines), 2)]
        total_chars = sum(len(" ".join(c)) for c in chunks)
        ta = a
        for c in chunks:
            tb = ta + (b - a) * len(" ".join(c)) / total_chars
            srt.append(f"{k}\n{srt_time(ta)} --> {srt_time(tb)}\n" + "\n".join(c) + "\n")
            k += 1; ta = tb
    (OUT / "device_shield-demo.srt").write_text("\n".join(srt))
    print(f"done: {final} ({total:.1f}s)")

if __name__ == "__main__":
    main()
