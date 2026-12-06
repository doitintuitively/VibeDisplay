# VibeDisplay

**Use your iPad or iPhone as a crystal-clear, full-screen remote display for your Mac — even when your monitor is turned off.**

English | [简体中文](README.zh-CN.md)

---

## What It Does (In Plain English)

If you turn off the monitor on your Mac mini and connect from bed using **Moonlight + Sunshine**, macOS normally gives you a blurry `1080p` screen, big black bars on an iPad, or a mouse cursor stuck in the top-left corner.

**VibeDisplay** sits quietly in your Mac's top menu bar and fixes all of that automatically—completely free:

- **Turn off your monitor without breaking remote desktop**: As soon as your physical monitor turns off or goes to sleep, VibeDisplay creates a sharp Retina virtual screen in the background. When you turn your monitor back on, it steps aside automatically.
- **Full-screen Retina clarity on iPad & iPhone**: Automatically matches your iPad's 4:3 screen (no black bars!) or switches with one click to a bigger-button Touch mode or a 16:9 mode that leaves room for the on-screen keyboard.
- **No more stuck mouse cursor**: Keeps your virtual screen stable and automatically keeps Sunshine in sync so your mouse and trackpad work right away.
- **Auto-sleeps your desk monitor when you connect**: If your desk monitor is still awake when you start streaming from the couch, VibeDisplay puts it to sleep for you so nobody sees your screen on your desk.

---

## Quick Start (3 Steps)

### 1. Set Up Sunshine on Your Mac
1. Install **Sunshine** (either via Homebrew `brew tap LizardByte/homebrew && brew install lizardbyte/homebrew/sunshine && brew services start lizardbyte/homebrew/sunshine`, or download `Sunshine.app` from LizardByte).
2. Open **System Settings → Privacy & Security** and allow **Sunshine** under:
   - **Screen & System Audio Recording** *(so you can see the screen)*
   - **Accessibility** *(so your mouse/trackpad and keyboard work)*
   - **Input Monitoring** *(recommended)*
   > **Homebrew tip:** When clicking `+` in System Settings, press `⌘+Shift+G` and paste the real binary path `/opt/homebrew/Cellar/sunshine/<version>/bin/sunshine` instead of the shortcut in `/opt/homebrew/opt`.
3. Open `https://localhost:47990` on your Mac to create a Sunshine login.

### 2. Install VibeDisplay

#### Option A: Download Prebuilt App (Recommended, Signed & Notarized, no Xcode needed)
1. Download `VibeDisplay-v1.0.0-macos-universal.dmg` (or `.zip`, Apple Silicon + Intel) from the [**Releases**](https://github.com/doitintuitively/VibeDisplay/releases/latest) page.
2. Open the DMG and drag **VibeDisplay.app** into **Applications**, then open it—no Gatekeeper warnings.
3. *(Optional)* To also link the `vibedisplayctl` CLI into your `PATH`, run `./install.sh` from the DMG/unzipped folder or symlink it:
   ```bash
   ln -sf /Applications/VibeDisplay.app/Contents/MacOS/vibedisplayctl /opt/homebrew/bin/vibedisplayctl
   ```

#### Option B: Build from Source
Open **Terminal** on your Mac and run:

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

Then click the **VibeDisplay** icon in your Mac's top menu bar and check **Launch at Login**.

*(Optional but recommended)* Add these 4 lines to your `"Desktop"` entry in `~/.config/sunshine/apps.json` so Moonlight automatically wakes the right screen size when you connect:

```json
"prep-cmd": [
  {
    "do": "/opt/homebrew/bin/vibedisplayctl sunshine-start",
    "undo": "/opt/homebrew/bin/vibedisplayctl sunshine-stop"
  }
]
```

### 3. Connect from Moonlight on Your iPad / iPhone
1. Open **Moonlight**, tap your Mac, and enter the 4-digit PIN at `https://localhost:47990`. *(Away from home? Turn on Tailscale on both devices and add your Mac's `100.x.y.z` Tailscale IP in Moonlight.)*
2. In Moonlight **Settings**:
   - **Resolution → Custom**: enter your iPad's native size (for 13" iPad Pro M4: `2752 × 2064`) for true full-screen.
   - **Enable HDR**: turn **OFF** *(macOS virtual displays & Sunshine macOS only support SDR; HDR makes colors look washed out).*
   - **Video Codec**: **HEVC (H.265)** for crisp text.
   - **Touch Mode**: choose **Trackpad** (1 finger moves cursor, 2 fingers scroll, **3-finger tap** brings up the keyboard).

---

## Menu Bar Guide

Click the **VibeDisplay** icon in your Mac menu bar anytime:

- **Auto Virtual Display When Physical Off**: Automatically creates the virtual screen when your monitor turns off.
- **Adapt Aspect Ratio to Moonlight Client**: Automatically adjusts screen shape if you connect from a different device (like an iPhone).
- **Sleep Physical Display on Stream Start**: Turns off your desk monitor automatically when Moonlight connects.
- **Auto-Sync/Recover Sunshine (Only When Display Off)**: Automatically restarts Sunshine if it gets stuck—**only** when your desk monitor is already off.
- **Swap Ctrl ↔ Cmd for Sunshine Input *(Optional, Default Off)***: Only intercepts keyboard events injected by Sunshine (leaving physical Mac keyboards untouched) and swaps `Ctrl` ↔ `Cmd`. Great if you want `Ctrl+C/V` and `Ctrl+Space` on an iPad external keyboard to act like `Cmd+C/V` and `Cmd+Space` on macOS without triggering iPadOS Spotlight (`Cmd+Space`). *(Requires granting Accessibility to `VibeDisplay.app` only if enabled.)*
- **Fix Sunshine Disappearing Cursor *(Optional, Default Off)***: Works around the macOS Sunshine bug where typing or switching IME hides the cursor (`setHiddenUntilMouseMoves`) and Sunshine's `CGWarpMouseCursorPosition` fails to unhide it until you hover the Dock. *(Uses the same optional Accessibility tap.)*
- **HiDPI Resolution Presets**:
  - **iPad Pro 13" Native**: Full 4:3 Retina sharpness.
  - **Touch Zoom / Large UI**: Bigger buttons & text for pure finger/trackpad use.
  - **16:9 Keyboard Space**: Leaves black space at the bottom so the iPad on-screen keyboard doesn't cover your bottom bar.
  - **Portrait**: Vertical screen mode.

---

## Common Questions (FAQ)

- **Why is my mouse stuck in the top-left corner?**
  Make sure **Accessibility** permission is granted to Sunshine's real binary path, and keep `Auto-Sync/Recover Sunshine` checked in VibeDisplay.
- **Why can't I type Chinese / non-English IME directly with the iPad on-screen keyboard?**
  Moonlight iOS only sends raw English key presses, not composed IME words from iPadOS. Keep the **iPad keyboard on English (ABC)** and switch **your Mac's input method** (top-right corner of the Mac screen) to Chinese/IME—or copy text on iPad and paste on Mac with Apple Universal Clipboard.
- **Moonlight says "failed to start the specified application"?**
  Make sure `prep-cmd` calls `/opt/homebrew/bin/vibedisplayctl sunshine-start` directly without wrapping it in `/bin/sh -c '...'`.
- **Why isn't this on the Mac App Store?**
  Apple keeps virtual display creation as an internal API, so open-source tools like VibeDisplay, DeskPad, and BetterDisplay have to be installed outside the App Store.

---

## Technical Details (For Developers)

The sections below document the macOS CoreGraphics internals, Sunshine compatibility fixes, CLI API, and custom preset configuration.

### Architecture & Why Existing Tools Fail Headless

```mermaid
flowchart LR
    A["Physical Monitor Off / Asleep"] --> B["Filter out macOS 'unkn/virt' fallback (0x756E6B6E/0x76697274)"]
    B --> C["Create HiDPI CGVirtualDisplay (3840x2752 ceiling)"]
    C --> D["Wait 600ms & resync Sunshine (only if physical off)"]
    E["Moonlight Connects"] --> F["vibedisplayctl sunshine-start reads SUNSHINE_CLIENT_*"]
    F --> G["pmset displaysleepnow (if physical awake) + in-place apply()"]
```

1. **macOS `"unkn"/"virt"` Headless Fallback**: When no physical monitor is connected on Apple Silicon / macOS 14–26, WindowServer spawns a non-HiDPI `1920×1080` virtual fallback display (`vendorID = 0x756E6B6E`, `modelID = 0x76697274`) and `CGDisplayIOServicePort` often returns `0` even for physical displays on Apple Silicon. VibeDisplay filters displays by vendor/model IDs (`0x756E6B6E`, `0x76697274`, `0xEEEE`, BetterDisplay `2198:4119`, DeskPad `0x3456`) and tracks `CGDisplayRegisterReconfigurationCallback`, `screensDidSleepNotification`, and `CGDisplayIsAsleep`.
2. **Fixing Sunshine's `libvirtualhid` `(0, 0)` Cursor Clamp Bug**: Sunshine's macOS input backend (`MacosInputState`) calls `CGMainDisplayID()` once at startup and caches that `CGDirectDisplayID`. Every mouse event (`submit_relative_motion` and `submit_absolute_motion`) clamps coordinates against `CGDisplayBounds(cachedID)`. If a virtual display is destroyed and recreated with a new ID, `CGDisplayBounds(oldID)` returns `(0, 0, 0, 0)`, pinning the cursor to `(0, 0)`. VibeDisplay solves this in two ways:
   - **Immutable `displayID` across preset switches**: `CGVirtualDisplayDescriptor` uses ceiling bounds (`3840×2752`), so switching presets or client aspect ratios calls `CGVirtualDisplay.apply(_:)` in-place without changing `displayID` (also avoiding the `CGBeginDisplayConfiguration` orphan bug).
   - **Gated Sunshine Resync**: Whenever a brand-new virtual `displayID` is created while all physical monitors are off/asleep and no stream is active, `SunshineWatchdog` restarts Sunshine (`sh.brew.sunshine`, `sh.brew.sunshine-beta`, or `Sunshine.app`) so `MacosInputState` binds to the live `displayID`.
3. **Adaptive Client Resolution**: `vibedisplayctl sunshine-start` reads `SUNSHINE_CLIENT_WIDTH`, `SUNSHINE_CLIENT_HEIGHT`, and `SUNSHINE_CLIENT_FPS`. If the client's aspect ratio matches your selected preset (within 3%), your chosen HiDPI scale (e.g. Touch Zoom) is preserved; otherwise a matching HiDPI canvas is applied in-place.
4. **Sunshine `prep-cmd` Parsing Caveat**: Sunshine tokenizes `prep-cmd` commands directly without a full shell quote parser—invoking `/opt/homebrew/bin/vibedisplayctl` directly avoids exit code `2` errors, and `vibedisplayctl` exits `0` gracefully on `sunshine-start` / `sunshine-stop` if the daemon isn't running.

### Built-in & Custom Presets (`~/.config/vibedisplay/presets.json`)

| Preset ID | Alias | Logical HiDPI | Pixel Canvas | Notes |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13" iPad Pro M4 native 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | Larger UI for touch/trackpad |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | Extra-large 4:3 UI |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11" iPad Pro M4 native |
| `ipad13_wide` | `wide`, `1080p`, `4k` | `1920×1080` | `3840×2160` | 16:9 |
| `qhd_hidpi` | `qhd`, `720p` | `1280×720` | `2560×1440` | Scaled 16:9 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 workspace |
| `ipad13_portrait` | `portrait` | `1032×1376` | `2064×2752` | Portrait 3:4 |

Custom presets in `~/.config/vibedisplay/presets.json`:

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

### CLI Reference (`vibedisplayctl`)

Communicates over `~/Library/Application Support/VibeDisplay/control.sock`:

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
vibedisplayctl quit                    # Cleanly tear down virtual display and quit
```

### Requirements & License

- **Requirements**: macOS 14+, Xcode or Swift 6 toolchain (`./build.sh`)
- **Logs**: `~/Library/Logs/VibeDisplay.log`
- **License**: MIT — see [LICENSE](LICENSE)
