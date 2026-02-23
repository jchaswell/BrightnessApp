"""
Monitor Brightness Control Application
Automatically adjusts monitor brightness based on a schedule with manual override capability.
"""

import tkinter as tk
from tkinter import ttk, messagebox
import threading
import time
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path
import ctypes

try:
    from monitorcontrol import get_monitors
    MONITOR_CONTROL_AVAILABLE = True
except ImportError:
    MONITOR_CONTROL_AVAILABLE = False
    print("Warning: monitorcontrol not installed. Monitor brightness control will be simulated.")

try:
    import pystray
    from PIL import Image, ImageDraw, ImageFont
    TRAY_AVAILABLE = True
except ImportError:
    TRAY_AVAILABLE = False
    print("Warning: pystray/Pillow not installed. System tray icon will be disabled.")


class BrightnessControlApp:
    def __init__(self):
        self.root = tk.Tk()
        self.root.title("BrightnessControl")
        self.root.geometry("500x350")
        self.root.resizable(False, False)
        
        # App state
        self.current_brightness = 100
        self.override_enabled = tk.BooleanVar(value=False)
        self.running = True
        self.tray_icon = None
        self.schedule = []
        
        # Get script directory for schedule file
        # When running as PyInstaller exe, use the exe's directory
        if getattr(sys, 'frozen', False):
            self.script_dir = Path(sys.executable).parent.resolve()
        else:
            self.script_dir = Path(__file__).parent.resolve()
        self.schedule_file = self.script_dir / "schedule.txt"
        
        # Load schedule
        self.load_schedule()
        
        # Setup UI
        self.setup_ui()
        
        # Setup system tray
        if TRAY_AVAILABLE:
            self.setup_tray()
        
        # Start background scheduler
        self.scheduler_thread = threading.Thread(target=self.scheduler_loop, daemon=True)
        self.scheduler_thread.start()
        
        # Handle window close - minimize to tray instead
        self.root.protocol("WM_DELETE_WINDOW", self.hide_to_tray)
        
        # Apply initial brightness based on schedule
        self.apply_scheduled_brightness()
    
    def setup_ui(self):
        # Main frame with padding
        main_frame = ttk.Frame(self.root, padding="20")
        main_frame.pack(fill=tk.BOTH, expand=True)
        
        # Status label
        self.status_label = tk.Label(
            main_frame, 
            text="Status: Running", 
            fg="green",
            font=("Segoe UI", 11)
        )
        self.status_label.pack(anchor=tk.W, pady=(20, 40))
        
        # Brightness frame
        brightness_frame = ttk.Frame(main_frame)
        brightness_frame.pack(fill=tk.X, pady=(0, 20))
        
        # Brightness label
        self.brightness_label = tk.Label(
            brightness_frame,
            text=f"Brightness: {self.current_brightness}%",
            font=("Segoe UI", 10)
        )
        self.brightness_label.pack(anchor=tk.W)
        
        # Slider and button frame
        slider_frame = ttk.Frame(brightness_frame)
        slider_frame.pack(fill=tk.X, pady=(5, 0))
        
        # Brightness slider
        self.brightness_slider = ttk.Scale(
            slider_frame,
            from_=0,
            to=100,
            orient=tk.HORIZONTAL,
            length=250,
            command=self.on_slider_change
        )
        self.brightness_slider.set(self.current_brightness)
        self.brightness_slider.pack(side=tk.LEFT, padx=(0, 20))
        
        # Override checkbox
        self.override_checkbox = ttk.Checkbutton(
            slider_frame,
            text="Override Schedule?",
            variable=self.override_enabled,
            command=self.on_override_change
        )
        self.override_checkbox.pack(side=tk.LEFT)
        
        # Open Schedule File button
        self.open_schedule_button = ttk.Button(
            main_frame,
            text="Open Schedule File",
            command=self.open_schedule_file,
            width=20
        )
        self.open_schedule_button.pack(anchor=tk.W, pady=(40, 0))
    
    def on_slider_change(self, value):
        brightness = int(float(value))
        self.brightness_label.config(text=f"Brightness: {brightness}%")
        
        # Debounce: cancel previous pending apply and schedule a new one
        if hasattr(self, '_slider_after_id') and self._slider_after_id:
            self.root.after_cancel(self._slider_after_id)
        
        # Apply brightness after 100ms of no slider movement (debounce)
        self._slider_after_id = self.root.after(100, lambda: self._apply_slider_brightness(brightness))
    
    def _apply_slider_brightness(self, brightness):
        """Apply brightness from slider with debouncing."""
        self._slider_after_id = None
        self.current_brightness = brightness
        
        # Apply to monitors
        if MONITOR_CONTROL_AVAILABLE:
            try:
                for monitor in get_monitors():
                    with monitor:
                        monitor.set_luminance(brightness)
            except Exception as e:
                print(f"Error setting brightness: {e}")
        else:
            print(f"[Simulated] Setting brightness to {brightness}%")
        
        # Update tray icon
        self.update_tray_icon()
    
    def on_override_change(self):
        if not self.override_enabled.get():
            # Override disabled, apply scheduled brightness
            self.apply_scheduled_brightness()
    
    def apply_manual_brightness(self):
        brightness = int(self.brightness_slider.get())
        self.set_brightness(brightness)
    
    def set_brightness(self, brightness):
        self.current_brightness = brightness
        self.brightness_label.config(text=f"Brightness: {brightness}%")
        self.brightness_slider.set(brightness)
        
        # Apply to monitors
        if MONITOR_CONTROL_AVAILABLE:
            try:
                for monitor in get_monitors():
                    with monitor:
                        monitor.set_luminance(brightness)
            except Exception as e:
                print(f"Error setting brightness: {e}")
        else:
            print(f"[Simulated] Setting brightness to {brightness}%")
        
        # Update tray icon
        self.update_tray_icon()
    
    def load_schedule(self):
        """Load schedule from file. Format: HHMM brightness_value"""
        self.schedule = []
        
        if not self.schedule_file.exists():
            print(f"Schedule file not found: {self.schedule_file}")
            return
        
        try:
            with open(self.schedule_file, 'r') as f:
                for line in f:
                    line = line.strip()
                    if not line or line.startswith('#'):
                        continue
                    
                    parts = line.split()
                    if len(parts) >= 2:
                        time_str = parts[0]
                        brightness = int(parts[1])
                        
                        # Parse HHMM format
                        hour = int(time_str[:2])
                        minute = int(time_str[2:]) if len(time_str) > 2 else 0
                        
                        self.schedule.append({
                            'hour': hour,
                            'minute': minute,
                            'brightness': brightness
                        })
            
            # Sort by time
            self.schedule.sort(key=lambda x: (x['hour'], x['minute']))
            print(f"Loaded {len(self.schedule)} schedule entries")
            
        except Exception as e:
            print(f"Error loading schedule: {e}")
    
    def get_scheduled_brightness(self):
        """Get brightness value based on current time and schedule."""
        if not self.schedule:
            return self.current_brightness
        
        now = datetime.now()
        current_minutes = now.hour * 60 + now.minute
        
        # Find the most recent scheduled time
        applicable_brightness = self.schedule[-1]['brightness']  # Default to last entry (wraps around)
        
        for entry in self.schedule:
            entry_minutes = entry['hour'] * 60 + entry['minute']
            if entry_minutes <= current_minutes:
                applicable_brightness = entry['brightness']
            else:
                break
        
        return applicable_brightness
    
    def apply_scheduled_brightness(self):
        """Apply brightness from schedule if override is not enabled."""
        if not self.override_enabled.get():
            brightness = self.get_scheduled_brightness()
            self.set_brightness(brightness)
    
    def scheduler_loop(self):
        """Background loop that checks schedule every minute."""
        while self.running:
            time.sleep(60)  # Check every minute
            
            if self.running and not self.override_enabled.get():
                # Reload schedule in case it was modified
                self.load_schedule()
                
                # Apply scheduled brightness
                self.root.after(0, self.apply_scheduled_brightness)
    
    def open_schedule_file(self):
        """Open the schedule file in the default text editor."""
        # Create file if it doesn't exist
        if not self.schedule_file.exists():
            with open(self.schedule_file, 'w') as f:
                f.write("# Schedule format: HHMM brightness_value\n")
                f.write("# Example: 0800 100 means 8:00 AM at 100% brightness\n")
                f.write("0500 100\n")
                f.write("1700 90\n")
                f.write("1800 80\n")
                f.write("1900 60\n")
                f.write("2000 40\n")
                f.write("2100 20\n")
                f.write("2200 0\n")
                f.write("2300 0\n")
        
        # Open with default editor
        if sys.platform == 'win32':
            os.startfile(self.schedule_file)
        elif sys.platform == 'darwin':
            subprocess.run(['open', self.schedule_file])
        else:
            subprocess.run(['xdg-open', self.schedule_file])
    
    def create_tray_icon_image(self):
        """Create a dynamic tray icon showing brightness level as a fill gauge."""
        size = 64
        image = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        draw = ImageDraw.Draw(image)
        
        # Draw a rounded square background (black)
        padding = 4
        draw.rounded_rectangle(
            [padding, padding, size - padding, size - padding],
            radius=8,
            fill=(0, 0, 0, 255)
        )
        
        # Calculate fill height based on brightness percentage
        inner_padding = 8
        max_height = size - (inner_padding * 2)
        fill_height = int((self.current_brightness / 100) * max_height)
        
        # Draw yellow fill from bottom up
        if fill_height > 0:
            fill_top = size - inner_padding - fill_height
            draw.rounded_rectangle(
                [inner_padding, fill_top, size - inner_padding, size - inner_padding],
                radius=4,
                fill=(255, 255, 0, 255)  # Pure yellow
            )
        
        return image
    
    def setup_tray(self):
        """Setup system tray icon."""
        def on_show(icon, item):
            self.root.after(0, self.show_window)
        
        def on_quit(icon, item):
            self.running = False
            icon.stop()
            self.root.after(0, self.root.destroy)
        
        menu = pystray.Menu(
            pystray.MenuItem("Show", on_show, default=True),
            pystray.MenuItem("Quit", on_quit)
        )
        
        self.tray_icon = pystray.Icon(
            "BrightnessControl",
            self.create_tray_icon_image(),
            f"Brightness Control: {self.current_brightness}%",
            menu
        )
        
        # Run tray icon in separate thread
        tray_thread = threading.Thread(target=self.tray_icon.run, daemon=True)
        tray_thread.start()
    
    def update_tray_icon(self):
        """Update tray icon with current brightness."""
        if self.tray_icon and TRAY_AVAILABLE:
            self.tray_icon.icon = self.create_tray_icon_image()
            self.tray_icon.title = f"Brightness Control: {self.current_brightness}%"
    
    def hide_to_tray(self):
        """Hide window to system tray."""
        self.root.withdraw()
    
    def show_window(self):
        """Show window from system tray."""
        self.root.deiconify()
        self.root.lift()
        self.root.focus_force()
    
    def run(self):
        """Start the application."""
        self.root.mainloop()


def is_already_running():
    """Check if another instance is already running using Windows mutex."""
    if sys.platform == 'win32':
        mutex_name = "BrightnessControlApp_SingleInstance_Mutex"
        kernel32 = ctypes.windll.kernel32
        mutex = kernel32.CreateMutexW(None, False, mutex_name)
        last_error = kernel32.GetLastError()
        
        ERROR_ALREADY_EXISTS = 183
        if last_error == ERROR_ALREADY_EXISTS:
            return True
        
        # Keep mutex handle alive by storing it
        is_already_running._mutex = mutex
    return False


def main():
    # Check for existing instance
    if is_already_running():
        # Show message and exit
        root = tk.Tk()
        root.withdraw()
        messagebox.showinfo("Brightness Control", "Application is already running.\nCheck the system tray.")
        root.destroy()
        sys.exit(0)
    
    app = BrightnessControlApp()
    app.run()


if __name__ == "__main__":
    main()
