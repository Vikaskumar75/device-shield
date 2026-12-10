"""Render HTML scenes with headless Chrome via Playwright.

render(html, dur, out_mp4, query="")  -> frame-accurate mp4 (all animations seeked per frame)
still(html, out_png, query="", transparent=False, t=0)
Set CHROME to the Chrome binary (default: Google Chrome on macOS, /usr/bin/google-chrome on Linux).
"""
import os, sys, asyncio, subprocess, platform
from pathlib import Path
from playwright.async_api import async_playwright

def chrome():
    if os.environ.get("CHROME"):
        return os.environ["CHROME"]
    if platform.system() == "Darwin":
        return "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    return "/usr/bin/google-chrome"

SEEK = """t => { for (const a of document.getAnimations()) { a.pause(); a.currentTime = t * 1000; }
                 if (window.onFrame) window.onFrame(t); }"""

async def _open(p, html, dur, query):
    b = await p.chromium.launch(executable_path=chrome(),
                                args=["--force-color-profile=srgb", "--font-render-hinting=none"])
    pg = await b.new_page(viewport={"width": 1920, "height": 1080})
    await pg.goto(Path(html).resolve().as_uri() + f"?dur={dur}" + (f"&{query}" if query else ""),
                  wait_until="networkidle")
    await pg.evaluate("document.fonts.ready")
    await pg.evaluate(f"document.documentElement.style.setProperty('--dur', '{dur}s')")
    await pg.wait_for_timeout(250)
    return b, pg

async def _render(html, dur, out, query, fps):
    n = int(round(dur * fps))
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "image2pipe", "-framerate", str(fps),
                           "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "14",
                           "-pix_fmt", "yuv420p", out], stdin=subprocess.PIPE)
    async with async_playwright() as p:
        b, pg = await _open(p, html, dur, query)
        for i in range(n):
            await pg.evaluate(SEEK, i / fps)
            ff.stdin.write(await pg.screenshot(type="png"))
        await b.close()
    ff.stdin.close()
    if ff.wait() != 0:
        raise SystemExit(f"ffmpeg failed for {out}")

async def _still(html, out, query, transparent, t, dur):
    async with async_playwright() as p:
        b, pg = await _open(p, html, dur, query)
        await pg.evaluate(SEEK, t)
        await pg.screenshot(path=out, omit_background=transparent)
        await b.close()

def render(html, dur, out, query="", fps=30):
    asyncio.run(_render(html, dur, out, query, fps))

def still(html, out, query="", transparent=False, t=0.0, dur=5.0):
    asyncio.run(_still(html, out, query, transparent, t, dur))

if __name__ == "__main__":
    render(sys.argv[1], float(sys.argv[2]), sys.argv[3])
