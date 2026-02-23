"""
Main entry point for the WindsurfBrightnessControl application.
"""
import sys
import os
import ctypes
from pathlib import Path
from .ui.main_window import MainWindow
from .monitor_control import MonitorController
from .schedule_manager import ScheduleManager

def is_already_running():
    """Check if another instance is already running using Windows mutex."""
    mutex_name = "WindsurfBrightnessControl"
    mutex = ctypes.windll.kernel32.CreateMutexW(None, False, mutex_name)
    last_error = ctypes.windll.kernel32.GetLastError()
    
    if last_error == 183:  # ERROR_ALREADY_EXISTS
        return True
    return False

def main():
    """Main application entry point."""
    # Check for existing instance
    if is_already_running():
        ctypes.windll.user32.MessageBoxW(
            0,
            "WindsurfBrightnessControl is already running.\n"
            "Check the system tray for the application icon.",
            "WindsurfBrightnessControl",
            0x40,  # MB_ICONINFORMATION
        )
        sys.exit(0)
    
    # Initialize components
    monitor_controller = MonitorController()
    schedule_manager = ScheduleManager()
    app = MainWindow(monitor_controller, schedule_manager)
    
    # Start the application
    app.run()

if __name__ == "__main__":
    # Add the project root to the Python path
    project_root = str(Path(__file__).parent.parent)
    if project_root not in sys.path:
        sys.path.insert(0, project_root)
    
    main()
