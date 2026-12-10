# Demo video kit

Builds the device_shield demo video (1080p30, YouTube loudness) from HTML
scenes, screen recordings of the example app and narration.

Needs: macOS or Linux, Python 3 with `playwright` (`pip install playwright`;
it drives your installed Google Chrome, set `CHROME` to override), `numpy`,
and `ffmpeg`.

1. Record the clips and narration into a footage folder:
   `narration/n01.wav` … `n11.wav` (lines in `narration.txt`, e.g. macOS
   `say -o`), `android-1-checks.mp4`, `android-2-protection.mp4`,
   `android-3-events.mp4`, `ios-1-checks.mov`.
2. Capture the docs home page for scene 2 (serve `website/dist` under
   `/device-shield/` first): `python3 capture_site.py http://localhost:4321/device-shield/`
3. `python3 build.py FOOTAGE_DIR OUT_DIR` writes `device_shield-demo.mp4`
   and `device_shield-demo.srt`.

What each footage scene says on screen is in `SCENES` in `build.py`; check it
against the clips before rendering.
