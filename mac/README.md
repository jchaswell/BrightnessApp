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

Turn off f.lux while you use it, or the tints add up. "Automatically adjust brightness" in
System Settings > Displays also competes with the schedule.

## Use

The app has a Dock icon and a gauge in the menu bar. Closing the window keeps it running;
click the Dock icon to get the window back. Quit stops it and removes the tint.

- **Brightness and color temperature** each have their own slider, schedule and override.
  A slider you move goes back to the schedule within a minute unless its **Override
  schedule** is on.
- **Night Shift** always wins. The app checks it before every color change, and leaves the
  color alone while Night Shift is on or has a schedule. Brightness carries on as normal.
- **Dim the MacBook's own screen** is on at first. That screen never
  goes below 1%, because 0% would turn it off. External monitors do get 0%.
- **External monitor offset** makes external monitors brighter or dimmer than the schedule,
  for when the same percentage looks different on the MacBook's screen. At −20, a scheduled
  60% is 60% on the MacBook and 40% on the monitors. The offset never takes
  them below 1%; only a scheduled 0% does.
- **Tint with an overlay** is for Macs where the colors don't change without it. M5 Pro,
  M5 Max and MacBook Neo always use the overlay, because macOS ignores color tables there,
  so they don't show this setting. The mouse pointer may stay untinted.

## Schedules

**Edit Schedule…** changes the times in the app. They are stored as two text files in
`~/Library/Application Support/BrightnessControl/`, and edits there apply within a minute:

```
# schedule.txt: HHMM brightness      # color-schedule.txt: HHMM color_temperature
2000 40                              2000 3800
2200 1                               2200 2700
```

Color temperature is in kelvin, from 1900 (warmest) to 6500 (normal). `schedule.txt` has the
same format as on Windows. A file from version 1, with both values on each line, is split
once, and the original is kept as `schedule-version-1.txt`.

## If a monitor doesn't respond

Run this to see what the app can reach:

```bash
/Applications/BrightnessControl.app/Contents/MacOS/BrightnessControl --diagnose
```

External monitors are controlled over DDC/CI, which must be on in the monitor's own menu.
Some docks, adapters and HDMI ports don't pass it through; USB-C or DisplayPort is the
safest connection.
