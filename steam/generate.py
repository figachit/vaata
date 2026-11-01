#!/usr/bin/env python3
"""Steam library artwork for Kinazala: an aurora sky like the app's backdrop.

Writes SVG sources and renders PNGs with rsvg-convert:
  grid-portrait  600x900   library capsule (vertical cover)
  header         920x430   wide capsule
  hero           3840x1240 library hero (no text; Steam lays the logo over it)
  logo           1280x720  transparent logo for the hero
  icon           256x256

Usage: python3 steam/generate.py   (from the project folder)
"""
import math
import random
import subprocess
from pathlib import Path

OUT = Path(__file__).resolve().parent
NAME = "KINAZALA"

# The K-and-play mark on a 128x128 grid.
MARK = '''<g transform="translate({x} {y}) scale({s})">
  <path d="M38 30v68M38 64l40-34M38 64l40 34" stroke="url(#mark)" stroke-width="14" stroke-linecap="round" fill="none"/>
  <path d="M82 52l22 12-22 12z" fill="#F5A524"/>
</g>'''

DEFS = '''<linearGradient id="mark" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#F5A524"/><stop offset="1" stop-color="#E5484D"/></linearGradient>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#0E1A2A"/><stop offset="0.6" stop-color="#090E16"/><stop offset="1" stop-color="#05070A"/></linearGradient>
<filter id="blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="{blur}"/></filter>
<filter id="glow" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="{glow}"/></filter>'''

# Curtains of light: (centre x, centre y, width, height as fractions; tilt; colour; opacity)
CURTAINS = [
    (0.70, 0.30, 0.38, 1.10, -20, "#2BD9A0", 0.55),
    (0.88, 0.20, 0.30, 0.95, -8, "#7C5CFF", 0.45),
    (0.45, 0.18, 0.30, 0.80, 16, "#21B7E0", 0.40),
    (0.98, 0.50, 0.25, 0.80, -30, "#F5A524", 0.18),
    (0.25, 0.10, 0.25, 0.60, 22, "#3AE07A", 0.25),
]


def aurora(w, h, seed=7, stars=60, mirror=False, boost=1.0):
    rnd = random.Random(seed)
    parts = [f'<rect width="{w}" height="{h}" fill="url(#sky)"/>']
    for i, (cx, cy, cw, ch, tilt, color, op) in enumerate(CURTAINS):
        op = min(0.9, op * boost)
        if mirror:
            cx, tilt = 1 - cx, -tilt
        parts.append(
            f'<radialGradient id="c{i}" cx="0.5" cy="0.5" r="0.5">'
            f'<stop offset="0" stop-color="{color}" stop-opacity="{op}"/>'
            f'<stop offset="0.55" stop-color="{color}" stop-opacity="{op * 0.35:.3f}"/>'
            f'<stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient>')
        x, y = cx * w, cy * h
        rx, ry = cw * w / 2, ch * h / 2
        parts.append(f'<ellipse cx="{x:.0f}" cy="{y:.0f}" rx="{rx:.0f}" ry="{ry:.0f}" fill="url(#c{i})" '
                     f'transform="rotate({tilt} {x:.0f} {y:.0f})" filter="url(#blur)"/>')
    for _ in range(stars):
        sx, sy = rnd.random() * w, rnd.random() * h * 0.65
        r = max(w, h) / 1100 * (0.6 + rnd.random())
        parts.append(f'<circle cx="{sx:.0f}" cy="{sy:.0f}" r="{r:.1f}" fill="#FFFFFF" opacity="{0.25 + rnd.random() * 0.5:.2f}"/>')
    # Fade to dark at the bottom so text and Steam's UI stay readable.
    parts.append(f'<linearGradient id="fade" x1="0" y1="0" x2="0" y2="1"><stop offset="0.45" stop-color="#05070A" stop-opacity="0"/>'
                 f'<stop offset="1" stop-color="#05070A" stop-opacity="0.85"/></linearGradient>'
                 f'<rect width="{w}" height="{h}" fill="url(#fade)"/>')
    return "\n".join(parts)


def wordmark(x, y, size, anchor="start", spacing=None):
    spacing = spacing if spacing is not None else size * 0.08
    return (f'<text x="{x}" y="{y}" font-family="Noto Sans, DejaVu Sans, sans-serif" font-weight="900" '
            f'font-size="{size}" letter-spacing="{spacing:.0f}" fill="#F2F4F7" text-anchor="{anchor}">{NAME}</text>')


def svg(w, h, body, blur, transparent=False):
    defs = DEFS.format(blur=blur, glow=max(2, blur / 6))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
            f'<defs>{defs}</defs>\n{body}\n</svg>\n')


def write(name, w, h, body, blur=40):
    (OUT / f"{name}.svg").write_text(svg(w, h, body, blur))
    subprocess.run(["rsvg-convert", "-w", str(w), "-h", str(h), "-o", str(OUT / f"{name}.png"), str(OUT / f"{name}.svg")], check=True)
    print(f"{name}.png {w}x{h}")


def main():
    # Capsule: mark and name centred low, aurora above.
    w, h = 600, 900
    write("grid-portrait", w, h,
          aurora(w, h, seed=3, stars=70)
          + MARK.format(x=w / 2 - 64 * 2.4, y=330, s=2.4)
          + wordmark(w / 2, 720, 72, "middle", 8)
          + f'<text x="{w / 2}" y="775" font-family="Noto Sans, sans-serif" font-size="28" fill="#A3ACB9" text-anchor="middle">movies &amp; shows</text>',
          blur=45)

    # Wide capsule: mark left, name right of it.
    w, h = 920, 430
    write("header", w, h,
          aurora(w, h, seed=5, stars=50, mirror=True)
          + MARK.format(x=70, y=95, s=1.9)
          + wordmark(350, 250, 76, "start", 8),
          blur=40)

    # Hero: just the sky; Steam draws the logo and buttons on top.
    w, h = 3840, 1240
    write("hero", w, h, aurora(w, h, seed=11, stars=160, boost=1.6), blur=90)

    # Logo for the hero: transparent, mark + name, no padding (Steam scales
    # the whole image).
    w, h = 1150, 300
    write("logo", w, h,
          MARK.format(x=-50, y=-10, s=2.4)
          + wordmark(275, 220, 120, "start", 12),
          blur=1)

    # Icon: the mark on a dark rounded square with a hint of aurora.
    w = h = 256
    body = (f'<clipPath id="r"><rect width="{w}" height="{h}" rx="56"/></clipPath>'
            f'<g clip-path="url(#r)">{aurora(w, h, seed=2, stars=0)}</g>'
            + MARK.format(x=0, y=0, s=2.0))
    write("icon", w, h, body, blur=24)


if __name__ == "__main__":
    main()
