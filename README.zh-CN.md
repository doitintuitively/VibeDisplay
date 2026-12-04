# VibeDisplay

**把无头 Mac（Mac mini / 关显示器主机）变成原生 HiDPI 的类 Apollo 串流工作站——免费、轻量、开源。**

[English](README.md) | 简体中文

---

## 项目概览

如果你把 **Mac mini / Mac Studio** 当主力机，晚上关掉物理显示器躺在床上用 **iPad Pro / iPhone + Sunshine + Moonlight** 远程 Vibe Coding，macOS 原生会带来三个非常致命的坑：

1. **关掉显示器后退化成 `1920×1080` 模糊假屏（`"unkn"/"virt"`）或直接黑屏**：macOS 在无物理屏时会挂一个非 HiDPI 的兜底假屏，很多工具看到它以为有屏幕就不创建虚拟屏。
2. **比例不对且字太小**：`16:9` 桌面直接投到 `4:3` iPad 上会出现粗黑边，代码和按钮又小又糊。
3. **鼠标死锁在左上角 `(0, 0)`**：Sunshine 的 macOS 输入后端（`libvirtualhid`）只在启动时缓存一次 `CGMainDisplayID()`，之后每次移动鼠标都用这个旧 ID 去查 `CGDisplayBounds`。只要切换或重建了虚拟屏，`displayID` 一变，所有鼠标移动都会被钳死在 `(0, 0)`！

**VibeDisplay** 是一个极简的原生 Swift 菜单栏工具（`LSUIElement`）+ CLI（`vibedisplayctl`），专门针对上述痛点打造，零商业付费墙。

### 工作流程

```mermaid
flowchart LR
    A["物理显示器关闭 / 休眠"] --> B["VibeDisplay 过滤系统 'unkn/virt' 假屏"]
    B --> C["自动拉起 2x Retina HiDPI 虚拟屏"]
    C --> D["物理屏全熄灭时自动同步重启 Sunshine"]
    E["Moonlight 连入 (Wi-Fi / Tailscale)"] --> F["prep-cmd: vibedisplayctl sunshine-start"]
    F --> G["自动熄灭未睡的物理屏 & 自适应客户端比例"]
    G --> H["原地 CGVirtualDisplay.apply() 保住 displayID 不变（彻底根治鼠标卡 0,0）"]
```

### 同类工具对比

| 特性 | VibeDisplay | BetterDisplay Pro | DeskPad | FreeDisplay |
|---|---|---|---|---|
| 价格 | **免费 (MIT)** | $21.99 买断 | 免费 (MIT) | 免费 (MIT) |
| 物理屏关闭自动切换 HiDPI 虚拟屏 | **支持** | 需付费/手动配合 | 不支持（窗口化副屏） | 手动 |
| 过滤 macOS `"unkn"/"virt"` 无头假屏 | **支持** | 支持 | 不支持 | 不支持 |
| 读取 Sunshine `SUNSHINE_CLIENT_*` 自适应比例 | **支持** | 不支持 | 不支持 | 不支持 |
| 原地改分辨率不换 `displayID`（防鼠标卡左上角） | **支持** | 部分支持 | 不适用 | 不支持 |
| 串流开始时自动熄灭物理屏 | **支持** | 不支持 | 不支持 | 不支持 |
| 物理屏熄灭门控的 Sunshine 守护与一键重启 | **支持** | 不支持 | 不支持 | 不支持 |

---

## 核心功能

- **物理屏关闭自动接管**：监听 `CGDisplayRegisterReconfigurationCallback`、`screensDidSleepNotification` 与 `CGDisplayIsAsleep`，自动屏蔽系统自带 `"unkn"/"virt"` 低清假屏；物理屏关闭或断开即自动激活 HiDPI 虚拟屏，物理屏重新亮起后自动撤回。
- **彻底解决 Sunshine 鼠标卡在 `(0, 0)`**：用上限画布（`3840×2752`）+ 原地 `CGVirtualDisplay.apply(_:)` 更新，保证切换预设时 `CGDirectDisplayID` 永不改变；当物理屏熄灭前提下新创建了虚拟屏 ID 时，自动重启同步 Sunshine，让输入边界始终绑定最新屏幕。
- **Moonlight 客户端自适应比例**：`vibedisplayctl sunshine-start` 会读取 Sunshine 传入的 `SUNSHINE_CLIENT_WIDTH`、`SUNSHINE_CLIENT_HEIGHT`、`SUNSHINE_CLIENT_FPS`。如果用 iPhone、竖屏 iPad 或其他比例设备连入，自动匹配比例与刷新率；若比例已一致（例如 iPad `4:3`），则保留你自己选好的触控缩放档位。
- **串流前自动熄灭物理屏**：若物理显示器当时还没休眠，串流启动时自动执行 `pmset displaysleepnow`，避免物理屏同步亮着。
- **受物理屏熄灭门控的 Sunshine 守护**：每隔 15 秒探测 `127.0.0.1:47984` 端口，**严格仅在所有物理显示器熄灭且虚拟屏已激活时**自动拉起/修复卡死的 Sunshine（同时兼容 Homebrew `sh.brew.sunshine`、`sh.brew.sunshine-beta` 与 `.dmg` 安装的 `Sunshine.app`）。

---

## 保姆级使用教程

### 第一步：在 Mac 上安装并授权 Sunshine

1. 通过 Homebrew 安装并启动 Sunshine（或下载官方 `.dmg`）：
   ```bash
   brew tap LizardByte/homebrew
   brew install lizardbyte/homebrew/sunshine
   brew services start lizardbyte/homebrew/sunshine
   ```
2. 打开 Mac **系统设置 → 隐私与安全性**，为 Sunshine 的**真实二进制路径**开启以下三项权限（Homebrew 安装时在文件选择框按 `⌘+Shift+G` 粘贴 `/opt/homebrew/Cellar/sunshine/<版本号>/bin/sunshine`，不要只选软链接）：
   - **录屏与系统录音（Screen & System Audio Recording）**（必须，否则无画面）
   - **辅助功能（Accessibility）**（必须，否则鼠标/触控板无法移动）
   - **输入监控（Input Monitoring）**（建议同步开启）
3. 重启 Sunshine 使权限生效：
   ```bash
   brew services restart lizardbyte/homebrew/sunshine
   ```
4. 在 Mac 浏览器打开 `https://localhost:47990` 设置管理员用户名和密码。

### 第二步：编译并启动 VibeDisplay

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

- `build.sh` 会构建 Release 版本，打包 `/Applications/VibeDisplay.app`（`LSUIElement` 纯菜单栏模式，不占 Dock），进行本地 Ad-hoc 签名，并把 `vibedisplayctl` 软链接到 `$(brew --prefix)/bin`（或 `/usr/local/bin`）。
- 点击顶部菜单栏 **VibeDisplay** 图标，勾选 **Launch at Login（登录时自动启动）**。

### 第三步：配置 Sunshine 联动（`apps.json`）

编辑 `~/.config/sunshine/apps.json`，在 `"Desktop"` 条目中加入 `prep-cmd`（非 Apple Silicon Homebrew 环境请把路径换成 `/usr/local/bin/vibedisplayctl`）：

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

*(重要：请直接写 `/opt/homebrew/bin/vibedisplayctl`，不要用 `/bin/sh -c '...'` 包裹，Sunshine 的命令解析器不会按 Shell 规则处理单引号。)*

改完重启一次 Sunshine 即可。

### 第四步：iPad / iPhone Moonlight 推荐设置（远程 Vibe Coding 技巧）

1. **配对连接**：在 iPad 打开 Moonlight → 选择你的 Mac（若在外面用 **Tailscale** 连回家，点右上角 `+` 手动输入 Mac 的 Tailscale IP `100.x.y.z`）→ 在 Mac 浏览器 `https://localhost:47990` 输入 PIN 码配对。
2. **自定义全屏分辨率**：Moonlight 设置 → **Resolution → Custom**，填入设备原生分辨率（例如 13 寸 iPad Pro M4 填 `2752 × 2064`），即可真正无黑边全屏。
3. **关闭 HDR**：在 Moonlight 设置里把 **Enable HDR 关闭**（macOS 的 `CGVirtualDisplay` 与 Sunshine macOS 主机端均仅支持 SDR，开 HDR 可能导致灰蒙或偏色）。
4. **编码与帧率**：视频编码选 **HEVC (H.265)**，帧率选 **60 / 120 FPS**，代码字体最清晰。
5. **无实体键盘操作技巧**：
   - **Touch Mode** 推荐选 **Trackpad（触控板模式）**：单指移动光标、双指滚动、**三指轻点屏幕随时呼出/收起 iPad 软键盘**。
   - 用虚拟键盘怕挡住编辑器底部？切到 **`16:9 Keyboard Space (1920×1080 HiDPI)`**（`vibedisplayctl preset wide`），下方自然留黑边放软键盘。
   - 手指直接点觉得按钮小？切到 **`Touch Zoom (1152×864 HiDPI)`**（`vibedisplayctl preset touch`）。

---

## 内置预设与自定义预设

| 预设 ID | 快捷别名 | 逻辑 HiDPI | 物理像素画布 | 说明 |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13 寸 iPad Pro M4 原生 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | 触控放大版，按钮和字大一圈 |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | 超大字 4:3 |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11 寸 iPad Pro M4 原生比例 |
| `ipad13_wide` | `wide`、`1080p`、`4k` | `1920×1080` | `3840×2160` | 16:9（底部留出软键盘区域） |
| `qhd_hidpi` | `qhd`、`720p` | `1280×720` | `2560×1440` | 2K 缩放 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 MacBook 风格工作区 |
| `ipad13_portrait` | `portrait` | `1032×1376` | `2064×2752` | iPad 13 寸竖屏 3:4 |

也可以在 `~/.config/vibedisplay/presets.json` 中自行追加或覆盖预设：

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

## CLI 命令速查

```bash
vibedisplayctl status                  # 查看物理屏、虚拟屏与 Sunshine 状态 (JSON)
vibedisplayctl preset touch            # 原地切预设（不改变 displayID）
vibedisplayctl on wide                 # 手动强制开启虚拟屏
vibedisplayctl off                     # 关闭手动强制，回到自动模式
vibedisplayctl sunshine-start          # Sunshine prep-cmd 调用（自动读 SUNSHINE_CLIENT_*）
vibedisplayctl sunshine-stop           # Sunshine undo 调用
vibedisplayctl auto on|off             # 开关：物理屏关闭时自动接管
vibedisplayctl adaptive on|off         # 开关：随客户端自动适配比例
vibedisplayctl sleep-physical on|off   # 开关：串流开始时自动熄灭物理屏
vibedisplayctl sunshine-recover on|off # 开关：仅物理屏熄灭时自动修复 Sunshine
vibedisplayctl restart-sunshine        # 立即重启 Sunshine
```

---

## 常见问题（FAQ）

- **鼠标卡在左上角 `(0, 0)` 不动？**
  检查是否在 **隐私与安全性 → 辅助功能** 中添加了 Sunshine 真实二进制路径（`/opt/homebrew/Cellar/sunshine/.../bin/sunshine`），并确认 VibeDisplay 中 `Auto-Sync/Recover Sunshine` 为开启状态。
- **Moonlight 提示 `failed to start the specified application`？**
  查看 `~/.config/sunshine/sunshine.log` 和 `~/Library/Logs/VibeDisplay.log`。确保 `apps.json` 里 `prep-cmd` 直接调用 `/opt/homebrew/bin/vibedisplayctl sunshine-start`，不要包一层 `/bin/sh -c '...'`。
- **iPad 软键盘弹出来后打不出中文？**
  Moonlight iOS 只转发英文按键码，不转发 iPadOS 输入法拼好的汉字。把 **iPad 软键盘保持在英文（ABC）**，然后用触控点一下 **Mac 右上角输入法图标**切成简体拼音即可直接打字；长段 Prompt 也可直接利用苹果**通用剪贴板**在 iPad 复制后在 Mac 粘贴。
- **为什么没上架 Mac App Store？**
  与 BetterDisplay、DeskPad 一样，VibeDisplay 依赖苹果未公开的 `CGVirtualDisplay` CoreGraphics 私有接口，只能通过源码或 GitHub Release 分发。

## 开源协议

MIT — 详见 [LICENSE](LICENSE)。
