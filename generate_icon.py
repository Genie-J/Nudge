#!/usr/bin/env python3
"""Generate Nudge app icon — SVG-based for clean vector quality.
Sky gradient + white microphone + soft glow + sound wave arcs."""

import cairosvg
from PIL import Image
import io

def generate_svg(size=512):
    # All proportions relative to size
    cx, cy = size / 2, size / 2

    # Mic head: capsule shape centered slightly above middle
    mic_cy = cy - size * 0.045
    head_rx = size * 0.112       # horizontal radius
    head_ry = size * 0.145       # vertical radius

    # Cradle
    cradle_rx = head_rx * 1.38
    cradle_ry = size * 0.09
    cradle_cy = mic_cy + head_ry + size * 0.005

    # Stand
    stand_top = cradle_cy + cradle_ry
    stand_bottom = stand_top + size * 0.045
    stand_w = size * 0.016

    # Base
    base_w = size * 0.065
    base_h = size * 0.016

    # Sound waves - two arcs at upper-right ~45°, proper distance
    wave_r1 = head_rx + size * 0.06
    wave_r2 = head_rx + size * 0.095
    wave_stroke = size * 0.016

    # Wave arc center = mic head center; arcs span from ~350° to ~60° (upper right)
    # SVG arc: we'll use path with arc commands
    # Arc from angle 305° to 395° (i.e. -55° to +35° from top-right)
    import math
    def arc_path(r, start_deg, end_deg):
        """Generate SVG path for an arc centered on mic head."""
        start_rad = math.radians(start_deg)
        end_rad = math.radians(end_deg)
        x1 = cx + r * math.cos(start_rad)
        y1 = mic_cy - r * math.sin(start_rad)
        x2 = cx + r * math.cos(end_rad)
        y2 = mic_cy - r * math.sin(end_rad)
        # large-arc-flag = 0 (< 180°), sweep-flag = 0 (counter-clockwise in SVG coords)
        return f"M {x1:.1f} {y1:.1f} A {r:.1f} {r:.1f} 0 0 0 {x2:.1f} {y2:.1f}"

    wave1_path = arc_path(wave_r1, 15, 75)
    wave2_path = arc_path(wave_r2, 15, 75)

    # Gradient stops
    svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
  <defs>
    <!-- Sky gradient background -->
    <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#E6B4BE"/>
      <stop offset="35%" stop-color="#CCAADC"/>
      <stop offset="100%" stop-color="#82AAF0"/>
    </linearGradient>

    <!-- Soft radial glow behind mic -->
    <radialGradient id="glow" cx="50%" cy="{(mic_cy/size)*100:.1f}%" r="30%">
      <stop offset="0%" stop-color="white" stop-opacity="0.45"/>
      <stop offset="40%" stop-color="white" stop-opacity="0.2"/>
      <stop offset="100%" stop-color="white" stop-opacity="0"/>
    </radialGradient>

    <!-- Mic head capsule clip (for clean shape) -->
    <filter id="glow-blur" x="-50%" y="-50%" width="200%" height="200%">
      <feGaussianBlur stdDeviation="{size*0.03:.1f}"/>
    </filter>
  </defs>

  <!-- Background -->
  <rect width="{size}" height="{size}" fill="url(#sky)"/>

  <!-- Glow -->
  <ellipse cx="{cx}" cy="{mic_cy:.1f}" rx="{size*0.28:.1f}" ry="{size*0.25:.1f}" fill="url(#glow)"/>

  <!-- Microphone head (capsule = rect with full round caps) -->
  <rect x="{cx - head_rx:.1f}" y="{mic_cy - head_ry:.1f}"
        width="{head_rx * 2:.1f}" height="{head_ry * 2:.1f}"
        rx="{head_rx:.1f}" ry="{head_rx:.1f}"
        fill="white"/>

  <!-- Cradle arc (U-shape under mic head) -->
  <path d="M {cx - cradle_rx:.1f} {cradle_cy:.1f}
           A {cradle_rx:.1f} {cradle_ry:.1f} 0 0 0 {cx + cradle_rx:.1f} {cradle_cy:.1f}"
        fill="none" stroke="white" stroke-width="{stand_w:.1f}" stroke-linecap="round"/>

  <!-- Stand (vertical line) -->
  <line x1="{cx}" y1="{stand_top:.1f}" x2="{cx}" y2="{stand_bottom:.1f}"
        stroke="white" stroke-width="{stand_w:.1f}" stroke-linecap="round"/>

  <!-- Base (horizontal line) -->
  <line x1="{cx - base_w:.1f}" y1="{stand_bottom:.1f}" x2="{cx + base_w:.1f}" y2="{stand_bottom:.1f}"
        stroke="white" stroke-width="{base_h:.1f}" stroke-linecap="round"/>

  <!-- Sound wave arcs -->
  <path d="{wave1_path}" fill="none" stroke="white" stroke-opacity="0.9"
        stroke-width="{wave_stroke:.1f}" stroke-linecap="round"/>
  <path d="{wave2_path}" fill="none" stroke="white" stroke-opacity="0.7"
        stroke-width="{wave_stroke:.1f}" stroke-linecap="round"/>
</svg>'''
    return svg


def main():
    base = "/Users/janet/Desktop/我开发的工具/Nudge/Nudge/Resources"

    # Generate high-res SVG → PNG
    svg_data = generate_svg(1024)

    # Save SVG for reference
    with open(f"{base}/icon.svg", "w") as f:
        f.write(svg_data)

    # Convert to PNG at 1024px, then resize
    png_data = cairosvg.svg2png(bytestring=svg_data.encode(), output_width=1024, output_height=1024)
    img = Image.open(io.BytesIO(png_data)).convert("RGBA")

    # Save preview
    img.resize((512, 512), Image.LANCZOS).save(f"{base}/icon_preview.png")

    # Generate required sizes
    for filename, sz in {
        "AppIcon60x60@2x.png": 120,
        "AppIcon60x60@3x.png": 180,
        "AppIcon76x76@2x.png": 152,
    }.items():
        img.resize((sz, sz), Image.LANCZOS).save(f"{base}/{filename}")

    print("Icons generated (SVG-based).")


if __name__ == "__main__":
    main()
