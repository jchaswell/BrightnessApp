# Monitor Brightness Control

A Windows application that automatically adjusts monitor brightness based on a schedule, with manual override capability.

There is also a [Mac version](mac/README.md), which adds color temperature.

## Features

- **Scheduled Brightness**: Automatically adjusts brightness based on time of day
- **System Tray**: Runs in background with brightness indicator in system tray
- **Manual Override**: Temporarily disable schedule and set brightness manually
- **Hot-reload Schedule**: Edit schedule file while app is running

## Installation

1. Install Python 3.8+
2. Install dependencies:
   ```bash
   pip install -r requirements.txt
   ```

## Usage

Run the application:
```bash
python brightness_control.py
```

### GUI Controls

- **Brightness Slider**: Adjust brightness (0-100%)
- **Apply Button**: Apply the slider value to all monitors
- **Override Schedule**: Check to disable automatic scheduling
- **Open Schedule File**: Edit the schedule in your default text editor

### Schedule Format

Edit `schedule.txt` with entries in format: `HHMM brightness_value`

```
0500 100    # 5:00 AM - 100% brightness
1700 90     # 5:00 PM - 90% brightness  
1800 80     # 6:00 PM - 80% brightness
1900 60     # 7:00 PM - 60% brightness
2000 40     # 8:00 PM - 40% brightness
2100 20     # 9:00 PM - 20% brightness
2200 0      # 10:00 PM - 0% brightness
2300 0      # 11:00 PM - 0% brightness
```

### System Tray

- Close the window to minimize to system tray
- Double-click tray icon to restore window
- Right-click for menu (Show/Quit)

## Notes

- Uses DDC/CI protocol to control external monitor brightness
- Works with monitors that support DDC/CI (most modern monitors)
- Laptop displays may not be controllable via DDC/CI

## Auto-start on Windows

To run at startup, create a shortcut to `brightness_control.py` and place it in:
```
%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup
```
