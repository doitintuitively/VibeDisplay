# VibeDisplay

**关掉 Mac 显示器，也能让你的 iPad / iPhone 变成高清、满屏、鼠标丝滑的远程电脑屏幕。**

[English](README.md) | 简体中文

---

## 它是干嘛的？（大白话版）

如果你有一台 Mac mini（或关了屏幕的 Mac），想躺在床上用 **iPad + Moonlight + Sunshine** 远程写代码、看网页，默认经常会遇到三个烦人的问题：
1. 关掉显示器后画面变黑，或者掉成糊糊的 `1080p`；
2. 画面上下留两条大黑边，按钮和字体又小又难点；
3. 鼠标经常失灵，卡在左上角怎么划都动不了。

**VibeDisplay** 是一个安静待在 Mac 顶部菜单栏的小工具，装好之后**完全自动帮你搞定以上所有问题**（而且完全免费）：

- **关掉显示器自动接管**：只要你关掉桌上的物理显示器（或它自动熄屏了），VibeDisplay 立刻在后台变出一块超清 Retina 虚拟屏；等你回电脑前重新打开显示器，它会自动退场，完全不打扰平时用电脑。
- **iPad 满屏不留黑边，字体超清晰**：原生支持 13 寸 / 11 寸 iPad Pro 比例，还能一键切换成“触控放大版”（按钮更大更好点）或“留键盘区版”（给底部软键盘留位置，不挡代码）。
- **彻底解决鼠标卡在左上角**：在切换分辨率或重连时稳住屏幕，并自动帮你把 Sunshine 同步到新屏幕，鼠标和触控板一连就能用。
- **躺在床上连上来时自动帮你关桌面屏幕**：万一书房显示器当时还亮着，iPad 一连上它会自动帮你熄灭桌面显示器，省电也不怕旁人看到屏幕。

---

## 三步上手（小白照着做就行）

### 第 1 步：在 Mac 上装好并授权 Sunshine
1. 安装 **Sunshine**（推荐终端一行命令安装，或者去 LizardByte 官网下载 `.dmg` 拖进应用程序）：
   ```bash
   brew tap LizardByte/homebrew
   brew install lizardbyte/homebrew/sunshine
   brew services start lizardbyte/homebrew/sunshine
   ```
2. 打开 Mac **系统设置 → 隐私与安全性**，给 Sunshine 打开下面三个开关：
   - **录屏与系统录音** *（不打开看不到画面）*
   - **辅助功能** *（不打开鼠标和键盘用不了）*
   - **输入监控** *（建议一起打开）*
   > **小提醒**：如果是用上面的 `brew` 命令装的，点 `+` 添加程序时，请按 `⌘ + Shift + G` 粘贴真实路径 `/opt/homebrew/Cellar/sunshine/<版本号>/bin/sunshine`（不要选快捷方式路径）。
3. 在 Mac 浏览器打开 `https://localhost:47990`，设一个 Sunshine 登录账号密码。

### 第 2 步：安装 VibeDisplay

#### 方式 A：直接下载安装包（推荐，已签名公证，不用装 Xcode）
1. 前往 [**Releases 页面**](https://github.com/doitintuitively/VibeDisplay/releases/latest) 下载 `VibeDisplay-v1.0.0-macos-universal.dmg`（或 `.zip`，支持 Apple Silicon 与 Intel）。
2. 打开 DMG 把 **VibeDisplay.app** 拖进 **Applications（应用程序）** 直接双击打开即可，无需绕过系统拦截。
3. *（可选）* 如果也想配置 `vibedisplayctl` 命令行工具用于 Sunshine `prep-cmd` 联动，运行安装包里的 `./install.sh`，或创建软链接：
   ```bash
   ln -sf /Applications/VibeDisplay.app/Contents/MacOS/vibedisplayctl /opt/homebrew/bin/vibedisplayctl
   ```

#### 方式 B：从源码编译
在 Mac 上打开「终端」，依次执行：

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

运行后，Mac 顶部菜单栏会出现一个小屏幕图标，点开勾选 **Launch at Login（开机自动启动）** 即可。

*（强烈建议顺手加一步）* 打开 `~/.config/sunshine/apps.json`，在 `"Desktop"` 那一段里加上这几行，让 Moonlight 每次连接时自动通知 VibeDisplay：

```json
"prep-cmd": [
  {
    "do": "/opt/homebrew/bin/vibedisplayctl sunshine-start",
    "undo": "/opt/homebrew/bin/vibedisplayctl sunshine-stop"
  }
]
```

### 第 3 步：在 iPad / iPhone 上打开 Moonlight 连接
1. 打开 **Moonlight**，点你的 Mac 主机卡片，把屏幕上显示的 4 位 PIN 码填进 Mac 浏览器里的 `https://localhost:47990` 完成配对。
   *(出门在外也想连？在 Mac 和 iPad 上都装好免费的 **Tailscale** 并登录同一个账号，然后在 Moonlight 右上角点 `+` 手动填 Mac 的 Tailscale IP `100.x.y.z` 就能直接连回家。)*
2. 打开 Moonlight 右上角 **设置（齿轮）**，按下面调好体验最好：
   - **Resolution（分辨率）→ Custom（自定义）**：填入你的设备原生尺寸（13 寸 iPad Pro M4 填 `2752 × 2064`），直接满屏无黑边。
   - **Enable HDR**：**关掉** *（Mac 虚拟屏和 Sunshine Mac 端目前都不支持真 HDR，开着反而容易画面发灰）。*
   - **Video Codec（编码）**：选 **HEVC (H.265)**，文字边缘最锐利。
   - **Touch Mode（触控模式）**：推荐选 **Trackpad（触控板）** —— 单指移动鼠标、双指滑动滚动、**三指轻点屏幕随时呼出/收起软键盘**。

---

## 菜单栏开关是干嘛的？

点开顶部菜单栏的 **VibeDisplay** 图标，每一项都很直白：

- **Auto Virtual Display When Physical Off**：物理显示器关闭/休眠时自动开启虚拟屏（建议保持勾选）。
- **Adapt Aspect Ratio to Moonlight Client**：换了不同比例的设备（比如用 iPhone 连）时自动调整屏幕形状。
- **Sleep Physical Display on Stream Start**：Moonlight 连上来时自动熄灭桌上的物理显示器。
- **Auto-Sync/Recover Sunshine (Only When Display Off)**：当桌面显示器已经熄灭时，如果发现 Sunshine 卡住了就自动帮你重启。
- **Swap Ctrl ↔ Cmd for Sunshine Input（可选，默认关闭）**：仅把 Sunshine 转发进来的按键做 `Ctrl ↔ Cmd` 互换，**绝不碰桌面物理键盘**。适合“把蓝牙键盘连 iPad，但想按物理 `Ctrl+C/V` 和 `Ctrl+Space` 控制 Mac 且不误触 iPad Spotlight”的场景。*（仅当你打开该开关时才需要给 `VibeDisplay.app` 授一次「辅助功能」权限；不开启则完全不需要任何权限。）*
- **Fix Sunshine Disappearing Cursor（可选，默认关闭）**：修复 Sunshine 在 macOS 上打字或切输入法后光标自动隐藏、必须划到 Dock 才重新出现的系统兼容问题。*（与上面共享同一个可选的「辅助功能」事件监听，不开启不索要任何权限。）*
- **HiDPI Resolution Presets（清晰度与字号切换）**：
  - **iPad Pro 13" Native**：13 寸 iPad 原生 4:3 超清。
  - **Touch Zoom / Large UI**：文字和按钮放大，纯手指点按不费眼。
  - **16:9 Keyboard Space**：故意在屏幕底部留一条黑边给 iPad 软键盘，打字不挡代码底部。
  - **Portrait**：竖屏模式，适合看长日志或竖屏刷网页。

---

## 常见问题（FAQ）

- **鼠标卡在左上角动不了怎么办？**
  检查 **系统设置 → 隐私与安全性 → 辅助功能** 里有没有添加 Sunshine 的真实文件路径，并保持 VibeDisplay 里的 `Auto-Sync/Recover Sunshine` 勾选。
- **用 iPad 软键盘打不了中文怎么办？**
  Moonlight iOS 版只能传英文物理按键，没法直接把 iPad 键盘拼好的中文传给 Mac。最简单的办法是：**把 iPad 键盘保持在英文（ABC）**，然后用触控点一下 **Mac 右上角菜单栏的输入法图标**切成中文拼音就能直接打字；如果要发长段文字，也可以在 iPad 打好复制，利用苹果「通用剪贴板」直接在 Mac 里粘贴。
- **Moonlight 点开提示 `failed to start the specified application`？**
  检查 `~/.config/sunshine/apps.json` 里的 `prep-cmd`，确保是直接写 `/opt/homebrew/bin/vibedisplayctl sunshine-start`，千万不要自己外面套一层 `/bin/sh -c '...'`。
- **为什么不在 Mac App Store 上架？**
  因为生成虚拟屏用的是苹果未对商店开放的系统底层接口，所以像 BetterDisplay、DeskPad 和 VibeDisplay 都只能通过开源编译或独立安装包使用。

---

## 技术原理与开发细节（给开发者看）

下面的内容面向想要了解底层实现、二次开发或调试命令行的高级用户。

### 架构与踩坑记录

```mermaid
flowchart LR
    A["物理显示器关闭 / 休眠"] --> B["过滤系统 'unkn/virt' 假屏 (0x756E6B6E/0x76697274)"]
    B --> C["创建 HiDPI CGVirtualDisplay (上限画布 3840x2752)"]
    C --> D["等待 600ms 并重启同步 Sunshine (仅物理屏熄灭时)"]
    E["Moonlight 发起连接"] --> F["vibedisplayctl sunshine-start 读取 SUNSHINE_CLIENT_*"]
    F --> G["pmset displaysleepnow (若物理屏仍亮) + 原地 apply() 切模式"]
```

1. **绕过 macOS `"unkn"/"virt"` 无头假屏**：在 Apple Silicon / macOS 14–26 上，当物理显示器断开或熄灭时，WindowServer 会自动挂出一块 `1920×1080` 非 HiDPI 假屏（`vendorID = 0x756E6B6E`，`modelID = 0x76697274`）；同时废弃的 `CGDisplayIOServicePort` 在 Apple Silicon 上对真实物理屏也常返回 `0`。VibeDisplay 通过 vendor/model ID 过滤已知虚拟屏（`0x756E6B6E`、`0x76697274`、`0xEEEE`、BetterDisplay `2198:4119`、DeskPad `0x3456`），并联合监听 `CGDisplayRegisterReconfigurationCallback`、`screensDidSleepNotification` 与 `CGDisplayIsAsleep`。
2. **解决 Sunshine `libvirtualhid` 鼠标钳死 `(0, 0)` 的根本原因**：反汇编验证显示，Sunshine macOS 输入后端 `MacosInputState` 仅在启动时调用一次 `CGMainDisplayID()` 并将该 `displayID` 永久缓存在内存中；每次 `submit_relative_motion` / `submit_absolute_motion` 都依据 `CGDisplayBounds(cachedID)` 钳制光标范围。一旦旧虚拟屏被销毁重建，`CGDisplayBounds(oldID)` 返回 `(0, 0, 0, 0)`，导致鼠标坐标被全部钳死在 `(0, 0)`。VibeDisplay 从两处根治：
   - **预设切换不换 `displayID`**：`CGVirtualDisplayDescriptor` 固定使用 `3840×2752` 上限画布，所有预设与自适应分辨率均通过 `CGVirtualDisplay.apply(_:)` 原地更新（同时规避 `CGBeginDisplayConfiguration` 导致的 WindowServer 孤儿屏残留问题）。
   - **物理屏熄灭门控的自动重同步**：每当在无唤醒物理屏、且无活动串流会话的情况下创建出新的虚拟 `displayID`，`SunshineWatchdog` 会在等待 `600ms` 主屏切换完成后重启 Sunshine（兼容 `sh.brew.sunshine`、`sh.brew.sunshine-beta` 与 `Sunshine.app`）。
3. **自适应分辨率与比例防覆盖**：`vibedisplayctl sunshine-start` 读取 `SUNSHINE_CLIENT_WIDTH`、`SUNSHINE_CLIENT_HEIGHT`、`SUNSHINE_CLIENT_FPS`。若客户端宽高比与当前选定预设在 3% 误差内一致，则保留用户手动选择的 UI 缩放（如触控放大）；若比例不同则动态应用匹配的 HiDPI 画布。
4. **Sunshine `prep-cmd` 引号解析特性**：Sunshine 直接拆词执行 `prep-cmd`，不会按完整 Shell 引号解析，因此应直接配置 `/opt/homebrew/bin/vibedisplayctl`；同时 `vibedisplayctl` 在守护进程未启动时执行 `sunshine-start` / `sunshine-stop` 会返回退出码 `0`，避免阻断推流。

### 内置预设与自定义配置（`~/.config/vibedisplay/presets.json`）

| 预设 ID | 快捷别名 | 逻辑 HiDPI | 物理像素画布 | 说明 |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13 寸 iPad Pro M4 原生 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | 触控放大版 |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | 超大字 4:3 |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11 寸 iPad Pro M4 原生比例 |
| `ipad13_wide` | `wide`、`1080p`、`4k` | `1920×1080` | `3840×2160` | 16:9 |
| `qhd_hidpi` | `qhd`、`720p` | `1280×720` | `2560×1440` | 2K 缩放 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 工作区 |
| `ipad13_portrait` | `portrait` | `1032×1376` | `2064×2752` | iPad 13 寸竖屏 3:4 |

可通过 `~/.config/vibedisplay/presets.json` 自定义或覆盖预设：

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

### CLI 接口文档（`vibedisplayctl`）

通过 Unix Domain Socket（`~/Library/Application Support/VibeDisplay/control.sock`）与常驻进程通信：

```bash
vibedisplayctl status                  # 输出物理屏、虚拟屏与 Sunshine 状态 (JSON)
vibedisplayctl preset touch            # 原地切换预设（保持 displayID 不变）
vibedisplayctl on wide                 # 手动强制开启虚拟屏
vibedisplayctl off                     # 退出手动强制，回到自动模式
vibedisplayctl sunshine-start          # 供 Sunshine prep-cmd 调用（自动读 SUNSHINE_CLIENT_*）
vibedisplayctl sunshine-stop           # 供 Sunshine undo prep-cmd 调用
vibedisplayctl auto on|off             # 开关：物理屏关闭时自动接管
vibedisplayctl adaptive on|off         # 开关：随客户端比例自适应
vibedisplayctl sleep-physical on|off   # 开关：串流开始时自动熄灭物理屏
vibedisplayctl sunshine-recover on|off # 开关：仅物理屏熄灭时自动修复 Sunshine
vibedisplayctl restart-sunshine        # 立即重启 Sunshine
vibedisplayctl quit                    # 清理虚拟屏并安全退出
```

### 构建环境与协议

- **环境要求**：macOS 14+，Xcode 或 Swift 6 工具链（运行 `./build.sh`）
- **运行日志**：`~/Library/Logs/VibeDisplay.log`
- **开源协议**：MIT — 详见 [LICENSE](LICENSE)
