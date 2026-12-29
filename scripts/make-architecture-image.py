#!/usr/bin/env python3
"""Draw docs/images/architecture.svg, the "How it's built" picture in README.md.

    python3 scripts/make-architecture-image.py
"""
import os
from html import escape

W, H = 1400, 1010
LABEL, X0, CW, GAP = 24, 150, 188, 14
FONT = "DejaVu Sans, Verdana, Arial, sans-serif"
INK, MUTED = "#1d2b1f", "#4d5c50"
out = []


def text(x, y, s, size=14, weight="normal", fill=INK, anchor="middle"):
    out.append(f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" '
               f'fill="{fill}" text-anchor="{anchor}">{escape(s)}</text>')


def rect(x, y, w, h, fill, stroke, r=8, sw=1.5):
    out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" '
               f'fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>')


def box(x, y, w, h, title, lines, fill, stroke):
    rect(x, y, w, h, fill, stroke)
    ty = y + (h - 18 * len(lines)) / 2 + 5
    text(x + w / 2, ty, title, 14.5, "bold")
    for i, s in enumerate(lines):
        text(x + w / 2, ty + 19 + 18 * i, s, 12.5, fill=MUTED)


def arrow(x1, y1, x2, y2, both=False):
    start = ' marker-start="url(#a)"' if both else ""
    out.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{INK}" '
               f'stroke-width="2" marker-end="url(#a)"{start}/>')


def col(i):
    return X0 + 20 + i * (CW + GAP)


# Rows: label, y, height, band colour, box colour, border, one entry per column
# as (columns spanned, title, lines)
ROWS = [
    (["XRoar", "the emulated", "CoCo/Dragon"], 236, 104, "#d9f2d0", "#f4fff0", "#3f8f2f", [
        (1, "Screen", ["green text, graphics"]),
        (1, "Keys, joysticks", ["the computer's own"]),
        (1, "Sound", ["the computer's speaker"]),
        (1, "Cassette port", ["CLOAD, CSAVE"]),
        (1, "Serial port", ["PRINT#-2, DriveWire"]),
        (1, "Disks and ROMs", [".dsk images, .rom files"])]),
    (["Software", "in between"], 386, 118, "#fdeccb", "#fffaf0", "#b9790f", [
        (1, "SDL2 + Mesa", ["draws straight to", "the screen, no desktop"]),
        (1, "SDL2", ["greenbox-keys adds the", "menu and volume keys"]),
        (1, "SDL2", ["sound output"]),
        (1, "libgreenbox-tape", ["cassette to and from", "the sound card"]),
        (1, "XRoar patches", ["or Becker port + socat", "(Dragon 32, MC-10, Alice)"]),
        (1, "/data", ["the GBOXDATA drive"])]),
    (["Linux kernel", "drivers"], 550, 104, "#d6e6f7", "#f3f9ff", "#2f6da8", [
        (1, "Graphics (DRM)", ["Intel, AMD, NVIDIA..."]),
        (1, "Input", ["USB and built-in"]),
        (2, "Sound (ALSA)", ["analogue jack, HDMI/DisplayPort"]),
        (1, "Serial", ["FTDI, PL2303, CP210x..."]),
        (1, "Storage", ["USB, SATA, NVMe"])]),
    (["The PC", "and what you", "plug into it"], 700, 118, "#e6e3ea", "#fbfaff", "#6b5f80", [
        (1, "Monitor", ["or laptop screen"]),
        (1, "Keyboard", ["and USB gamepads"]),
        (1, "Speakers", ["headphones, or the", "monitor's sound"]),
        (1, "Sound jacks", ["line-in or mic, and", "headphone output"]),
        (1, "Serial port", ["USB serial adapter,", "or built into the PC"]),
        (1, "USB stick", ["or internal disk"])]),
]

out.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" '
           f'width="{W}" height="{H}" font-family="{FONT}" role="img" '
           'aria-labelledby="t d"><title id="t">How GreenBox is built</title>'
           '<desc id="d">The PC boots Linux from the stick and starts the XRoar '
           'emulator. Its screen, keys, sound, cassette port, serial port and disks '
           "each connect through software and Linux drivers to the PC's hardware."
           '</desc><defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" '
           'markerWidth="6" markerHeight="6" orient="auto-start-reverse">'
           f'<path d="M0 0L10 5L0 10z" fill="{INK}"/></marker></defs>')
rect(1, 1, W - 2, H - 2, "#ffffff", "#b9c4bb", 14)
text(W / 2, 44, "How GreenBox is built", 26, "bold")

# Start-up strip
text(LABEL, 112, "Power on", 15, "bold", anchor="start")
steps = [("BIOS or UEFI", ["the PC's firmware"]), ("GRUB", ["boot loader, hidden"]),
         ("Linux", ["read-only system"]), ("greenbox-session", ["reads greenbox.env"]),
         ("XRoar", ["fills the screen"])]
sw, sg = 209, 38
for i, (t, l) in enumerate(steps):
    x = X0 + 20 + i * (sw + sg)
    box(x, 74, sw, 66, t, l, "#f6f6f2", "#7a7a6a")
    if i:
        arrow(x - sg + 3, 107, x - 3, 107)
text(X0 + 20, 178, "Ctrl+Alt+O stops XRoar and opens the settings menu "
     "(greenbox-menu), which edits greenbox.env.", 13.5, fill=MUTED, anchor="start")

for label, y, h, band, fill, stroke, cells in ROWS:
    rect(12, y - 14, W - 24, h, band, "none", 10, 0)
    ly = y - 14 + h / 2 + 5 - 10 * (len(label) - 1)
    for i, s in enumerate(label):
        text(LABEL, ly + 20 * i, s, 15 if i == 0 else 13,
             "bold" if i == 0 else "normal", anchor="start")
    c = 0
    for span, t, l in cells:
        box(col(c), y - 2, CW * span + GAP * (span - 1), h - 24, t, l, fill, stroke)
        c += span

# Which way things flow: down, up or both, for each column
FLOW = ["down", "up", "down", "both", "both", "both"]


def link(i, top, bottom):
    x = col(i) + CW / 2
    if FLOW[i] == "up":
        arrow(x, bottom - 3, x, top + 3)
    else:
        arrow(x, top + 3, x, bottom - 3, FLOW[i] == "both")


for a, b in zip(ROWS, ROWS[1:]):
    for i in range(6):
        link(i, a[1] - 2 + a[2] - 24, b[1] - 2)

# Real devices outside the PC
text(LABEL, 893, "Real devices", 15, "bold", anchor="start")
for i, t, l in [(3, "Cassette recorder", ["a real one, or a WAV", "played on another device"]),
                (4, "Serial device", ["DriveWire server, printer,", "modem, terminal"]),
                (5, "Any other PC", ["copy ROMs and disks,", "edit greenbox.env"])]:
    box(col(i), 846, CW, 94, t, l, "#ffffff", "#444444")
    link(i, ROWS[-1][1] - 2 + ROWS[-1][2] - 24, 846)
text(W / 2, 980, "Arrows show which way the picture, keys, sound and data travel.",
     13, fill=MUTED)
out.append("</svg>")

dest = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                    "..", "docs", "images", "architecture.svg")
os.makedirs(os.path.dirname(dest), exist_ok=True)
with open(dest, "w") as f:
    f.write("\n".join(out) + "\n")
