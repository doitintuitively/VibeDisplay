# VibeDisplay

macOS menu bar utility & CLI (`vibedisplayctl`) for automatic HiDPI virtual displays on Apple Silicon, tailored for headless Mac mini + iPad Pro M4 + Sunshine/Moonlight remote Vibe Coding.

## Features

- **Automatic Headless Switch**: Detects when physical monitors disconnect or enter sleep (`CGDisplayRegisterReconfigurationCallback`, `screensDidSleepNotification`, `CGDisplayIsAsleep`) and ignores macOS's built-in `"unkn"/"virt"` fallback display, automatically activating a HiDPI `CGVirtualDisplay`.
- **In-Place Resolution Updates**: Uses ceiling canvas bounds (`3840×2752`) so switching presets never changes `CGDirectDisplayID`, keeping Sunshine's cached `MacosInputState` display bounds valid (preventing the cursor from clamping to `(0, 0)`).
- **Client-Adaptive Mode**: Reads `SUNSHINE_CLIENT_WIDTH`, `SUNSHINE_CLIENT_HEIGHT`, and `SUNSHINE_CLIENT_FPS` via `vibedisplayctl sunshine-start` to match non-4:3 clients (e.g. iPhone) while preserving your chosen HiDPI scale on matching aspect ratios.
- **Auto-Sleep Physical Monitor**: Optionally runs `pmset displaysleepnow` when a Sunshine stream begins while a physical display is still awake.
- **Gated Sunshine Watchdog**: Checks `127.0.0.1:47984` and only auto-restarts `sh.brew.sunshine` when all physical displays are off/asleep and the virtual display is active (plus syncs Sunshine if a brand-new virtual `displayID` is created while physical displays are off).

## Presets (`13" iPad Pro M4` / HiDPI)

- `full` (`ipad13_full`): `1376×1032` HiDPI (`2752×2064`px, 4:3)
- `touch` (`ipad13_touch`): `1152×864` HiDPI (`2304×1728`px, 4:3 touch-friendly)
- `large` (`ipad13_large`): `1024×768` HiDPI (`2048×1536`px, 4:3 large UI)
- `wide` (`ipad13_wide`): `1920×1080` HiDPI (`3840×2160`px, 16:9 keyboard space)
- `1610` (`ipad13_1610`): `1440×900` HiDPI (`2880×1800`px, 16:10)
- `portrait` (`ipad13_portrait`): `1032×1376` HiDPI (`2064×2752`px, 3:4)

## Build & Install

```bash
./build.sh
open -a /Applications/VibeDisplay.app
```

This compiles release binaries, packages `/Applications/VibeDisplay.app` (`LSUIElement`), ad-hoc signs it, and links `/opt/homebrew/bin/vibedisplayctl`.

## CLI Usage

```bash
vibedisplayctl status
vibedisplayctl preset touch
vibedisplayctl on wide
vibedisplayctl off
vibedisplayctl sunshine-start
vibedisplayctl sunshine-stop
vibedisplayctl restart-sunshine
```

## Sunshine Integration (`~/.config/sunshine/apps.json`)

```json
{
  "name": "Desktop",
  "image-path": "desktop.png",
  "prep-cmd": [
    {
      "do": "/opt/homebrew/bin/vibedisplayctl sunshine-start",
      "undo": "/opt/homebrew/bin/vibedisplayctl sunshine-stop"
    }
  ]
}
```
