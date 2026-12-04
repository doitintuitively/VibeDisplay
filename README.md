# VibeDisplay

**Turn any headless Apple Silicon Mac into a crisp, Apollo-style Sunshine + Moonlight workstation — free, native, and open source.**

English | [简体中文](README.zh-CN.md)

---

## Overview

If you run a headless **Mac mini / Mac Studio** (or turn off your physical monitor when coding from bed on an **iPad Pro**, **iPhone**, or laptop via **Sunshine + Moonlight**), macOS throws three nasty surprises at you:

1. **Blurry `1920×1080` non-HiDPI fallback screen** (`"unkn"/"virt"` display) or black screen when your physical monitor powers off.
2. **Wrong aspect ratio & tiny text** (16:9 desktop crammed onto a 4:3 iPad screen with thick black bars).
3. **Mouse cursor permanently trapped at top-left `(0, 0)`** because Sunshine's macOS input backend (`libvirtualhid`) caches `CGMainDisplayID()` once at startup and clamps cursor movement to that old display's bounds.

**VibeDisplay** is a lightweight native Swift menu bar app (`LSUIElement`) + CLI (`vibedisplayctl`) built to solve this exact workflow—zero bloat, zero paid license required.

### How It Works

```mermaid
flowchart LR
    A["Physical Monitor Turns Off / Sleeps"] --> B["VibeDisplay ignores macOS 'unkn/virt' fallback"]
    B --> C["Creates HiDPI CGVirtualDisplay (2x Retina)"]
    C --> D["Syncs Sunshine input displayID (when physical off)"]
    E["Moonlight Connects (Wi-Fi / Tailscale)"] --> F["prep-cmd: vibedisplayctl sunshine-start"]
    F --> G["Sleeps awake physical monitor & adapts client ratio"]
    G --> H["In-place CGVirtualDisplay.apply() keeps displayID fixed (no cursor lock!)"]
```

### How VibeDisplay Compares

| Feature | VibeDisplay | BetterDisplay Pro | DeskPad | FreeDisplay |
|---|---|---|---|---|
| Price | **Free (MIT)** | $21.99 | Free (MIT) | Free (MIT) |
| Auto HiDPI virtual screen when monitor turns off | **Yes** | Manual / Pro | No (windowed 2nd screen) | Manual |
| Ignores macOS `"unkn"/"virt"` headless fallback | **Yes** | Yes | No | No |
| Sunshine `SUNSHINE_CLIENT_*` adaptive resolution | **Yes** | No | No | No |
| In-place resolution switch (fixes `(0,0)` cursor trap) | **Yes** | Partial | N/A | No |
| Auto-sleep physical display on stream start | **Yes** | No | No | No |
| Gated Sunshine health watchdog & one-click restart | **Yes** | No | No | No |

---

## Features

- **Automatic Headless Takeover**: Watches `CGDisplayRegisterReconfigurationCallback`, `screensDidSleepNotification`, and `CGDisplayIsAsleep`, filtering out macOS's built-in `"unkn"/"virt"` fallback display so your HiDPI virtual screen engages automatically whenever all physical monitors are off or disconnected.
- **Fixes Sunshine Cursor Stuck at `(0, 0)`**: Reserves ceiling canvas bounds (`3840×2752`) so switching presets or client aspect ratios updates the virtual display **in-place** without changing `CGDirectDisplayID`. When a brand-new virtual display ID is created while physical monitors are off, VibeDisplay automatically restarts Sunshine so `MacosInputState` binds to the live ID.
- **Client-Adaptive Resolution**: Reads `SUNSHINE_CLIENT_WIDTH`, `SUNSHINE_CLIENT_HEIGHT`, and `SUNSHINE_CLIENT_FPS` inside Sunshine's `prep-cmd`. Connecting from an iPhone (`19.5:9`), 16:9 monitor, or 4:3 iPad automatically matches the client aspect ratio—while preserving your preferred HiDPI scale (e.g., Touch Zoom) when the aspect ratio already matches.
- **Physical Monitor Protection**: Optionally puts awake physical monitors to sleep (`pmset displaysleepnow`) as soon as a Moonlight stream starts.
- **Gated Sunshine Watchdog**: Polls `127.0.0.1:47984` every 15s and only auto-restarts Sunshine (supporting Homebrew `sh.brew.sunshine`, `sh.brew.sunshine-beta`, and `Sunshine.app`) when **all physical displays are off/asleep** and the virtual display is active.

---

## Step-by-Step Setup Guide

### Step 1: Install & Grant Permissions to Sunshine (Mac Host)

1. Install Sunshine via Homebrew (or `.dmg` from LizardByte Releases):
   ```bash
   brew tap LizardByte/homebrew
   brew install lizardbyte/homebrew/sunshine
   brew services start lizardbyte/homebrew/sunshine
   ```
2. Open **System Settings → Privacy & Security** on your Mac and enable all three permissions for the **real** Sunshine binary (for Homebrew, press `⌘+Shift+G` in the file picker and paste `/opt/homebrew/Cellar/sunshine/<version>/bin/sunshine`, not just the symlink):
   - **Screen & System Audio Recording** (required for video capture)
   - **Accessibility** (required for mouse/trackpad & keyboard injection)
   - **Input Monitoring** (recommended for reliable input handling)
3. Restart Sunshine:
   ```bash
   brew services restart lizardbyte/homebrew/sunshine
   ```
4. Open `https://localhost:47990` in your Mac browser to set your Sunshine username/password.

### Step 2: Build & Launch VibeDisplay

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

- `build.sh` compiles Release binaries, packages `/Applications/VibeDisplay.app` (`LSUIElement` menu bar app, no Dock icon), ad-hoc signs it, and links `vibedisplayctl` to your `PATH` (`$(brew --prefix)/bin` or `/usr/local/bin`).
- Click the **VibeDisplay** icon in the macOS menu bar and enable **Launch at Login**.

### Step 3: Wire VibeDisplay into Sunshine (`apps.json`)

Edit `~/.config/sunshine/apps.json` and add `prep-cmd` to your `"Desktop"` entry (use `/usr/local/bin/vibedisplayctl` if not on Apple Silicon Homebrew):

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

*(Important: Invoke `/opt/homebrew/bin/vibedisplayctl` directly without wrapping it in `/bin/sh -c '...'`, as Sunshine's command tokenizer does not evaluate shell quotes.)*

Restart Sunshine once after editing `apps.json`.

### Step 4: Recommended Moonlight Settings (iPad / iPhone)

1. **Pair**: Open Moonlight on your iPad → select your Mac (or tap `+` and enter your Mac's LAN IP, or **Tailscale IP** `100.x.y.z` when away from home) → enter the PIN in `https://localhost:47990`.
2. **Resolution**: Set **Resolution → Custom** and match your device (e.g. `2752 × 2064` for 13" iPad Pro M4) for zero black bars.
3. **Disable HDR**: Turn **Enable HDR OFF** in Moonlight settings (macOS `CGVirtualDisplay` and Sunshine macOS host are SDR-only; leaving HDR on can cause washed-out colors).
4. **Codec & Frame Rate**: Select **HEVC (H.265)** and **60 / 120 FPS** for razor-sharp IDE text.
5. **No Physical Keyboard Tips**:
   - Set **Touch Mode → Trackpad** (one-finger cursor, two-finger scroll, three-finger tap to toggle the on-screen keyboard).
   - Need bottom screen room for the on-screen keyboard? Switch VibeDisplay to **`16:9 Keyboard Space (1920×1080 HiDPI)`** (`vibedisplayctl preset wide`).
   - Need bigger buttons/text for finger tapping? Switch to **`Touch Zoom (1152×864 HiDPI)`** (`vibedisplayctl preset touch`).

---

## Built-in & Custom Presets

| Preset ID | Alias | Logical HiDPI | Pixel Canvas | Notes |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13" iPad Pro M4 native 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | Larger UI for touch/trackpad |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | Extra-large 4:3 UI |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11" iPad Pro M4 native |
| `ipad13_wide` | `wide`, `1080p`, `4k` | `1920×1080` | `3840×2160` | 16:9 (leaves bottom space for iPad keyboard) |
| `qhd_hidpi` | `qhd`, `720p` | `1280×720` | `2560×1440` | Scaled 16:9 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 MacBook-style workspace |
| `ipad13_portrait` | `portrait` | `1032×1376` | `2064×2752` | Portrait 3:4 |

You can also override or add custom presets in `~/.config/vibedisplay/presets.json`:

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

## CLI Reference

```bash
vibedisplayctl status                  # JSON status of physical/virtual displays & Sunshine
vibedisplayctl preset touch            # Switch preset in-place (keeps displayID intact)
vibedisplayctl on wide                 # Force virtual display on
vibedisplayctl off                     # Return to automatic mode
vibedisplayctl sunshine-start          # Called by Sunshine prep-cmd (reads SUNSHINE_CLIENT_*)
vibedisplayctl sunshine-stop           # Called by Sunshine undo prep-cmd
vibedisplayctl auto on|off             # Toggle auto takeover when physical monitor sleeps/disconnects
vibedisplayctl adaptive on|off         # Toggle Moonlight client aspect-ratio adaptation
vibedisplayctl sleep-physical on|off   # Toggle auto-sleeping physical display on stream start
vibedisplayctl sunshine-recover on|off # Toggle gated Sunshine auto-recovery
vibedisplayctl restart-sunshine        # Restart Sunshine immediately
```

---

## FAQ & Troubleshooting

- **Mouse stuck at top-left `(0, 0)` after display change?**
  Make sure **Accessibility** is enabled for Sunshine's real binary path, and keep `Auto-Sync/Recover Sunshine` enabled in VibeDisplay so Sunshine binds to the new `displayID` whenever a fresh virtual display appears.
- **"Failed to start the specified application" in Moonlight?**
  Check `~/Library/Logs/VibeDisplay.log` and `~/.config/sunshine/sunshine.log`. Ensure `prep-cmd` calls `/opt/homebrew/bin/vibedisplayctl sunshine-start` directly without `/bin/sh -c '...'` quoting.
- **Can't type Chinese / IME characters using the iPad on-screen keyboard?**
  Moonlight iOS forwards raw keycodes rather than iPadOS IME-composed text. Keep your **iPad keyboard in English (ABC)** and switch **macOS's input source** (top-right menu bar) to Pinyin, or use Apple Universal Clipboard (`Copy` on iPad → `Paste` on Mac).
- **Why isn't it available on the Mac App Store?**
  Like BetterDisplay and DeskPad, VibeDisplay relies on Apple's private `CGVirtualDisplay` CoreGraphics API.

## Requirements & Compatibility

- macOS 14+ (tested on Apple Silicon M4 / macOS 26)
- Xcode or Swift 6 toolchain to build from source

## License

MIT — see [LICENSE](LICENSE).
