"""Checks that the overlay multiplies the screen by the tint, from two screenshots.

Screenshots don't include the color table, so table.png shows the plain screen.
Usage: check_overlay.py table.png overlay.png
"""
import subprocess
import sys
import tempfile


def average(path):
    with tempfile.NamedTemporaryFile(suffix=".bmp") as out:
        subprocess.run(["sips", "-z", "1", "1", "-s", "format", "bmp", path, "--out", out.name],
                       check=True, stdout=subprocess.DEVNULL)
        data = open(out.name, "rb").read()
    start = int.from_bytes(data[10:14], "little")
    blue, green, red = data[start:start + 3]
    return red, green, blue


plain, tinted = average(sys.argv[1]), average(sys.argv[2])
ratios = [t / max(p, 1) for p, t in zip(plain, tinted)]
print("plain", plain, "tinted", tinted, "ratios", [round(r, 2) for r in ratios])

# At 2700K the gains are 1.00, 0.66 and 0.35. Color management shifts them a little.
limits = [(0.85, 1.1), (0.5, 0.85), (0.15, 0.6)]
if not all(low <= ratio <= high for ratio, (low, high) in zip(ratios, limits)):
    sys.exit("The overlay does not tint the screen as expected")
