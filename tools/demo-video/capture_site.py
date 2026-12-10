"""Capture the docs site home page (dark) for scene s02.
Usage: capture_site.py URL  (e.g. http://localhost:4321/device-shield/)"""
import sys, asyncio
from pathlib import Path
from playwright.async_api import async_playwright
from render import chrome

async def main(url):
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path=chrome())
        c = await b.new_context(viewport={"width": 1400, "height": 884}, device_scale_factor=2, color_scheme="dark")
        pg = await c.new_page()
        await pg.goto(url, wait_until="networkidle")
        await pg.evaluate("localStorage.setItem('starlight-theme','dark')")
        await pg.reload(wait_until="networkidle")
        await pg.wait_for_timeout(500)
        out = Path(__file__).parent / "scenes/assets/site-home-dark.png"
        await pg.screenshot(path=str(out), full_page=True)
        await b.close()

asyncio.run(main(sys.argv[1]))
