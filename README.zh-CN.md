# VibeDisplay

**专为无头 Mac（Mac mini 等）与 Sunshine + Moonlight 打造的 HiDPI 虚拟显示器伴侣工具**

[English](README.md) | 简体中文

VibeDisplay 是一个轻量的原生 macOS 菜单栏应用与命令行工具（`vibedisplayctl`），解决物理显示器关闭后使用 iPad Pro / iPhone 等设备通过 Moonlight 远程桌面（尤其是远程 Vibe Coding）时的分辨率、清晰度与鼠标卡死痛点。

## 核心特性

- **物理屏关闭自动接管**：监听显示器热插拔与休眠状态（`CGDisplayRegisterReconfigurationCallback`、`screensDidSleepNotification`、`CGDisplayIsAsleep`），自动过滤 macOS 自带的 `"unkn"/"virt"` 低清兜底假屏，在物理屏关闭或断开后自动拉起 HiDPI 虚拟屏；物理屏重新亮起后自动撤回。
- **根治 Sunshine 鼠标卡在左上角 `(0, 0)`**：Sunshine 的 macOS 输入后端（`libvirtualhid`）在启动时只缓存一次 `CGMainDisplayID()`，后续所有鼠标移动都会用这个缓存 ID 去查 `CGDisplayBounds`。VibeDisplay 通过固定上限画布 + 原地 `CGVirtualDisplay.apply(_:)` 更新来保证切换预设时 `displayID` 永不变化；并在物理屏熄灭的前提下新建虚拟屏时自动同步重启 Sunshine。
- **Moonlight 客户端自适应比例**：`vibedisplayctl sunshine-start` 自动读取 Sunshine 注入的 `SUNSHINE_CLIENT_WIDTH`、`SUNSHINE_CLIENT_HEIGHT`、`SUNSHINE_CLIENT_FPS`，当不同比例设备（如 iPhone、横/竖屏 iPad）连入时自动适配比例；比例一致时则保留你自己选好的缩放档位（如触控放大）。
- **串流开始自动熄灭物理屏**：若物理显示器当时仍未休眠，串流启动时自动执行 `pmset displaysleepnow`，把主画面交给虚拟屏，省电且防旁窥。
- **物理屏熄灭门控的 Sunshine 守护**：每隔 15 秒检查 `127.0.0.1:47984` 端口连通性，**严格仅在所有物理屏熄灭且虚拟屏已激活时**自动重启卡死或未响应的 Sunshine（同时兼容 Homebrew `sh.brew.sunshine` 与 `/Applications/Sunshine.app`）。

## 环境要求

- macOS 14+（已在 Apple Silicon M4 / macOS 26 实测通过）
- Xcode 或 Swift 6 命令行工具用于源码构建

> **注意**：与 BetterDisplay / DeskPad 一样，VibeDisplay 使用苹果未公开的 `CGVirtualDisplay` 接口，因此无法上架 Mac App Store；另外 macOS 下的 `CGVirtualDisplay` 与 Sunshine 主机端仅支持 **SDR**，不支持 HDR 串流。

## 编译与安装

```bash
git clone https://github.com/doitintuitively/VibeDisplay.git
cd VibeDisplay
./build.sh
open -a /Applications/VibeDisplay.app
```

`build.sh` 会构建 Release 版本、打包 `/Applications/VibeDisplay.app`（`LSUIElement` 后台菜单栏模式，不占 Dock）、进行本地 Ad-hoc 签名，并把 `vibedisplayctl` 软链接到 Homebrew 的 `bin` 目录（或 `/usr/local/bin`）。

## 内置预设与自定义预设

| 预设 ID | 快捷别名 | 逻辑 HiDPI | 物理像素画布 | 说明 |
|---|---|---|---|---|
| `ipad13_full` | `full` | `1376×1032` | `2752×2064` | 13 寸 iPad Pro M4 原生 4:3 |
| `ipad13_touch` | `touch` | `1152×864` | `2304×1728` | 触控放大版，纯手指点按更舒适 |
| `ipad13_large` | `large` | `1024×768` | `2048×1536` | 超大字 4:3 |
| `ipad11_full` | `ipad11` | `1210×834` | `2420×1668` | 11 寸 iPad Pro M4 原生比例 |
| `ipad13_wide` | `wide`、`1080p`、`4k` | `1920×1080` | `3840×2160` | 16:9（在 4:3 平板上底部留出黑边放软键盘） |
| `qhd_hidpi` | `qhd`、`720p` | `1280×720` | `2560×1440` | 2K 缩放 |
| `ipad13_1610` | `1610` | `1440×900` | `2880×1800` | 16:10 宽屏工作区 |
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

## Sunshine 联动配置

在 `~/.config/sunshine/apps.json` 的 `"Desktop"` 条目中加入 `prep-cmd`（如 `vibedisplayctl` 装在 `/usr/local/bin`，请替换路径）：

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

请确保在 macOS **系统设置 → 隐私与安全性** 中为 Sunshine 的实际二进制文件开启 **录屏与系统录音**、**辅助功能** 与 **输入监控** 权限。

## CLI 常用命令

```bash
vibedisplayctl status
vibedisplayctl preset touch
vibedisplayctl on wide
vibedisplayctl off
vibedisplayctl sunshine-start
vibedisplayctl sunshine-stop
vibedisplayctl restart-sunshine
```

## 开源协议

MIT — 详见 [LICENSE](LICENSE)。
