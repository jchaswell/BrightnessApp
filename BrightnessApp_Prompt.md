# Build Prompt: Windows Brightness Control App

Build a single-file Python desktop application called **BrightnessControl** that automatically adjusts external monitor brightness based on a configurable time-of-day schedule, with manual override capability and system tray integration.

## Overview

This is a Windows-first Tkinter app in a single `brightness_control.py` file. It reads a `schedule.txt` file (same directory as the script) that maps times-of-day to brightness percentages, and uses the DDC/CI protocol to set external monitor brightness accordingly. A background thread checks the schedule every 60 seconds. The user can override the schedule via a slider, and the app minimizes to the system tray when closed.

## Dependencies

Create a `requirements.txt` with:
```
monitorcontrol>=3.0.0
pystray>=0.19.0
Pillow>=10.0.0
```

All three libraries should be imported with graceful fallbacks — if `monitorcontrol` is missing, simulate brightness changes with print statements. If `pystray` or `Pillow` are missing, disable system tray functionality. The app should still run without any of them (just with reduced functionality).

## Schedule File Format

The schedule is stored in `schedule.txt` in the same directory as the script (or `.exe` if frozen with PyInstaller). Format:

```
# Schedule format: HHMM brightness_value
# Example: 0800 100 means 8:00 AM at 100% brightness
0500 100
1700 90
1800 80
1900 60
2000 40
2100 20
2200 0
2300 0
```

Rules:
- Lines starting with `#` are comments, skip them
- Empty lines are skipped
- Each data line has at least 2 whitespace-separated values: `HHMM` and `brightness` (0-100)
- Parse time as: first 2 digits = hour, remaining digits = minute (if only 2 digits, minute = 0)
- After loading, sort entries by time (hour, then minute)
- If the file doesn't exist, the "Open Schedule File" button creates a default one (see below)

### Schedule Brightness Lookup Algorithm

To determine current brightness from the schedule:
1. Convert current time to total minutes: `hour * 60 + minute`
2. Walk through sorted schedule entries. For each entry where `entry_minutes <= current_minutes`, update the result to that entry's brightness.
3. If no entry qualifies (current time is before all entries), use the **last** entry in the schedule (wrap-around from previous day).
4. Return the brightness value.

## UI Layout

Window title: `BrightnessControl`
Window size: `500x350`, **not resizable**
Use `ttk` themed widgets where possible, `tk.Label` for colored text.

Layout (top to bottom, all inside a main `ttk.Frame` with `padding="20"`):

### 1. Status Label
- Text: `"Status: Running"`
- Color: green (`fg="green"`)
- Font: `("Segoe UI", 11)`
- Anchored left (`anchor=tk.W`)
- Padding: `pady=(20, 40)` — significant gap below it

### 2. Brightness Label
- Text: `"Brightness: {value}%"` — updates live as slider moves
- Font: `("Segoe UI", 10)`
- Anchored left
- Inside a `brightness_frame` that is `fill=tk.X` with `pady=(0, 20)` below

### 3. Slider Row (slider + checkbox on the same horizontal line)
Inside a `slider_frame` within the brightness frame, `fill=tk.X`, `pady=(5, 0)`:

- **Brightness Slider** (`ttk.Scale`): horizontal, range 0-100, `length=250`, packed `side=tk.LEFT` with `padx=(0, 20)`. The slider updates brightness in real-time as it moves (with debouncing — see below).
- **Override Checkbox** (`ttk.Checkbutton`): text `"Override Schedule?"`, packed `side=tk.LEFT` next to the slider.

### 4. Open Schedule File Button
- `ttk.Button` with text `"Open Schedule File"`, `width=20`
- Anchored left, `pady=(40, 0)` — large gap above it
- Opens the schedule file in the OS default text editor

## Behavior Details

### Slider Debouncing
When the slider moves, update the brightness label text immediately, but **debounce** the actual monitor brightness application by 100ms. Use `root.after()` and `root.after_cancel()`:
- On each slider change event, cancel any pending brightness apply callback
- Schedule a new one 100ms out
- When the debounced callback fires, apply brightness to monitors and update the tray icon

### Override Checkbox
- When **checked**: the schedule is ignored. The slider value is applied manually. The background scheduler skips applying scheduled brightness.
- When **unchecked**: immediately re-apply the current scheduled brightness (calls the schedule lookup and applies it). The background scheduler resumes normal operation.

### Background Scheduler Thread
- Runs as a daemon thread
- Sleeps 60 seconds between checks
- On each check: if override is NOT enabled, reload the schedule file from disk (to pick up edits), then use `root.after(0, ...)` to apply scheduled brightness on the main thread
- The thread checks `self.running` to know when to stop

### Open Schedule File Button
- If the schedule file doesn't exist, create it with this default content:
```
# Schedule format: HHMM brightness_value
# Example: 0800 100 means 8:00 AM at 100% brightness
0500 100
1700 90
1800 80
1900 60
2000 40
2100 20
2200 0
2300 0
```
- Then open it with the OS default text editor:
  - Windows: `os.startfile(path)`
  - macOS: `subprocess.run(['open', path])`
  - Linux: `subprocess.run(['xdg-open', path])`

### Monitor Brightness Control
Uses the `monitorcontrol` library (DDC/CI protocol):
```python
from monitorcontrol import get_monitors
for monitor in get_monitors():
    with monitor:
        monitor.set_luminance(brightness)
```
- Wrap in try/except — monitor control can fail
- If `monitorcontrol` is not installed, print a simulation message instead

### Initial Startup
On startup, after building the UI and starting the tray/scheduler:
- Apply the scheduled brightness immediately (don't wait 60 seconds for the first check)

## System Tray

### Tray Icon Image
Generate a **64x64 RGBA** icon dynamically using Pillow:
1. Start with a transparent image
2. Draw a **black rounded rectangle** background (padding=4 from edges, radius=8)
3. Inside that, draw a **yellow fill gauge** from the bottom up, proportional to current brightness percentage:
   - Inner padding = 8
   - Max fill height = `64 - (8 * 2) = 48` pixels
   - Fill height = `(brightness / 100) * max_height`
   - Yellow color: `(255, 255, 0, 255)`
   - Rounded rectangle with radius=4
   - Fill starts from the bottom edge of the inner area and goes up
4. At 0% brightness the gauge is empty (just black box). At 100% it's fully yellow.

### Tray Menu
- **Show** (default action / double-click): brings the window back
- **Quit**: sets `self.running = False`, stops the tray icon, destroys the root window

### Tray Tooltip
Set the tray icon title/tooltip to: `"Brightness Control: {brightness}%"`

### Update Tray Icon
Whenever brightness changes, regenerate the icon image and update the tooltip.

### Window Close → Minimize to Tray
Closing the window (`WM_DELETE_WINDOW`) calls `root.withdraw()` to hide the window instead of quitting. The tray icon's "Show" option (or double-click) calls `root.deiconify()`, `root.lift()`, `root.focus_force()` to restore it.

## Single Instance Enforcement

On Windows, use a named mutex to prevent multiple instances:
```python
mutex_name = "BrightnessControlApp_SingleInstance_Mutex"
kernel32 = ctypes.windll.kernel32
mutex = kernel32.CreateMutexW(None, False, mutex_name)
last_error = kernel32.GetLastError()
if last_error == 183:  # ERROR_ALREADY_EXISTS
    return True
```
- **Important**: store the mutex handle on the function itself (e.g., `is_already_running._mutex = mutex`) to prevent it from being garbage collected
- If already running, show a `messagebox.showinfo` saying "Application is already running.\nCheck the system tray." and exit
- On non-Windows platforms, skip the mutex check

## Script/Frozen Path Detection

When determining the script directory (for finding `schedule.txt`):
```python
if getattr(sys, 'frozen', False):
    script_dir = Path(sys.executable).parent.resolve()
else:
    script_dir = Path(__file__).parent.resolve()
```
This ensures the schedule file is found correctly whether running as a `.py` script or a PyInstaller `.exe`.

## Entry Point

```python
def main():
    if is_already_running():
        # show messagebox and exit
    app = BrightnessControlApp()
    app.run()

if __name__ == "__main__":
    main()
```

The `run()` method simply calls `self.root.mainloop()`.

## Summary of Architecture

Everything lives in one file: `brightness_control.py`. No separate modules. The `BrightnessControlApp` class owns the Tk root, all UI widgets, the schedule data, the background thread, and the tray icon. The `main()` function handles single-instance check and launches the app. Run it with `python brightness_control.py` after installing the requirements.  After building, ask user if they want the app to load on boot.
