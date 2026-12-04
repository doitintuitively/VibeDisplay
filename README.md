# VibeDisplay

**Apollo-style HiDPI virtual display companion for headless Macs & Sunshine + Moonlight**

English | [简体中文](README.zh-CN.md)

VibeDisplay is a lightweight native macOS menu bar app and CLI (`vibedisplayctl`) designed for Apple Silicon Macs (such as a headless Mac mini) streaming to iPad Pro, iPhone, or other Moonlight clients.

## Why VibeDisplay?

- **True Headless Auto-Switching**: Detects when physical monitors disconnect or enter display sleep (`CGDisplayRegisterReconfigurationCallback`, `screensDidSleepNotification`, `CGDisplayIsAsleep`) and ignores macOS's built-in `"unkn"/"virt"` fallback display (`1920×1080` non-HiDPI), automatically creating a crisp HiDPI virtual display.
- **Fixes Sunshine Cursor Stuck at `(0, 0)`**: On macOS, Sunshine's `libvirtualhid` input backend caches `CGMainDisplayID()` once at startup and clamps cursor movement to `CGDisplayBounds(cachedID)`. VibeDisplay keeps the virtual `CGDirectDisplayID` immutable across preset switches via in-place `CGVirtualDisplay.apply(_:)` updates, and automatically syncs Sunshine when a brand-new virtual display ID is created while physical monitors are off.
- **Client-Adaptive Resolution**: Reads `SUNSHINE_CLIENT_WIDTH`, `SUNSHINE_CLIENT_HEIGHT`, and `SUNSHINE_CLIENT_FPS` from Sunshine `prep-cmd` to adapt the virtual display aspect ratio & HiDPI resolution to connecting clients (while preserving your chosen UI scaling preset when aspect ratios already match).
- **Sleep Physical Monitor on Stream Start**: Optionally runs `pmset displaysleepnow` when a Moonlight stream starts while a physical monitor is still awake, letting the virtual display take over cleanly.
- **Gated Sunshine Watchdog**: Monitors `127.0.0.1:47984` and only auto-restarts Sunshine (`brew services` or `Sunshine.app`) when all physical displays are off/asleep and the virtual display is active.

## Requirements

- macOS 14+ (tested on Apple Silicon M4 / macOS 26)
- Xcode or Swift 6 toolchain to build from source

> **Note**: Like BetterDisplay and DeskPad, VibeDisplay uses Apple's private `CGVirtualDisplay` CoreGraphics API, so it cannot be distributed on the Mac App Store. Also note that `CGVirtualDisplay` and Sunshine on macOS support **SDR** only (not HDR).

## Build & Install

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

`build.sh` builds release binaries, packages `/Applications/VibeDisplay.app` (`LSUIElement`), ad-hoc signs it, and links `vibedisplayctl` into Homebrew's `bin` (or `/usr/local/bin`).

## Built-in & Custom Presets

| Preset ID | Alias | Logical HiDPI | Pixel Canvas | Notes |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13" iPad Pro M4 native 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | Larger UI for touch/trackpad |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | Extra-large 4:3 UI |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11" iPad Pro M4 native |
| `ipad13_wide` | `wide`, `1080p`, `4k` | `1920×1080` | `3840×2160` | 16:9 (leaves bottom space for iPad on-screen keyboard) |
| `qhd_hidpi` | `qhd`, `720p` | `1280×720` | `2560×1440` | Scaled 16:9 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 MacBook-style workspace |
| `ipad13_portrait` | `portrait` | `1032×1376` | `2064×2752` | Portrait 3:4 |

You can also define custom presets in `~/.config/vibedisplay/presets.json`:

```json
[
  {
    "id": "my_custom",
    "title": "Custom 3:2 (1500×1000 HiDPI)",
    "pixelWidth": 3000,
    "pixelHeight": 2000,
    "logicalWidth": 1500,
    "logicalHeight": 1000,
    "hiDPI": true,
    "refreshRate": 120
  }
]
```

## Sunshine Integration

Add `prep-cmd` to your `"Desktop"` entry in `~/.config/sunshine/apps.json` (replace the path if `vibedisplayctl` is in `/usr/local/bin`):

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

Make sure Sunshine has **Screen & System Audio Recording**, **Accessibility**, and **Input Monitoring** permissions in **System Settings → Privacy & Security**.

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

## License

MIT — see [LICENSE](LICENSE).
