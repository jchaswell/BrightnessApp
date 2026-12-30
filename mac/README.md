# BrightnessControl for Mac

The Mac version of the Windows app in this repository, with an f.lux-style color
temperature added. It needs an Apple Silicon Mac and macOS 13 or later.

## Install

Build it on your Mac with Xcode or its Command Line Tools:

```bash
mac/build.sh
cp -R mac/build/BrightnessControl.app /Applications/
open /Applications/BrightnessControl.app
```

Every push that changes `mac/` also builds the app on GitHub, as the
`BrightnessControl` download on the run's page. It is not notarized, so macOS blocks
that copy the first time. Allow it in System Settings > Privacy & Security.

Turn off f.lux and Night Shift while you use it, or the tints add up. "Automatically
adjust brightness" in System Settings > Displays also competes with the schedule.

## Use

The app has a Dock icon and a gauge in the menu bar. Closing the window keeps it running;
click the Dock icon to get the window back. Quit stops it and removes the tint.

- **Sliders** change brightness and color temperature at once. The schedule takes over
  again within a minute unless **Override Schedule?** is checked.
- **Include the MacBook's own screen in brightness** is on at first. That screen never
  goes below 1%, because 0% would turn it off. External monitors do get 0%.
- **Tint with an overlay** is for Macs where macOS ignores color tables. The app turns it
  on by itself for M5 Pro, M5 Max and MacBook Neo. The mouse pointer may stay untinted.

## Schedule

**Open Schedule File** opens
`~/Library/Application Support/BrightnessControl/schedule.txt`. Edits apply within a minute.

```
# HHMM brightness color_temperature
2000 40 3800
2200 1 2700
```

The color temperature is in kelvin, from 1900 (warmest) to 6500 (normal). It is optional,
so a schedule file from the Windows app works as it is, and the Windows app ignores the
extra column.

## If a monitor doesn't respond

Run this to see what the app can reach:

```bash
/Applications/BrightnessControl.app/Contents/MacOS/BrightnessControl --diagnose
```

External monitors are controlled over DDC/CI, which must be on in the monitor's own menu.
Some docks, adapters and HDMI ports don't pass it through; USB-C or DisplayPort is the
safest connection.
