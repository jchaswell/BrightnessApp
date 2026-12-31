# BrightnessApp

- **Never open pull requests here.** Commit and push straight to `master`, the default branch.
- `brightness_control.py` is the Windows app. `mac/` is the separate Swift app for Mac; see `mac/README.md`.
- Both read brightness from `schedule.txt` in the same `HHMM brightness` format, so keep it compatible.
- The 1% at 10 PM in the default schedule is intentional.
